import XCTest
import Foundation
@testable import CreepSmashCore

/// The wire format of the network messages: devices with the same protocol version must understand each other,
/// whatever was refactored in between. One sample of every message is recorded in `MessageFormat.json`.
///
/// The recorded JSON must decode to the sample, and the sample must encode to the same JSON (compared as
/// JSON objects: the order of the keys does not matter). If the format changes on purpose, the protocol
/// version goes up and the samples are recorded again: delete the file and run the tests twice.
final class MessageFormatTests: XCTestCase {
    private static var fileURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("MessageFormat.json")
    }

    private static let commands: [ScheduledCommand] = [
        ScheduledCommand(tick: 10, player: 1, sequence: 1, command: .buildTower(kind: .splash, cell: GridPoint(x: 3, y: 7))),
        ScheduledCommand(tick: 10, player: 1, sequence: 2, command: .upgradeTower(id: 4)),
        ScheduledCommand(tick: 11, player: 1, sequence: 3, command: .sellTower(id: 4)),
        ScheduledCommand(tick: 12, player: 1, sequence: 4, command: .setStrategy(towerId: 5, strategy: .strongest, locked: true)),
        ScheduledCommand(tick: 13, player: 1, sequence: 5, command: .sendCreeps(type: .mercury, count: 3)),
        ScheduledCommand(tick: 14, player: 1, sequence: 6, command: .setSendMode(.random)),
        ScheduledCommand(tick: 15, player: 1, sequence: .max, command: .surrender),
    ]

    private static let samples: [String: NetMessage] = [
        "hello": .hello(protocolVersion: 8, name: "Anna"),
        "lobby": .lobby(LobbyInfo(mapID: "canyon", seats: [.human(name: "Anna"), .open, .computer(.hard)], you: 1)),
        "welcome": .welcome(MatchSetup(mapID: "neon", names: ["Anna", "Bert", "CPU1"], computers: [nil, nil, .easy],
                                       seed: 42, code: "ROUND"), player: 1),
        "reject": .reject(reason: LobbyFailure.full.rawValue),
        "inputs": .inputs(NetBundle(player: 1, upTo: 15, commands: commands, hashes: [NetHash(tick: 20, value: 1234567890123)],
                                    ping: 987_654_321, pongs: [0: 123_456])),
        "inputs-empty": .inputs(NetBundle(player: 2, upTo: 16)),
        "pause": .pause(player: 2, on: true),
        "pauseExpired": .pauseExpired(player: 2),
        "dropped": .dropped(player: 3),
        "desynced": .desynced(tick: 400),
        "leave": .leave,
        "resync": .resync(NetResync(player: 2, nextTick: 30, packets: [NetPacket(player: 2, tick: 29, commands: Array(commands.prefix(2)))])),
        "resume": .resume(packets: [NetPacket(player: 1, tick: 30, commands: [])], ended: [NetEnd(player: 0, tick: 31)]),
        "rematch": .rematch(player: 1),
    ]

    func testMessagesKeepTheirFormat() throws {
        var recorded = Self.loadSamples()
        var missing: [String] = []
        for (name, message) in Self.samples.sorted(by: { $0.key < $1.key }) {
            let data = message.encoded()
            guard let stored = recorded[name] else {
                recorded[name] = String(decoding: data, as: UTF8.self)
                missing.append(name)
                continue
            }
            XCTAssertEqual(NetMessage.decode(Data(stored.utf8)), message, "\(name): the recorded message decodes differently")
            let now = try JSONSerialization.jsonObject(with: data) as? NSDictionary
            let then = try JSONSerialization.jsonObject(with: Data(stored.utf8)) as? NSDictionary
            XCTAssertEqual(now, then, "\(name): encoded differently than recorded")
        }
        if !missing.isEmpty {
            Self.saveSamples(recorded)
            XCTFail("no recorded format yet for \(missing.joined(separator: ", ")), recorded now. Run the tests again.")
        }
    }

    private static func loadSamples() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private static func saveSamples(_ recorded: [String: String]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(recorded).write(to: fileURL)
    }
}
