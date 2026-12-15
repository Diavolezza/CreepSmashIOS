import XCTest
import Foundation
@testable import CreepSmashCore

/// Reference games: whole games between computer opponents whose course is recorded in
/// `ReferenceGames.json` (a checksum every 1,000 ticks, the last tick and the winner).
///
/// A refactoring must not change how a game runs, not even by one tick. Any change to rules, simulation,
/// bots or the lockstep shows up here, with the first tick at which the games differ. If a change of the
/// game is intended, it needs a new simulation or protocol version, and the references are recorded again:
/// delete the entries (or the whole file) and run the tests twice. The first run writes the new values and fails.
final class ReferenceGameTests: XCTestCase {
    /// One recorded game.
    struct Course: Codable, Equatable {
        var checksums: [String]
        var lastTick: Int
        var winner: Int?
    }

    private static let checkpointTicks = 1_000
    /// No reference game lasts longer (about 33 minutes of play).
    private static let tickLimit = 40_000

    private static var fileURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("ReferenceGames.json")
    }

    // MARK: Games on one device

    func testGamesOnOneDeviceRunAsRecorded() {
        for (index, map) in GameMap.all.enumerated() {
            var rules = Rules.standard
            rules.startLives = 5
            let match = LocalMatch(map: map, rules: rules, playerName: "P0", opponents: [.easy, .normal, .hard],
                                   seed: UInt64(index) &+ 7)
            var pilot = Bot(player: 0, level: .hard, map: map, style: Bot.Style.varied(count: 4, seed: 99)[index % 4])
            var course = Course(checksums: [], lastTick: 0, winner: nil)
            while !match.game.isFinished && match.game.tick < Self.tickLimit {
                for c in pilot.think(game: match.game) { match.issue(c) }
                match.advance()
                record(match.game, into: &course)
            }
            course.lastTick = match.game.tick
            course.winner = match.game.winner
            check("local-\(map.id)", course)
        }
    }

    func testTwoPlayersOnOneDeviceRunAsRecorded() {
        let match = LocalMatch(map: .blue, playerName: "P0", opponents: [.hard], seed: 3)
        var pilot = Bot(player: 0, level: .normal, map: .blue)
        var course = Course(checksums: [], lastTick: 0, winner: nil)
        while !match.game.isFinished && match.game.tick < Self.tickLimit {
            for c in pilot.think(game: match.game) { match.issue(c) }
            match.advance()
            record(match.game, into: &course)
        }
        course.lastTick = match.game.tick
        course.winner = match.game.winner
        check("local-blue-duel", course)
    }

    // MARK: Games over the network

    func testTwoDevicesRunAsRecorded() {
        playOnline("net-2", guests: ["Bert"], computers: [], latency: 2)
    }

    func testTwoDevicesWithComputersRunAsRecorded() {
        // The computers of online games (`Bot.improved == false`) are covered only here and in NetworkTests.
        playOnline("net-2+2", guests: ["Bert"], computers: [.normal, .hard], latency: 3)
    }

    func testFourDevicesRunAsRecorded() {
        playOnline("net-4", guests: ["Bert", "Cleo", "Dora"], computers: [], latency: 4)
    }

    /// Plays a game over the simulated network with a simulated clock (20 frames per second), so the
    /// measured round trip and with it the input delay are the same on every run.
    private func playOnline(_ name: String, guests: [String], computers: [Bot.Level], latency: Int,
                            file: StaticString = #filePath, line: UInt = #line) {
        let net = FakeNetwork(latency: latency)
        var now = Date(timeIntervalSince1970: 1_000_000)
        let lobby = HostLobby(mapID: "canyon", rules: Rules.standard, name: "Anna",
                              seats: 1 + guests.count + computers.count, code: "REF")
        var guestLobbies: [GuestLobby] = []
        var matches: [Int: NetworkMatch] = [:]
        for (index, guest) in guests.enumerated() {
            let (a, b) = net.pair()
            lobby.add(a)
            let guestLobby = GuestLobby(transport: b, name: guest)
            guestLobby.onResult = { if case let .ready(match) = $0 { matches[index] = match } }
            guestLobbies.append(guestLobby)
            settle(net)
        }
        for (k, level) in computers.enumerated() {
            lobby.setComputer(seat: 1 + guests.count + k, level: level)
        }
        guard let host = lobby.start(seed: 42) else { return XCTFail("the lobby did not start", file: file, line: line) }
        settle(net)
        let devices = [host] + guests.indices.compactMap { matches[$0] }
        guard devices.count == 1 + guests.count else { return XCTFail("a guest did not join", file: file, line: line) }
        for d in devices { d.clock = { now } }

        let levels: [Bot.Level] = [.hard, .normal, .easy, .normal]
        var pilots = devices.map { Bot(player: $0.localPlayer, level: levels[$0.localPlayer], map: $0.game.map) }
        var course = Course(checksums: [], lastTick: 0, winner: nil)
        var frame = 0
        while !devices.allSatisfy(\.game.isFinished) && frame < 4 * Self.tickLimit {
            frame += 1
            net.now += 1
            now += 0.05
            net.deliver()
            for (i, device) in devices.enumerated() {
                for c in pilots[i].think(game: device.game) { device.issue(c) }
                let before = device.game.tick
                device.advance()
                if i == 0, device.game.tick != before { record(device.game, into: &course) }
            }
        }
        XCTAssertTrue(devices.allSatisfy(\.game.isFinished), "\(name): the game did not end", file: file, line: line)
        for d in devices.dropFirst() {
            XCTAssertEqual(d.game.checksum(), host.game.checksum(), "\(name): devices differ", file: file, line: line)
        }
        course.lastTick = host.game.tick
        course.winner = host.game.winner
        check(name, course, file: file, line: line)
    }

    private func settle(_ net: FakeNetwork) {
        for _ in 0..<(3 * net.latency + 3) { net.now += 1; net.deliver() }
    }

    // MARK: Recording and comparing

    private func record(_ game: Game, into course: inout Course) {
        if game.tick % Self.checkpointTicks == 0 {
            course.checksums.append(String(game.checksum(), radix: 16))
        }
    }

    private func check(_ name: String, _ course: Course, file: StaticString = #filePath, line: UInt = #line) {
        var references = Self.loadReferences()
        guard let expected = references[name] else {
            references[name] = course
            Self.saveReferences(references)
            return XCTFail("\(name): no reference yet, recorded now. Run the tests again.", file: file, line: line)
        }
        guard expected != course else { return }
        if let first = zip(expected.checksums, course.checksums).enumerated().first(where: { $0.element.0 != $0.element.1 }) {
            XCTFail("\(name): the game differs from tick \(first.offset * Self.checkpointTicks + 1) "
                    + "to \((first.offset + 1) * Self.checkpointTicks)", file: file, line: line)
        } else {
            XCTFail("\(name): last tick \(course.lastTick) (expected \(expected.lastTick)), "
                    + "winner \(course.winner.map(String.init) ?? "none") (expected \(expected.winner.map(String.init) ?? "none"))",
                    file: file, line: line)
        }
    }

    /// Tests run in parallel processes only with `--parallel`; without it this file is read and written by one process.
    private static func loadReferences() -> [String: Course] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: Course].self, from: data)) ?? [:]
    }

    private static func saveReferences(_ references: [String: Course]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(references).write(to: fileURL)
    }
}
