import SwiftUI
import XCTest
import CreepSmashCore
@testable import CreepSmash

/// Pictures of the main screens on the small and large iPhone and on the iPad, all in landscape. They are
/// the safety net for restructuring the views: what the player sees must stay the same.
///
/// Fixed content: games with a fixed seed and fixed opponents, advanced by hand (no display link), the
/// time for drawing frozen (`RenderClock`), no animations, English (one German menu), a known player and
/// no saved game. The app's own settings and saved game are put back afterwards.
@MainActor
final class ScreenSnapshotTests: XCTestCase {
    private static var defaults: [String: Any]?
    private static var savedGame: Data?
    private static var savedGameURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("saved-game.json")
    }

    override class func setUp() {
        super.setUp()
        MainActor.assumeIsolated {
            let domain = Bundle.main.bundleIdentifier!
            defaults = UserDefaults.standard.persistentDomain(forName: domain)
            savedGame = try? Data(contentsOf: savedGameURL)
            SavedGameStore.clear()
            UserDefaults.standard.setPersistentDomain([
                AppLanguage.storageKey: AppLanguage.en.rawValue,
                "playerName": "Tester",
                TourView.seenKey: true,
                SoundManager.Key.enabled: false,
                SoundManager.Key.music: false,
            ], forName: domain)
            RenderClock.fixed = Date(timeIntervalSinceReferenceDate: 800_000_000)
            UIView.setAnimationsEnabled(false)
            Snapshot.landscape()
            Snapshot.pump(0.3)
        }
    }

    override class func tearDown() {
        MainActor.assumeIsolated {
            let domain = Bundle.main.bundleIdentifier!
            UserDefaults.standard.setPersistentDomain(defaults ?? [:], forName: domain)
            SavedGameStore.clear()
            if let savedGame { try? savedGame.write(to: savedGameURL) }
            RenderClock.fixed = nil
            UIView.setAnimationsEnabled(true)
        }
        super.tearDown()
    }

    override func tearDown() {
        UserDefaults.standard.set(AppLanguage.en.rawValue, forKey: AppLanguage.storageKey)
        SavedGameStore.clear()
        super.tearDown()
    }

    // MARK: Screens

    func testMenu() {
        for device in Snapshot.Device.all {
            Snapshot.assert(menu, named: "menu", on: device)
        }
    }

    func testMenuGerman() {
        UserDefaults.standard.set(AppLanguage.de.rawValue, forKey: AppLanguage.storageKey)
        for device in Snapshot.Device.all {
            Snapshot.assert(menu, named: "menu-de", on: device)
        }
    }

    func testGameTwoPlayers() {
        for device in Snapshot.Device.all {
            let controller = game(opponents: [.normal], ticks: 1_500)
            Snapshot.assert(screen(controller), named: "game-2", on: device)
        }
    }

    func testGameFourPlayers() {
        for device in Snapshot.Device.all {
            let controller = game(opponents: [.normal, .normal, .normal], ticks: 1_500)
            Snapshot.assert(screen(controller), named: "game-4", on: device)
        }
    }

    func testPause() {
        for device in Snapshot.Device.all {
            let controller = game(opponents: [.normal], ticks: 1_500)
            // Set directly: `setPaused` would also save the game.
            controller.isPaused = true
            Snapshot.assert(screen(controller), named: "pause", on: device)
        }
    }

    func testFinishedWon() {
        for device in Snapshot.Device.all {
            let controller = game(opponents: [.easy], ticks: 60_000, pilot: .hard)
            XCTAssertTrue(controller.game.isFinished)
            XCTAssertEqual(controller.game.winner, controller.me)
            Snapshot.assert(screen(controller), named: "finished-won", on: device)
        }
    }

    func testMapEditor() throws {
        try XCTSkipUnless(Features.customMaps, "own maps are switched off in this build")
        for device in Snapshot.Device.all {
            let editor = MapEditorView(id: nil, map: CustomMap(copying: .blue), onTestGame: { _ in })
            // The board picture is drawn in the background; the tool hint stays for 3 s.
            Snapshot.assert(editor, named: "map-editor", on: device, settle: 1.2)
        }
    }

    // MARK: Content

    private var menu: some View {
        MenuView(level: .constant(.normal), mapID: .constant(GameMap.blue.id), playerName: .constant("Tester"),
                 showMultiplayer: .constant(false), matchmaker: Matchmaker(gameCenter: TestServices()), onStart: {}, onResume: {},
                 showWorkshop: .constant(false))
    }

    private func screen(_ controller: GameController) -> some View {
        GameScreen(controller: controller, onRestart: {}, onExit: {})
    }

    /// A game against the computer on the map Blue, played by an autopilot for the player up to `ticks`
    /// (or its end). It stands still: the snapshot shows exactly this tick.
    private func game(opponents: [Bot.Level], ticks: Int, pilot: Bot.Level = .normal) -> GameController {
        let names = opponents.count == 1 ? ["Computer"] : opponents.indices.map { "CPU\($0 + 1)" }
        let match = LocalMatch(map: .blue, playerName: "Tester", opponents: opponents, opponentNames: names, seed: 7)
        let mode: GameMode = opponents.count == 1 ? .computer(opponents[0]) : .computerGroup(opponents[0], opponents: opponents.count)
        let controller = GameController(match: match, mode: mode, services: TestServices().game)
        controller.runsByItself = false
        controller.autopilot = Bot(player: match.localPlayer, level: pilot, map: .blue)
        controller.fastForward(ticks: ticks)
        controller.autopilot = nil
        return controller
    }
}
