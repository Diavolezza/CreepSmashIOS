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

    func testOwnRecentSearchesAreNotCountedAsOthers() {
        let now = Date()
        let own = [now.addingTimeInterval(-10), now.addingTimeInterval(-50), now.addingTimeInterval(-200)]
        XCTAssertEqual(GameCenter.othersSearching(total: 2, ownSearches: own, now: now), 0, "two of them are mine")
        XCTAssertEqual(GameCenter.othersSearching(total: 3, ownSearches: own, now: now), 1)
        XCTAssertEqual(GameCenter.othersSearching(total: 1, ownSearches: [], now: now), 1)
        XCTAssertEqual(GameCenter.othersSearching(total: 0, ownSearches: own, now: now), 0, "never below zero")
    }
}
