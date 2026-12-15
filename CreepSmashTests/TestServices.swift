import CreepSmashCore
@testable import CreepSmash

/// Services for tests: a record kept in memory, no Game Center, no sound. What the game reports is
/// kept, so a test can check it.
@MainActor
final class TestServices: RecordKeeping, GameCenterRounds, GameSounds {
    private(set) var record = PlayerRecord()
    private(set) var reported: [GameSummary] = []
    private(set) var endedRounds = 0
    private(set) var cancelledSearches = 0

    var game: GameServices { GameServices(records: self, gameCenter: self, sounds: self) }

    func add(_ summary: GameSummary, playerName: String) -> PlayerRecord.Outcome {
        record.add(summary, playerName: playerName)
    }

    func report(_ summary: GameSummary, record: PlayerRecord) { reported.append(summary) }
    func endOnlineRound() { endedRounds += 1 }
    func addPlayers(to session: GameCenterSession) {}
    func cancelSearch(_ session: GameCenterSession?) { cancelledSearches += 1 }
    func handle(_ events: [GameEvent], game: Game, me: Int) {}
}
