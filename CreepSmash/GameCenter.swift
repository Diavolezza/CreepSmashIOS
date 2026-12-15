import GameKit
import SwiftUI
import UIKit
import CreepSmashCore

/// Game Center: sign-in, leaderboards, achievements and online games with players anywhere.
///
/// Switched off until the app has the Game Center capability (it needs a paid developer account): then the
/// Info.plist key `CSGameCenter` is set to YES. The launch argument "-gameCenter" switches it on for tests.
/// Identifiers: `docs/appstore/game-center.md`.
@MainActor
@Observable
final class GameCenter: NSObject {
    static let shared = GameCenter()

    /// The record on this device: what was reached before signing in is reported then.
    @ObservationIgnored var records: (any RecordKeeping)?
    /// Activities from the Games app (iOS 26 on).
    @ObservationIgnored private var activityListener: NSObject?

    static let isEnabled = (Bundle.main.object(forInfoDictionaryKey: "CSGameCenter") as? Bool ?? false)
        || ProcessInfo.processInfo.arguments.contains("-gameCenter")

    /// Signed in to Game Center: online games, leaderboards and achievements are available.
    private(set) var isAuthenticated = false
    /// The player's Game Center name while signed in; it is then the player's name everywhere in the app.
    var playerName: String? {
        if let name = Self.screenshotName { return name }
        return isAuthenticated ? GKLocalPlayer.local.displayName : nil
    }
    /// Screenshots of the pages with the Game Center name: "-gameCenterName X" (only in debug builds).
    private static let screenshotName: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-gameCenterName"), i + 1 < args.count { return args[i + 1] }
        #endif
        return nil
    }()
    /// Progress of every app achievement as Game Center knows it (all devices of the player), by app
    /// achievement id; the records show the larger of this and the device's own value.
    var achievementValues: [String: Int] = [:]
    /// A game against the computer asked for from outside (an activity in the Games app or a challenge):
    /// the menu opens the setup page with it and then sets it back to nil.
    var requestedSetup: RequestedSetup?
    struct RequestedSetup: Equatable {
        var level: Bot.Level?
        var opponents: Int?
    }
    /// Called with a found match (from the matchmaker screen or an accepted invitation).
    /// A round was found (own search or accepted invitation); called once Game Center's screen has closed.
    @ObservationIgnored var onMatch: ((GameCenterSession) -> Void)?

    // MARK: Sign-in

    /// Signs in at the start of the app; Game Center shows its own screen if needed.
    func authenticate() {
        guard Self.isEnabled else { return }
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, _ in
            Task { @MainActor in
                guard let self else { return }
                if let controller {
                    Self.present(controller)
                    return
                }
                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                if self.isAuthenticated {
                    GKLocalPlayer.local.register(self)
                    if #available(iOS 26.0, *) {
                        let listener = self.activityListener ?? GameActivityListener(gameCenter: self)
                        self.activityListener = listener
                        GKLocalPlayer.local.register(listener as! GKLocalPlayerListener)
                    }
                    if let record = self.records?.record {
                        self.submitBestTimes(record)
                        // Catching up with what was reached before signing in: no banner for each of them.
                        self.reportAchievements(record, banners: false)
                    }
                    self.loadAchievementValues()
                }
            }
        }
    }

    /// Why the last `loadBoard` brought nothing (shown instead of the leaderboard).
    enum BoardProblem { case unreachable, missing }
    var boardProblem: BoardProblem?

    // MARK: Online games

    /// The search for random opponents or the round of a code has started (cancel with `cancelSearch()`).
    @ObservationIgnored var onSearching: ((OnlineKind) -> Void)?
    /// The search failed; the message for the player.
    @ObservationIgnored var onSearchFailed: ((String) -> Void)?

    /// Kind of the round whose Game Center screen is open (invitation sent or accepted).
    @ObservationIgnored var screenKind: OnlineKind?
    /// The request of a running search (random opponents, code): more players are added with it until the start.
    @ObservationIgnored var searchRequest: GKMatchRequest?
    /// When this device sent its own match requests (Game Center counts them in `recentSearches()` too).
    @ObservationIgnored var ownSearches: [Date] = []
    /// The Game Center activity of a code round (iOS 26); ends with the round.
    @ObservationIgnored var partyActivity: AnyObject?

    // MARK: Presenting

    static func present(_ controller: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        guard var top = scene?.keyWindow?.rootViewController ?? scene?.windows.first?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        top.present(controller, animated: true)
    }
}

extension GameCenter: GKMatchmakerViewControllerDelegate, GKLocalPlayerListener, GKGameCenterControllerDelegate {
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor in
            NetLog.log("gc matchmaker cancelled")
            viewController.dismiss(animated: true)
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        let text = String(describing: error)
        Task { @MainActor in
            NetLog.log("gc matchmaker failed: \(text)")
            viewController.dismiss(animated: true)
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor in
            NetLog.log("gc matchmaker found a round")
            // The session takes the round's messages from now on; the app's pages change only once Game
            // Center's screen has closed (a page opened while another one closes can stay in front for good:
            // the invited player saw the multiplayer page while the game ran behind it).
            let session = GameCenterSession(match: match, kind: self.screenKind ?? .invite(mapID: nil))
            self.screenKind = nil
            viewController.dismiss(animated: true) { self.onMatch?(session) }
        }
    }

    /// An invitation was accepted (in Game Center or a message): the matchmaker screen of that round.
    nonisolated func player(_ player: GKPlayer, didAccept invite: GKInvite) {
        Task { @MainActor in
            NetLog.log("gc invite accepted")
            guard let controller = GKMatchmakerViewController(invite: invite) else { return }
            self.cancelSearch()
            self.screenKind = .invite(mapID: nil)
            controller.matchmakerDelegate = self
            Self.present(controller)
        }
    }

    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in gameCenterViewController.dismiss(animated: true) }
    }
}
