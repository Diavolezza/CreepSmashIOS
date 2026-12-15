import XCTest
import Foundation
@testable import CreepSmashCore

/// The parts of `NetworkMatch` that work without connections: round-trip measurement and input delay,
/// and how a new host puts together the packets after a handover.
final class NetworkPartsTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    // MARK: Round trip

    func testAPingGoesOutFirstAndThenEveryTwoSeconds() {
        var meter = RoundTripMeter()
        var first = NetBundle(player: 0, upTo: 1)
        meter.stamp(&first, now: start)
        XCTAssertEqual(first.ping, RoundTripMeter.milliseconds(start.timeIntervalSinceReferenceDate))
        var soon = NetBundle(player: 0, upTo: 2)
        meter.stamp(&soon, now: start + 1)
        XCTAssertNil(soon.ping)
        var later = NetBundle(player: 0, upTo: 3)
        meter.stamp(&later, now: start + 2)
        XCTAssertNotNil(later.ping)
    }

    func testTheAnswerToAPingIncludesTheTimeItWasHeld() {
        var meter = RoundTripMeter()
        let incoming = NetBundle(player: 1, upTo: 5, ping: 5_000)
        XCTAssertFalse(meter.measure(incoming, from: 1, localPlayer: 0, now: start), "no pong, nothing measured")
        var answer = NetBundle(player: 0, upTo: 6)
        meter.stamp(&answer, now: start + 0.03)
        XCTAssertEqual(answer.pongs, [1: 5_030])
    }

    func testRoundTripsAreMeasuredAndTheWorstCounts() {
        var meter = RoundTripMeter()
        let sent = RoundTripMeter.milliseconds(start.timeIntervalSinceReferenceDate)
        XCTAssertTrue(meter.measure(NetBundle(player: 1, upTo: 5, pongs: [0: sent]), from: 1, localPlayer: 0, now: start + 0.12))
        XCTAssertTrue(meter.measure(NetBundle(player: 2, upTo: 5, pongs: [0: sent]), from: 2, localPlayer: 0, now: start + 0.3))
        XCTAssertEqual(meter.worst { _ in true }, 300)
        XCTAssertEqual(meter.worst { $0 == 1 }, 120)
        XCTAssertNil(meter.worst { _ in false })
    }

    func testImplausibleRoundTripsAreIgnored() {
        var meter = RoundTripMeter()
        let now = RoundTripMeter.milliseconds(start.timeIntervalSinceReferenceDate)
        XCTAssertFalse(meter.measure(NetBundle(player: 1, upTo: 5, pongs: [0: now + 1_000]), from: 1, localPlayer: 0, now: start))
        XCTAssertFalse(meter.measure(NetBundle(player: 1, upTo: 5, pongs: [0: now - 31_000]), from: 1, localPlayer: 0, now: start))
        XCTAssertFalse(meter.measure(NetBundle(player: 1, upTo: 5, pongs: [0: .min]), from: 1, localPlayer: 0, now: start))
        XCTAssertFalse(meter.measure(NetBundle(player: 1, upTo: 5, pongs: [2: now]), from: 1, localPlayer: 0, now: start),
                       "a pong for another player")
        XCTAssertNil(meter.worst { _ in true })
    }

    func testInputDelayFollowsTheRoundTrip() {
        func delay(_ rtt: Int?, relayed: Bool = false, bundle: Int = 1) -> Int {
            RoundTripMeter.inputDelay(roundTrip: rtt, relayed: relayed, bundleTicks: bundle, rules: .standard, maxDelay: 8)
        }
        XCTAssertEqual(delay(nil), 4, "not measured yet: the delay of the rules")
        XCTAssertEqual(delay(200), 5, "two people: half the round trip (2 ticks) + bundle + reserve")
        XCTAssertEqual(delay(200, relayed: true), 7, "via the host: the whole round trip")
        XCTAssertEqual(delay(1_000, relayed: true), 8, "at most 400 ms")
        XCTAssertEqual(delay(nil, bundle: 10), 11, "the bundle interval goes beyond the limit")
    }

    // MARK: Handover

    func testTheNewHostCollectsThePacketsOfAllDevices() {
        let own = (10...12).map { NetPacket(player: 0, tick: $0, commands: []) }
        let command = ScheduledCommand(tick: 13, player: 1, sequence: 1, command: .sendCreeps(type: .mercury, count: 1))
        let resync = NetResync(player: 2, nextTick: 11, packets: [NetPacket(player: 1, tick: 13, commands: [command]),
                                                                  NetPacket(player: 2, tick: 10, commands: [])])
        let (packets, ended) = NetworkMatch.resumption(own: own, ownTick: 12, resyncs: [resync], humans: [0, 1, 2],
                                                       continuing: [0, 2])
        // From the earliest tick a device is at (11), ordered by tick and player.
        XCTAssertEqual(packets.map { [$0.tick, $0.player] }, [[11, 0], [12, 0], [13, 1]])
        XCTAssertEqual(packets.last?.commands, [command])
        // Player 1 did not come along: out after its last known packet (tick 13).
        XCTAssertEqual(ended, [NetEnd(player: 1, tick: 14)])
    }

    func testAPlayerWithoutPacketsDropsOutNotBeforeTheLatestTick() {
        let (_, ended) = NetworkMatch.resumption(own: [], ownTick: 40, resyncs: [NetResync(player: 2, nextTick: 45, packets: [])],
                                                 humans: [0, 1, 2], continuing: [0, 2])
        XCTAssertEqual(ended, [NetEnd(player: 1, tick: 45)])
    }
}
