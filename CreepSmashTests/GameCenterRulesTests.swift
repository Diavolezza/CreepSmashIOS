import XCTest
import CreepSmashCore
@testable import CreepSmash

/// The parts of the Game Center code that work without Game Center (it cannot be used in the simulator):
/// what travels with a leaderboard score and how a typed party code is cleaned.
@MainActor
final class GameCenterRulesTests: XCTestCase {
    func testMapAndLivesTravelWithAScore() {
        for (index, map) in GameMap.all.enumerated() {
            let context = GameCenter.context(mapID: map.id, lives: 17)
            XCTAssertEqual(context, 1 + index * 100 + 17)
            let back = GameCenter.mapAndLives(context: context)
            XCTAssertEqual(back?.mapID, map.id)
            XCTAssertEqual(back?.lives, 17)
        }
    }

    func testLivesAreKeptWithinTwoDigits() {
        XCTAssertEqual(GameCenter.mapAndLives(context: GameCenter.context(mapID: GameMap.blue.id, lives: 250))?.lives, 99)
        XCTAssertEqual(GameCenter.mapAndLives(context: GameCenter.context(mapID: GameMap.blue.id, lives: -3))?.lives, 0)
    }

    func testUnknownMapsAndContextsCarryNothing() {
        XCTAssertEqual(GameCenter.context(mapID: "u:0123456789abcdef", lives: 5), 0, "own maps have no leaderboard context")
        XCTAssertNil(GameCenter.mapAndLives(context: 0))
        XCTAssertNil(GameCenter.mapAndLives(context: -5))
        XCTAssertNil(GameCenter.mapAndLives(context: 1 + GameMap.all.count * 100), "a map index from a newer version")
    }

    func testTypedPartyCodesAreCleaned() {
        XCTAssertEqual(GameCenter.normalizePartyCode("ab12-cd34"), "AB12-CD34")
        XCTAssertEqual(GameCenter.normalizePartyCode(" ab 12 – cd34!"), "AB12CD34", "only letters, digits and the dash")
        XCTAssertEqual(GameCenter.normalizePartyCode("äöü-ÄÖÜ"), "-", "no letters outside ASCII")
        XCTAssertEqual(GameCenter.normalizePartyCode(String(repeating: "A", count: 40)).count, 13)
    }
}
