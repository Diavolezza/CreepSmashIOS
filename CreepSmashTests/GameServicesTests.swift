import XCTest
import CreepSmashCore
@testable import CreepSmash

/// A game reaches its record and Game Center only through the services it was given.
@MainActor
final class GameServicesTests: XCTestCase {
    private func playToTheEnd(mode: GameMode?, services: TestServices) -> GameController {
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: [.easy], opponentNames: ["Computer"], seed: 7)
        let controller = GameController(match: match, mode: mode, services: services.game)
        controller.runsByItself = false
        controller.autopilot = Bot(player: match.localPlayer, level: .hard, map: .blue)
        controller.fastForward(ticks: 60_000)
        // Fast-forwarding skips the frame loop, which records a finished game: do its step here.
        controller.scorekeeper.recordIfFinished(game: controller.game, me: controller.me,
                                                match: controller.match, opponentName: "Computer")
        return controller
    }

    func testAFinishedGameGoesIntoTheGivenRecordAndToGameCenter() {
        let services = TestServices()
        let controller = playToTheEnd(mode: .computer(.easy), services: services)
        XCTAssertTrue(controller.game.isFinished)
        XCTAssertEqual(services.record.games, 1)
        XCTAssertEqual(services.reported.count, 1)
        XCTAssertNotNil(controller.outcome)
    }

    func testADemoGameKeepsNoBooks() {
        let services = TestServices()
        _ = playToTheEnd(mode: nil, services: services)
        XCTAssertEqual(services.record.games, 0)
        XCTAssertTrue(services.reported.isEmpty)
    }
}
