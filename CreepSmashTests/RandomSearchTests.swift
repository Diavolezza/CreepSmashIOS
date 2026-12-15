import XCTest
import CreepSmashCore
@testable import CreepSmash

/// The search for random opponents ends after the search time even when Game Center finds nobody: then the
/// player plays against computers. The hint on the card never counts the player's own searches.
@MainActor
final class RandomSearchTests: XCTestCase {
    func testNobodyFoundStartsARoundWithComputers() async throws {
        let services = TestServices()
        let matchmaker = Matchmaker(gameCenter: services)
        matchmaker.searchTime = 0.3
        var started: NetworkMatch?
        matchmaker.onMatch = { match, session in
            started = match
            XCTAssertNil(session)
        }
        matchmaker.searchingOnline(.random, name: "Anna")
        XCTAssertEqual(matchmaker.state, .searchingOnline(.random))
        XCTAssertNotNil(matchmaker.searchEndsAt, "the dialog counts down")
        try await Task.sleep(for: .seconds(1))
        let match = try XCTUnwrap(started, "the search must end by itself")
        XCTAssertEqual(match.setup.names.count, 4)
        XCTAssertEqual(match.setup.names[0], "Anna")
        XCTAssertEqual(match.setup.computers, [nil, .normal, .normal, .normal])
        XCTAssertNotNil(GameMap.named(match.setup.mapID), "a built-in map")
        XCTAssertEqual(services.cancelledSearches, 1, "Game Center stops looking")
        XCTAssertEqual(matchmaker.state, .idle)
        XCTAssertNil(matchmaker.searchEndsAt)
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
