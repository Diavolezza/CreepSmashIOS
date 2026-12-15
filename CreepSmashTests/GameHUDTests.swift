import XCTest
import CreepSmashCore
@testable import CreepSmash

/// The values of the header and control panel, read from the game state (`GameHUD`).
@MainActor
final class GameHUDTests: XCTestCase {
    private var language: String?

    override func setUp() {
        super.setUp()
        language = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        UserDefaults.standard.set(AppLanguage.en.rawValue, forKey: AppLanguage.storageKey)
    }

    override func tearDown() {
        UserDefaults.standard.set(language, forKey: AppLanguage.storageKey)
        super.tearDown()
    }

    func testCountdownBeforeTheStart() {
        let game = Game(map: .blue, playerNames: ["Tester", "Computer"])
        let hud = GameHUD(game: game, me: 0, shownOpponent: 1, sendMode: .next)
        guard case let .countdown(seconds) = hud.phase else { return XCTFail("phase \(hud.phase)") }
        let tick = Double(game.rules.tickMilliseconds) / 1000
        XCTAssertEqual(seconds, Int((Double(game.rules.startTick) * tick).rounded(.up)))
        XCTAssertEqual(hud.tick, 0)
        XCTAssertEqual(hud.myName, "Tester")
        XCTAssertEqual(hud.opponentName, "Computer")
        XCTAssertEqual(hud.credits, game.players[0].credits)
        XCTAssertEqual(hud.available, hud.credits)
        XCTAssertEqual(hud.lives, game.players[0].lives)
        XCTAssertEqual(hud.opponentLives, game.players[1].lives)
        XCTAssertEqual(hud.incomeFraction, Double(game.ticksUntilIncome) / Double(game.rules.startTick))
        XCTAssertTrue(hud.opponents.isEmpty, "two players: no overview")
    }

    func testRunningAndReservedCredits() {
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: [.normal], seed: 3)
        while !match.game.isStarted { match.advance() }
        match.issue(.buildTower(kind: .basic, cell: firstBuildableCell(match.game)))
        let hud = GameHUD(game: match.game, me: 0, shownOpponent: 1, sendMode: .next)
        XCTAssertEqual(hud.phase, .running)
        XCTAssertEqual(hud.available, hud.credits - match.game.reservedCredits(player: 0))
        XCTAssertLessThan(hud.available, hud.credits, "the build order reserves its price")
    }

    func testNamesOfPlayersWithoutName() {
        let two = Game(map: .blue, playerNames: ["", ""])
        XCTAssertEqual(GameHUD(game: two, me: 0, shownOpponent: 1, sendMode: .next).myName, "You")
        XCTAssertEqual(GameHUD(game: two, me: 0, shownOpponent: 1, sendMode: .next).opponentName, "Opponent")
        let four = Game(map: .blue, playerNames: ["", "", "", ""])
        XCTAssertEqual(four.displayName(2, me: 0), "Player 3")
        XCTAssertEqual(four.displayName(0, me: 0), "You")
    }

    func testOverviewWithFourPlayersInRingOrder() {
        let game = Game(map: .blue, playerNames: ["A", "B", "C", "D"])
        let hud = GameHUD(game: game, me: 2, shownOpponent: 3, sendMode: .next)
        XCTAssertEqual(hud.opponents.map(\.name), ["D", "A", "B"])
        XCTAssertEqual(hud.opponents.map(\.isTarget), [true, false, false], "send mode next: only the next one")
        let all = GameHUD(game: game, me: 2, shownOpponent: 3, sendMode: .all)
        XCTAssertEqual(all.opponents.map(\.isTarget), [true, true, true])
        XCTAssertEqual(all.sendMode, .all)
    }

    func testFinishedWithRank() {
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: [.easy], seed: 3)
        var pilot = Bot(player: 0, level: .hard, map: .blue)
        while !match.game.isFinished && match.game.tick < 60_000 {
            for command in pilot.think(game: match.game) { match.issue(command) }
            match.advance()
        }
        XCTAssertTrue(match.game.isFinished)
        let hud = GameHUD(game: match.game, me: 0, shownOpponent: 1, sendMode: .next)
        XCTAssertEqual(hud.phase, .finished(rank: match.game.players[0].rank))
        XCTAssertEqual(hud.phase, .finished(rank: 1))
    }

    private func firstBuildableCell(_ game: Game) -> GridPoint {
        for y in 0..<Board.cells {
            for x in 0..<Board.cells where game.map.isBuildable(GridPoint(x: x, y: y)) { return GridPoint(x: x, y: y) }
        }
        fatalError("no buildable cell")
    }
}
