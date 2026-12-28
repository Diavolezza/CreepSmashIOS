import Observation
import SwiftUI
import XCTest
import CreepSmashCore
@testable import CreepSmash

/// The game screen never shows an old value: the views observe only the values they show (`GameHUD`), so a
/// value read past it would stand still. Each test lets a game go on under a visible screen and compares it,
/// pixel by pixel, with a screen built anew for the same moment.
@MainActor
final class LiveScreenTests: XCTestCase {
    private var savedLanguage: String?

    override func setUp() {
        super.setUp()
        savedLanguage = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        UserDefaults.standard.set(AppLanguage.en.rawValue, forKey: AppLanguage.storageKey)
        RenderClock.fixed = Date(timeIntervalSinceReferenceDate: 800_000_000)
        Snapshot.landscape()
    }

    override func tearDown() {
        RenderClock.fixed = nil
        UserDefaults.standard.set(savedLanguage, forKey: AppLanguage.storageKey)
        super.tearDown()
    }

    func testDuel() throws {
        let controller = local(opponents: 1)
        controller.fastForward(ticks: 1_500)
        check(controller, steps: [1, 1, 20, 133, 300])
    }

    func testFourPlayersUntilOneIsOut() throws {
        let controller = local(opponents: 3, level: .easy)
        controller.setSendMode(.all)
        while controller.game.players.allSatisfy({ !$0.isDead }), controller.game.tick < 40_000 { controller.fastForward(ticks: 1) }
        let end = controller.game.tick
        XCTAssertFalse(controller.game.players[0].isDead)
        XCTAssertFalse(controller.game.isFinished)
        // The same game again, up to shortly before: prices ("all"), ring and shown board change when it happens.
        let again = local(opponents: 3, level: .easy)
        again.setSendMode(.all)
        again.fastForward(ticks: end - 3)
        check(again, steps: [1, 1, 1, 1, 10])
    }

    func testSelectedTowerWithOrders() throws {
        let controller = local(opponents: 1)
        controller.fastForward(ticks: 2_000)
        let tower = try XCTUnwrap(controller.game.players[0].towers.first { $0.activity.isReady && $0.nextLevelPrice != nil })
        controller.autopilot = nil
        controller.selection = .tower(id: tower.id)
        check(controller, steps: [1, 5]) { controller.setStrategy(.weakest, locked: true) }
        check(controller, steps: [1, 1, 5, 20, 30])
    }

    /// Out of an online game: the table of the result goes on while the others play, watching closes the
    /// panel, and it opens again when the game is over for everybody.
    func testResultWhileOthersPlayAndAfterWatching() throws {
        var rules = Rules.standard
        rules.startLives = 1
        let lobby = HostLobby(mapID: GameMap.blue.id, rules: rules, name: "Tester", seats: 4)
        for (seat, level) in [(1, Bot.Level.easy), (2, .normal), (3, .hard)] { lobby.setComputer(seat: seat, level: level) }
        let controller = GameController(match: try XCTUnwrap(lobby.start(seed: 7)), services: TestServices().game)
        controller.runsByItself = false
        while !controller.game.players[0].isDead, controller.game.tick < 20_000 { controller.fastForward(ticks: 1) }
        XCTAssertFalse(controller.game.isFinished)
        check(controller, steps: [1, 40, 200])
        let window = show(controller)
        defer { close(window) }
        controller.spectating = true
        compare(window, controller, "watching")
        controller.fastForward(ticks: 60_000)
        XCTAssertTrue(controller.game.isFinished)
        compare(window, controller, "the result after watching")
        controller.spectating = false
        compare(window, controller, "the same panel as without watching")
    }

    /// The point of it: a view that shows the credits is not evaluated because the clock runs.
    func testAValueChangesOnlyWhoeverReadsIt() {
        let controller = local(opponents: 1)
        controller.fastForward(ticks: 200)
        var changed = false
        withObservationTracking { _ = (controller.hud.phase, controller.hud.myName) } onChange: { changed = true }
        controller.fastForward(ticks: 5)
        XCTAssertFalse(changed)
        withObservationTracking { _ = controller.hud.tick } onChange: { changed = true }
        controller.fastForward(ticks: 1)
        XCTAssertTrue(changed)
    }

    // MARK: Helpers

    private func local(opponents: Int, level: Bot.Level = .normal) -> GameController {
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: Array(repeating: level, count: opponents),
                               opponentNames: (1...opponents).map { "CPU\($0)" }, seed: 7)
        let controller = GameController(match: match, services: TestServices().game)
        controller.runsByItself = false
        controller.autopilot = Bot(player: 0, level: .hard, map: .blue)
        return controller
    }

    /// Lets the game go on under a visible screen by the given numbers of ticks and compares after each.
    private func check(_ controller: GameController, steps: [Int], after change: () -> Void = {},
                       file: StaticString = #filePath, line: UInt = #line) {
        let window = show(controller)
        defer { close(window) }
        change()
        for step in steps {
            controller.fastForward(ticks: step)
            compare(window, controller, "tick \(controller.game.tick)", file: file, line: line)
        }
    }

    private func compare(_ window: UIWindow, _ controller: GameController, _ what: String,
                         file: StaticString = #filePath, line: UInt = #line) {
        Snapshot.pump(0.3)
        let live = Snapshot.picture(of: window)
        let anew = show(controller)
        let expected = Snapshot.picture(of: anew)
        close(anew)
        if let difference = Snapshot.difference(expected, live) {
            for (name, picture) in [("expected", expected), ("live", live)] {
                let attachment = XCTAttachment(image: picture)
                attachment.name = "\(what)-\(name)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            XCTFail("\(what): \(difference)", file: file, line: line)
        }
    }

    private func show(_ controller: GameController) -> UIWindow {
        let window = Snapshot.window(GameScreen(controller: controller, onRestart: {}, onExit: {}), on: Snapshot.Device.all.last!)
        window.layoutIfNeeded()
        Snapshot.pump(0.5)
        return window
    }

    private func close(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }
}
