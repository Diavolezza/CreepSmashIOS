#if ENERGY
import SwiftUI
import XCTest
import CreepSmashCore
@testable import CreepSmash

/// Energy measurement in the Simulator, started by `tools/energy/mac.sh` (only compiled with the condition
/// ENERGY, so never part of the normal tests). Each scene shows the real screen running by itself – fixed
/// seed, fixed map, autopilot – and appends one CSV line with what the app process used in 30 seconds.
@MainActor
final class EnergyRunTests: XCTestCase {
    private static let seconds = Double(ProcessInfo.processInfo.environment["ENERGY_SECONDS"] ?? "") ?? 30
    private var window: UIWindow?

    override func setUp() async throws {
        continueAfterFailure = false
        UserDefaults.standard.set(AppLanguage.en.rawValue, forKey: AppLanguage.storageKey)
        // The app's own start screen would be animated behind the measured one.
        try await Task.sleep(for: .seconds(2))
        for window in Snapshot.scene.windows {
            window.rootViewController?.dismiss(animated: false)
            window.rootViewController = nil
            window.isHidden = true
        }
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
    }

    /// The counters of the kernel make sense here: twice the work, twice the instructions; CPU time as
    /// `getrusage` sees it; a clock rate and instructions per cycle that this Mac can have.
    func testCountersArePlausible() throws {
        func work(_ n: Int) -> Usage {
            let start = Usage.now()
            var x = 1.0
            for i in 0..<n { x = (x + Double(i)).squareRoot() }
            XCTAssertGreaterThan(x, 0)
            return Usage.now() - start
        }
        _ = work(10_000_000)
        let one = work(100_000_000), two = work(200_000_000)
        print(String(format: "ENERGY-CHECK 100M loops: %.1f M instructions, %.1f M cycles, %.3f s; 200M: %.1f M, %.1f M, %.3f s; %.2f GHz; getrusage %.3f s; %.3f J, %.3f J",
                     one.instructions / 1e6, one.cycles / 1e6, one.cpuSeconds,
                     two.instructions / 1e6, two.cycles / 1e6, two.cpuSeconds,
                     two.cycles / two.cpuSeconds / 1e9, two.rusageSeconds,
                     one.joules, two.joules))
        XCTAssertEqual(two.instructions / one.instructions, 2, accuracy: 0.05)
        XCTAssertEqual(two.cpuSeconds, two.rusageSeconds, accuracy: 0.02)
        XCTAssertTrue((0.5...5).contains(two.cycles / two.cpuSeconds / 1e9))
    }

    func testDuel() async throws {
        let controller = try game(map: "rennbahn", opponents: 1)
        controller.fastForward(ticks: 3_600)
        try await measureGame(controller, scene: "duel")
    }

    func testFour() async throws {
        let controller = try game(map: "wurmloch", opponents: 3)
        controller.fastForward(ticks: 3_600)
        try await measureGame(controller, scene: "four")
    }

    /// The last two seconds of a game are played on the screen, so it ends as in the app, effects included.
    func testResult() async throws {
        let rehearsal = try game(map: "rennbahn", opponents: 1, pilot: .hard)
        rehearsal.fastForward(ticks: 60_000)
        XCTAssertTrue(rehearsal.game.isFinished)
        let controller = try game(map: "rennbahn", opponents: 1, pilot: .hard)
        controller.fastForward(ticks: rehearsal.game.tick - 40)
        XCTAssertFalse(controller.game.isFinished)
        show(GameScreen(controller: controller, onRestart: {}, onExit: {}))
        for _ in 0..<100 where !controller.game.isFinished { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(controller.game.isFinished)
        XCTAssertEqual(controller.game.tick, rehearsal.game.tick, "the same game every time")
        try await measure("result", game: controller)
    }

    /// The menu opens the tour by itself (launch argument "-tour", set by the script).
    func testMenuWithTour() async throws {
        XCTAssertTrue(ProcessInfo.processInfo.arguments.contains("-tour"))
        show(MenuView(level: .constant(.normal), mapID: .constant(GameMap.blue.id), playerName: .constant("Tester"),
                      showMultiplayer: .constant(false), matchmaker: Matchmaker(gameCenter: TestServices()),
                      onStart: {}, onResume: {}, showWorkshop: .constant(false)))
        try await Task.sleep(for: .seconds(1))
        XCTAssertNotNil(window?.rootViewController?.presentedViewController, "the tour is open")
        try await measure("tour", game: nil)
    }

    // MARK: Measuring

    private func measureGame(_ controller: GameController, scene: String) async throws {
        show(GameScreen(controller: controller, onRestart: {}, onExit: {}))
        try await measure(scene, game: controller)
        XCTAssertFalse(controller.game.isFinished, "the game must outlast the measurement")
        XCTAssertFalse(controller.isPaused)
    }

    private func measure(_ scene: String, game controller: GameController?) async throws {
        // The first frames (loading pictures, layout) do not count.
        try await Task.sleep(for: .seconds(2))
        let tick = controller?.game.tick ?? 0
        let counts = EnergyCounters.values, clock = ContinuousClock.now, start = Usage.now()
        try await Task.sleep(for: .seconds(Self.seconds))
        let used = Usage.now() - start, elapsed = clock.duration(to: .now) / .seconds(1)
        let counted = EnergyCounters.Item.allCases.map { (EnergyCounters.values[$0] ?? 0) - (counts[$0] ?? 0) }
        let fields = [String(format: "%.3f", elapsed), "\((controller?.game.tick ?? 0) - tick)",
                      String(format: "%.0f", used.instructions), String(format: "%.0f", used.cycles),
                      String(format: "%.4f", used.cpuSeconds), String(format: "%.4f", used.joules)] + counted.map(String.init)
        let line = ([scene] + fields).joined(separator: ",")
        print("ENERGY", line)
        guard let path = ProcessInfo.processInfo.environment["ENERGY_OUT"] else { return }
        let columns = ["scene", "seconds", "ticks", "instructions", "cycles", "cpu_s", "joules"] + EnergyCounters.Item.allCases.map(\.rawValue)
        if !FileManager.default.fileExists(atPath: path) {
            try Data((columns.joined(separator: ",") + "\n").utf8).write(to: URL(fileURLWithPath: path))
        }
        let file = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        try file.seekToEnd()
        try file.write(contentsOf: Data((line + "\n").utf8))
        try file.close()
    }

    // MARK: Content

    private func game(map id: String, opponents: Int, pilot: Bot.Level = .normal) throws -> GameController {
        let map = try XCTUnwrap(GameMap.named(id))
        let names = opponents == 1 ? ["Computer"] : (1...opponents).map { "CPU\($0)" }
        let match = LocalMatch(map: map, playerName: "Tester", opponents: Array(repeating: .easy, count: opponents),
                               opponentNames: names, seed: 7)
        let controller = GameController(match: match, mode: opponents == 1 ? .computer(.easy) : .computerGroup(.easy, opponents: opponents),
                                        services: TestServices().game)
        controller.autopilot = Bot(player: match.localPlayer, level: pilot, map: map)
        return controller
    }

    /// The view full screen in a window of its own, set up like the app's root view.
    private func show(_ view: some View) {
        let window = UIWindow(windowScene: Snapshot.scene)
        window.overrideUserInterfaceStyle = .dark
        Theme.scale = Theme.scale(for: window.bounds.size)
        window.rootViewController = UIHostingController(rootView: view
            .background(Theme.background.ignoresSafeArea())
            .environment(\.locale, AppLanguage.current.locale)
            .services(.live)
            .preferredColorScheme(.dark)
            .tint(Theme.green))
        window.makeKeyAndVisible()
        self.window = window
    }
}

/// What this process has used so far, from the kernel (`proc_pid_rusage`; the Simulator runs the app as a
/// normal process of the Mac).
private struct Usage {
    var instructions = 0.0
    var cycles = 0.0
    var cpuSeconds = 0.0
    var joules = 0.0
    var rusageSeconds = 0.0

    static func now() -> Usage {
        typealias Call = @convention(c) (Int32, Int32, UnsafeMutableRawPointer) -> Int32
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "proc_pid_rusage") else {
            fatalError("proc_pid_rusage is missing")
        }
        // rusage_info_v6: a UUID (16 bytes), then 64-bit values; user time 0, system time 1, instructions 29,
        // cycles 30, energy in nanojoules 40 (the kernel's estimate for this process, Apple silicon only).
        var info = [UInt64](repeating: 0, count: 64)
        let result = info.withUnsafeMutableBytes { unsafeBitCast(symbol, to: Call.self)(getpid(), 6, $0.baseAddress!) }
        precondition(result == 0, "proc_pid_rusage failed")
        let values = info.dropFirst(2)
        func value(_ i: Int) -> Double { Double(values[values.startIndex + i]) }
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
        return Usage(instructions: value(29), cycles: value(30),
                     cpuSeconds: (value(0) + value(1)) * Double(base.numer) / Double(base.denom) / 1e9,
                     joules: value(40) / 1e9,
                     rusageSeconds: seconds(usage.ru_utime) + seconds(usage.ru_stime))
    }

    static func - (a: Usage, b: Usage) -> Usage {
        Usage(instructions: a.instructions - b.instructions, cycles: a.cycles - b.cycles,
              cpuSeconds: a.cpuSeconds - b.cpuSeconds, joules: a.joules - b.joules,
              rusageSeconds: a.rusageSeconds - b.rusageSeconds)
    }
}
#endif
