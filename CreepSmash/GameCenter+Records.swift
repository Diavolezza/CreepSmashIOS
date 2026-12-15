import GameKit
import SwiftUI
import UIKit
import CreepSmashCore

extension GameCenter {
    /// Leaderboard of the fastest wins against the computer, as on the device (time in seconds, lower is better).
    static func leaderboardID(_ level: Bot.Level, opponents: Int) -> String {
        "cs.fastest.\(level.rawValue).\(opponents)"
    }

    /// One Game Center achievement per tier of an achievement of the app.
    static func achievementID(_ id: String, tier: Int) -> String {
        "cs.\(id).\(tier)"
    }

    /// After every recorded game: the win time to its leaderboard, the progress of all achievements.
    func report(_ summary: GameSummary, record: PlayerRecord) {
        guard isAuthenticated else { return }
        if summary.won {
            let board: String? = switch summary.mode {
            case let .computer(level): Self.leaderboardID(level, opponents: 1)
            case let .computerGroup(level, opponents): Self.leaderboardID(level, opponents: opponents)
            case .online: nil
            }
            if let board {
                GKLeaderboard.submitScore(summary.seconds, context: Self.context(mapID: summary.mapID, lives: summary.livesLeft),
                                          player: GKLocalPlayer.local, leaderboardIDs: [board]) { _ in }
                // Sent now: not again from submitBestTimes at the next sign-in.
                var sent = UserDefaults.standard.dictionary(forKey: "gameCenterSubmittedBest") as? [String: Int] ?? [:]
                sent[board] = min(sent[board] ?? .max, summary.seconds)
                UserDefaults.standard.set(sent, forKey: "gameCenterSubmittedBest")
            }
        }
        reportAchievements(record)
    }

    /// The device's best times to Game Center (once signed in: also those from before Game Center).
    /// Each one only once: a score sent again at sign-in would count in a running challenge as a new try.
    func submitBestTimes(_ record: PlayerRecord) {
        guard isAuthenticated else { return }
        let key = "gameCenterSubmittedBest"
        var sent = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
        for level in Bot.Level.allCases {
            for opponents in 1...3 {
                let board = Self.leaderboardID(level, opponents: opponents)
                guard let best = record.leaderboard[PlayerRecord.leaderboardKey(level, opponents: opponents)]?.first,
                      best.seconds < sent[board] ?? .max else { continue }
                GKLeaderboard.submitScore(best.seconds, context: Self.context(mapID: best.mapID, lives: best.livesLeft),
                                          player: GKLocalPlayer.local, leaderboardIDs: [board]) { _ in }
                sent[board] = best.seconds
            }
        }
        UserDefaults.standard.set(sent, forKey: key)
    }

    /// Map and lives left travel with a score as its context: 1 + map index × 100 + lives (0 = unknown).
    static func context(mapID: String, lives: Int) -> Int {
        guard let index = GameMap.all.firstIndex(where: { $0.id == mapID }) else { return 0 }
        return 1 + index * 100 + max(0, min(99, lives))
    }

    static func mapAndLives(context: Int) -> (mapID: String, lives: Int)? {
        guard context > 0 else { return nil }
        let index = (context - 1) / 100
        guard GameMap.all.indices.contains(index) else { return nil }
        return (GameMap.all[index].id, (context - 1) % 100)
    }

    /// One page of a leaderboard as the records show it.
    struct BoardPage {
        struct Row: Identifiable {
            let rank: Int
            let entry: LeaderboardEntry
            let isMe: Bool
            var id: Int { rank }
        }
        var rows: [Row]
        var mine: Row?
        var total: Int
    }

    enum BoardScope: Hashable { case worldwide, friends }

    /// The best ten of a leaderboard (worldwide or among friends) and the player's own place.

    func loadBoard(level: Bot.Level, opponents: Int, scope: BoardScope) async -> BoardPage? {
        guard isAuthenticated else { return nil }
        let boards: [GKLeaderboard]
        do {
            boards = try await GKLeaderboard.loadLeaderboards(IDs: [Self.leaderboardID(level, opponents: opponents)])
        } catch {
            boardProblem = .unreachable
            return nil
        }
        // No error, but no leaderboard: Game Center does not know it (not live yet).
        guard let board = boards.first else {
            boardProblem = .missing
            return nil
        }
        guard let (mine, entries, total) = try? await board.loadEntries(for: scope == .friends ? .friendsOnly : .global,
                                                                       timeScope: .allTime, range: NSRange(location: 1, length: 10))
        else {
            boardProblem = .unreachable
            return nil
        }
        boardProblem = nil
        let me = GKLocalPlayer.local.gamePlayerID
        func row(_ e: GKLeaderboard.Entry) -> BoardPage.Row {
            let extra = Self.mapAndLives(context: e.context)
            let player = Self.object(e, "player") as? GKPlayer
            return .init(rank: e.rank,
                         entry: LeaderboardEntry(name: player.flatMap { Self.object($0, "displayName") as? String } ?? "?",
                                                 mapID: extra?.mapID ?? "",
                                                 durationTicks: min(max(e.score, 0), 1_000_000) * 1000 / Rules.standard.tickMilliseconds,
                                                 livesLeft: extra?.lives ?? -1,
                                                 date: Self.object(e, "date") as? Date ?? .distantPast),
                         isMe: player.flatMap { Self.object($0, "gamePlayerID") as? String } == me)
        }
        return BoardPage(rows: entries.map(row), mine: mine.map(row), total: total)
    }

    /// An object property of a Game Center object, read through the Objective-C getter. Game Center leaves
    /// some of them out (a score's date with leaderboards that are not live yet); the Swift properties are
    /// not optional and crash on a missing value, and key-value coding is not supported for them either.
    /// nil if the getter does not exist or returns nothing.
    nonisolated static func object(_ object: NSObject, _ getter: String) -> Any? {
        let selector = NSSelectorFromString(getter)
        // GKLeaderboardEntry hands most of its properties on to an internal object (forwardingTarget):
        // the getter is answered there, not by the entry itself.
        let target = object.responds(to: selector) ? object : object.forwardingTarget(for: selector) as? NSObject
        guard let target, target.responds(to: selector) else { return nil }
        return target.perform(selector)?.takeUnretainedValue()
    }

    /// Reads the player's achievement progress from Game Center and turns it back into the app's values.
    func loadAchievementValues() {
        guard isAuthenticated else { return }
        GKAchievement.loadAchievements { [weak self] loaded, _ in
            // Values from Game Center: only finite percentages, kept within 0…100.
            let percent = Dictionary((loaded ?? []).compactMap { a -> (String, Double)? in
                guard let id = GameCenter.object(a, "identifier") as? String, a.percentComplete.isFinite else { return nil }
                return (id, min(max(a.percentComplete, 0), 100))
            }, uniquingKeysWith: max)
            Task { @MainActor in
                var values: [String: Int] = [:]
                for achievement in Achievement.all {
                    for (index, threshold) in achievement.tiers.enumerated() {
                        guard let p = percent[Self.achievementID(achievement.id, tier: index + 1)] else { continue }
                        values[achievement.id] = max(values[achievement.id] ?? 0, Int((Double(threshold) * p / 100).rounded(.down)))
                    }
                }
                self?.achievementValues = values
            }
        }
    }

    /// Reports the progress of every tier (Game Center keeps the highest value reported, so this can be repeated).
    /// `banners`: Game Center announces a tier completed by this report at the top of the screen – after a game,
    /// not when catching up at sign-in (that showed one banner after the other over the menu).
    func reportAchievements(_ record: PlayerRecord, banners: Bool = true) {
        guard isAuthenticated else { return }
        let achievements = Achievement.all.flatMap { achievement in
            achievement.tiers.enumerated().compactMap { index, threshold -> GKAchievement? in
                let progress = achievement.progress(in: record)
                guard progress > 0 else { return nil }
                let gk = GKAchievement(identifier: Self.achievementID(achievement.id, tier: index + 1))
                gk.percentComplete = min(100, Double(progress) * 100 / Double(threshold))
                gk.showsCompletionBanner = banners
                return gk
            }
        }
        guard !achievements.isEmpty else { return }
        GKAchievement.report(achievements) { [weak self] _ in
            Task { @MainActor in self?.loadAchievementValues() }
        }
    }

    /// Game Center's own screen with the leaderboards and achievements.
    func showDashboard() {
        guard isAuthenticated else { return }
        let controller = GKGameCenterViewController(state: .dashboard)
        controller.gameCenterDelegate = self
        Self.present(controller)
    }
}
