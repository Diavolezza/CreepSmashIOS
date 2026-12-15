import Foundation
import CreepSmashCore

/// Keeps the books of one game for the player: statistics while it runs, the saved game for "Continue
/// later", and at the end the record (statistics, achievements, leaderboard, Game Center). Demo games
/// with autopilot keep no books.
@MainActor
@Observable
final class Scorekeeper {
    /// The own map of a test game from the map workshop (nil: a normal game). A test game played to the
    /// end, won or lost, marks the map as played; it is never saved for later.
    @ObservationIgnored var testMap: CustomMap?
    /// What the finished game brought (new achievements, leaderboard place); set when it ends.
    private(set) var outcome: PlayerRecord.Outcome?
    /// Course and numbers of the finished game, for the evaluation.
    private(set) var summary: GameSummary?
    /// The game has been recorded (it is over for the player).
    @ObservationIgnored private(set) var recorded = false

    /// Statistics of this game for the record; nil for games that do not count (demo with autopilot).
    @ObservationIgnored private var stats: GameStats?
    @ObservationIgnored private let playerName: String
    @ObservationIgnored private let records: any RecordKeeping
    @ObservationIgnored private let gameCenter: any GameCenterRounds

    /// - Parameter stats: statistics collected so far (a continued game); otherwise they start empty.
    init(me: Int, playerName: String, mode: GameMode?, stats: GameStats? = nil,
         records: any RecordKeeping, gameCenter: any GameCenterRounds) {
        self.playerName = playerName
        self.records = records
        self.gameCenter = gameCenter
        if let mode { self.stats = stats ?? GameStats(me: me, mode: mode) }
    }

    /// Kind of game for the record (nil: does not count).
    var mode: GameMode? { stats?.mode }
    /// The game counts (not a demo game).
    var counts: Bool { stats != nil }

    /// After every tick.
    func observe(_ game: Game) {
        stats?.observe(game)
    }

    /// Saves a game against the computer for "Continue later".
    func save(_ match: LocalMatch) {
        SavedGameStore.save(match.saved)
    }

    /// The game is over for the player `me`: record it once. `names` gives the shown player names.
    func recordIfFinished(game: Game, me: Int, match: any Match, opponentName: String) {
        guard !recorded, stats != nil else { return }
        let board = game.players[me]
        guard game.isFinished || board.isDead else { return }
        if let testMap { CustomMapLibrary.store.markPlayed(testMap) }
        record(won: game.winner == me && !board.isDead, game: game, me: me, match: match, opponentName: opponentName)
    }

    /// Records the game once. `opponentName`: the opponent as shown in the header (two players).
    func record(won: Bool, game: Game, me: Int, match: any Match, opponentName: String) {
        guard !recorded, let stats else { return }
        recorded = true
        SavedGameStore.clear()
        logRecord(won: won, game: game, me: me, match: match)
        let isGroup = game.players.count > 2
        let names = game.players.indices.map { game.displayName($0, me: me) }
        let opponents = isGroup ? game.players.indices.filter { $0 != me }.map { names[$0] }.joined(separator: ", ")
                                : opponentName
        var summary = stats.summary(game: game, won: won, opponentName: opponents, playerNames: names)
        if let network = match as? NetworkMatch { summary.humanOpponents = network.setup.humans.count - 1 }
        self.summary = summary
        // Games on own maps count for nothing: no records, achievements or leaderboards.
        guard !game.map.isCustom else { return }
        outcome = records.add(summary, playerName: playerName)
        gameCenter.report(summary, record: records.record)
    }

    /// Test builds: a finished game against the computer goes into the log as one line (setup and the
    /// player's inputs, as for "Continue later"), so it can be replayed exactly in a simulation.
    private func logRecord(won: Bool, game: Game, me: Int, match: any Match) {
        guard NetLog.enabled, let local = match as? LocalMatch,
              let data = try? JSONEncoder().encode(local.saved) else { return }
        NetLog.log("game record: \(won ? "won" : "lost") at tick \(game.tick), lives \(game.players[me].lives) "
                   + String(decoding: data, as: UTF8.self))
    }
}
