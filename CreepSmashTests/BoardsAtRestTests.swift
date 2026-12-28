import SwiftUI
import XCTest
import CreepSmashCore
@testable import CreepSmash

/// After the end of a game the boards stop drawing – once the last effects have run out, with the right last
/// picture, and never while others still play.
@MainActor
final class BoardsAtRestTests: XCTestCase {
    private var controllers: [GameController] = []

    override func tearDown() {
        controllers.forEach { $0.stop() }
        controllers = []
        super.tearDown()
    }

    func testBoardsRestAfterTheLastEffects() async throws {
        let controller = try nearlyFinishedGame()
        let device = try XCTUnwrap(Snapshot.Device.all.last)
        let window = Snapshot.window(board(controller), on: device)
        defer { window.isHidden = true; window.rootViewController = nil }
        controller.screenAppeared()
        try await wait(for: "the end of the game") {
            XCTAssertFalse(controller.boardsAtRest && !controller.game.isFinished, "the game still runs")
            return controller.game.isFinished
        }
        XCTAssertFalse(controller.boardsAtRest, "the last effects are still to be seen")
        let effects = controller.effects
        let last = (effects.beams.map(\.expires) + effects.blasts.map(\.expires) + effects.floaters.map(\.expires)
                    + effects.flashes.map(\.expires)).max() ?? 0
        XCTAssertGreaterThan(last, CACurrentMediaTime(), "a game ends with a creep getting through: at least its flash is there")
        try await wait(for: "the boards at rest") { controller.boardsAtRest }
        XCTAssertGreaterThan(CACurrentMediaTime(), last, "not before the last effect is over")

        // The picture left standing is the one a board drawn anew shows.
        try await Task.sleep(for: .milliseconds(300))
        let left = Snapshot.picture(of: window)
        let anew = Snapshot.window(board(controller), on: device)
        defer { anew.isHidden = true; anew.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(500))
        let expected = Snapshot.picture(of: anew)
        XCTAssertNil(Snapshot.difference(expected, left))

        // A change on the board is drawn, then they rest again.
        controller.selection = .placing(.basic)
        XCTAssertFalse(controller.boardsAtRest)
        try await wait(for: "the boards at rest again") { controller.boardsAtRest }
    }

    func testANewGameDrawsAgain() async throws {
        let first = try nearlyFinishedGame()
        first.screenAppeared()
        try await wait(for: "the boards at rest") { first.boardsAtRest }
        let next = try game()
        next.screenAppeared()
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(next.boardsAtRest)
        XCTAssertGreaterThan(next.game.tick, 0)
    }

    /// Online, out of the game while others still play: their boards go on.
    func testWatchingOthersGoesOn() async throws {
        let controller = try onlineGameIAmOutOf()
        controller.screenAppeared()
        let tick = controller.game.tick
        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(controller.game.isFinished)
        XCTAssertGreaterThan(controller.game.tick, tick, "the others play on")
        XCTAssertFalse(controller.boardsAtRest)
    }

    // MARK: Games

    private func board(_ controller: GameController) -> some View {
        HStack {
            BoardView(controller: controller, player: 0)
            BoardView(controller: controller, player: 1, interactive: false)
        }
    }

    private func game() throws -> GameController {
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: [.easy], opponentNames: ["Computer"], seed: 7)
        let controller = GameController(match: match, services: TestServices().game)
        controller.autopilot = Bot(player: 0, level: .hard, map: .blue)
        controllers.append(controller)
        return controller
    }

    /// One second before the end (the same game every time, played to the end once before).
    private func nearlyFinishedGame() throws -> GameController {
        let rehearsal = try game()
        rehearsal.fastForward(ticks: 60_000)
        XCTAssertTrue(rehearsal.game.isFinished)
        let controller = try game()
        controller.fastForward(ticks: rehearsal.game.tick - 20)
        XCTAssertFalse(controller.game.isFinished)
        return controller
    }

    private func onlineGameIAmOutOf() throws -> GameController {
        var rules = Rules.standard
        rules.startLives = 1
        let lobby = HostLobby(mapID: GameMap.blue.id, rules: rules, name: "Tester", seats: 4)
        for seat in 1...3 { lobby.setComputer(seat: seat, level: .normal) }
        let match = try XCTUnwrap(lobby.start(seed: 7))
        let controller = GameController(match: match, services: TestServices().game)
        controllers.append(controller)
        // Without any tower the player is soon out.
        for _ in 0..<20_000 where !match.game.players[0].isDead { match.advance() }
        XCTAssertTrue(match.game.players[0].isDead)
        XCTAssertFalse(match.game.isFinished)
        return controller
    }

    private func wait(for what: String, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return XCTFail("no \(what)") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
