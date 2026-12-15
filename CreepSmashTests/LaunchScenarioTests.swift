import XCTest
import CreepSmashCore
@testable import CreepSmash

/// Launch arguments for screenshots, demos and tests (`LaunchScenario`).
final class LaunchScenarioTests: XCTestCase {
    private func scenario(_ text: String) -> LaunchScenario {
        LaunchScenario(arguments: ["CreepSmash"] + text.split(separator: " ").map(String.init))
    }

    func testNoArgumentsStartsNothing() {
        let launch = scenario("")
        XCTAssertNil(launch.start)
        XCTAssertFalse(launch.autopilot)
        XCTAssertEqual(launch.demoTicks, 3_600)
        XCTAssertNil(launch.mapID)
    }

    func testHostWithAutoStartAndComputers() {
        let launch = scenario("-host AB12C -startWhen 3 -cpu hard -autopilot -playerName Anna")
        XCTAssertEqual(launch.start, .host(code: "AB12C", startWhen: 3, computers: .hard))
        XCTAssertTrue(launch.autopilot)
    }

    func testJoinAndQuick() {
        XCTAssertEqual(scenario("-join XY34Z").start, .join(code: "XY34Z"))
        XCTAssertEqual(scenario("-quick").start, .quick)
    }

    /// One start only, in this order: demo, play, resume, host, join, quick.
    func testTheDemoWinsOverOtherStarts() {
        XCTAssertEqual(scenario("-quick -host AB12C -demo").start, .demo)
        XCTAssertEqual(scenario("-join XY34Z -resume").start, .resume)
    }

    /// A flag that needs a value but has none at the end is ignored.
    func testMissingValueIsIgnored() {
        XCTAssertNil(scenario("-host").start)
        XCTAssertNil(scenario("-quitAfter").quitAfter)
    }

    func testDemoOptions() {
        let launch = scenario("-demo -demoTicks 99999 -opponentNames Anna,Bert,Cleo -placing -map neon")
        XCTAssertEqual(launch.start, .demo)
        XCTAssertEqual(launch.demoTicks, 60_000)
        XCTAssertEqual(launch.opponentNames, ["Anna", "Bert", "Cleo"])
        XCTAssertTrue(launch.placing)
        XCTAssertFalse(launch.selectTower)
        XCTAssertEqual(launch.mapID, "neon")
        XCTAssertEqual(scenario("-demoTicks -5").demoTicks, 0)
    }

    func testOnlineTestOptions() {
        let launch = scenario("-join XY34Z -pauseAfter 20 -resumeAfter 8 -quitAfter 30.5 -bundleTicks 3 -rematch -startLives 3")
        XCTAssertEqual(launch.pauseAfter, 20)
        XCTAssertEqual(launch.resumeAfter, 8)
        XCTAssertEqual(launch.quitAfter, 30.5)
        XCTAssertEqual(launch.bundleTicks, 3)
        XCTAssertTrue(launch.rematch)
        XCTAssertEqual(launch.startLives, 3)
    }

    func testPages() {
        let launch = scenario("-records -report -multiplayer -multiplayerAfter 2 -landscape -sampleProgress -simReport")
        XCTAssertTrue(launch.showRecords && launch.showReport && launch.showMultiplayer)
        XCTAssertEqual(launch.multiplayerAfter, 2)
        XCTAssertTrue(launch.landscape && launch.sampleProgress && launch.simulatedReport)
    }
}
