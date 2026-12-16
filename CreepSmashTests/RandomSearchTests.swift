import XCTest
import CreepSmashCore
@testable import CreepSmash

/// The search for random opponents ends after the search time even when Game Center finds nobody: then the
/// player chooses, and no online round starts with computers only. The hint on the card never counts the
/// player's own searches.
@MainActor
final class RandomSearchTests: XCTestCase {
    func testNobodyFoundOffersAChoiceAndStartsNothing() async throws {
        let services = TestServices()
        let matchmaker = Matchmaker(gameCenter: services)
        matchmaker.searchTime = 0.3
        var started = false
        matchmaker.onMatch = { _, _ in started = true }
        matchmaker.searchingOnline(.random, name: "Anna")
        XCTAssertEqual(matchmaker.state, .searchingOnline(.random))
        XCTAssertNotNil(matchmaker.searchEndsAt, "the dialog counts down")
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(matchmaker.state, .nobodyFound, "the search must end by itself")
        XCTAssertFalse(started, "an online round never starts with computers only")
        XCTAssertEqual(services.cancelledSearches, 1, "Game Center stops looking")
        XCTAssertNil(matchmaker.searchEndsAt)
        // Keep searching: a new search with a new countdown.
        matchmaker.searchingOnline(.random, name: "Anna")
        XCTAssertEqual(matchmaker.state, .searchingOnline(.random))
        XCTAssertNotNil(matchmaker.searchEndsAt)
        matchmaker.cancel()
        XCTAssertEqual(matchmaker.state, .idle)
    }

    func testCancellingEndsTheSearchWithoutAGame() async throws {
        let matchmaker = Matchmaker(gameCenter: TestServices())
        matchmaker.searchTime = 0.3
        var started = false
        matchmaker.onMatch = { _, _ in started = true }
        matchmaker.searchingOnline(.random, name: "Anna")
        matchmaker.cancel()
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(started)
        XCTAssertEqual(matchmaker.state, .idle)
    }

    func testACodeSearchHasNoTimeLimit() async throws {
        let matchmaker = Matchmaker(gameCenter: TestServices())
        matchmaker.searchTime = 0.3
        var started = false
        matchmaker.onMatch = { _, _ in started = true }
        matchmaker.searchingOnline(.party(code: "AB12-CD34", mapID: "neon"), name: "Anna")
        XCTAssertNil(matchmaker.searchEndsAt)
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(started)
    }

    func testTheOwnRecordIsNotCountedAsOthers() {
        let records = [(id: "me", searching: true), (id: "a", searching: true), (id: "b", searching: false)]
        XCTAssertEqual(OnlinePresence.count(records, own: "me"), .init(online: 2, searching: 1, capped: false))
        XCTAssertEqual(OnlinePresence.count([(id: "me", searching: true)], own: "me"),
                       .init(online: 0, searching: 0, capped: false), "only me: nobody else")
        let many = (0..<OnlinePresence.limit).map { (id: "p\($0)", searching: false) }
        XCTAssertTrue(OnlinePresence.count(many, own: "me").capped)
    }
}
