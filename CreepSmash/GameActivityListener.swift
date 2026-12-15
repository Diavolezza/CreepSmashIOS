import GameKit
import CreepSmashCore

/// An activity from the Games app or from a challenge: a game against the computer. Its leaderboard brings the
/// difficulty and the number of opponents as properties ("level", "opponents"); the setup page opens with them,
/// so one tap starts the game. A listener of its own: activities exist from iOS 26 on, the app from iOS 17.
@available(iOS 26.0, *)
final class GameActivityListener: NSObject, GKLocalPlayerListener {
    static let shared = GameActivityListener()

    func player(_ player: GKPlayer, wantsToPlay activity: GKGameActivity) async -> Bool {
        let properties = activity.properties
        let level = properties["level"].flatMap(Bot.Level.init(rawValue:))
        let opponents = properties["opponents"].flatMap(Int.init).map { min(3, max(1, $0)) }
        await MainActor.run { GameCenter.shared.requestedSetup = .init(level: level, opponents: opponents) }
        return true
    }
}
