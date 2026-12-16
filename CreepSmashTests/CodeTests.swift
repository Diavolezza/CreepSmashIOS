import XCTest
@testable import CreepSmash

/// The codes of a round: nearby (4 characters, 5 from older versions) and Game Center (3+3).
@MainActor
final class CodeTests: XCTestCase {
    func testNearbyCodesHaveFourUnambiguousCharacters() {
        for _ in 0..<200 {
            let code = Matchmaker.makeCode()
            XCTAssertEqual(code.count, 4)
            XCTAssertTrue(code.allSatisfy(Matchmaker.codeAlphabet.contains), code)
            XCTAssertFalse(code.contains { "01OI".contains($0) }, code)
        }
    }

    func testNearbyCodesOfFourAndFiveCharactersAreAccepted() {
        XCTAssertEqual(Matchmaker.normalize(" k7-qx "), "K7QX")
        XCTAssertEqual(Matchmaker.normalize("k7qx2m"), "K7QX2", "at most five")
        XCTAssertEqual(Matchmaker.normalize("0O1I"), "", "characters that are not in the alphabet")
        XCTAssertTrue(Matchmaker.isComplete("K7QX"))
        XCTAssertTrue(Matchmaker.isComplete("K7QX2"), "a code of 1.2.13")
        XCTAssertFalse(Matchmaker.isComplete("K7Q"))
    }

    func testGameCenterCodesHaveThreePlusThreeCharacters() {
        for _ in 0..<200 {
            let code = GameCenter.makePartyCode()
            XCTAssertEqual(code.count, 7)
            XCTAssertEqual(code.split(separator: "-").map(\.count), [3, 3])
            XCTAssertTrue(code.replacingOccurrences(of: "-", with: "").allSatisfy(GameCenter.partyCodeAlphabet.contains), code)
        }
    }

    func testGameCenterCodesAreFoundAlsoWithoutTheDash() {
        XCTAssertEqual(GameCenter.partyCode(fromInput: "7hq-x2m"), "7HQ-X2M")
        XCTAssertEqual(GameCenter.partyCode(fromInput: "7hqx2m"), "7HQ-X2M")
        XCTAssertEqual(GameCenter.partyCode(fromInput: "2345CFGH"), "2345-CFGH", "Game Center's longer codes")
        XCTAssertEqual(GameCenter.partyCode(fromInput: "2345-CFGH"), "2345-CFGH")
        XCTAssertEqual(GameCenter.partyCode(fromInput: "K7QX2"), "K7QX2", "odd length: left as it is")
    }

    func testGameCenterTakesTheOwnCodes() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("party codes need iOS 26") }
        for _ in 0..<50 {
            let code = GameCenter.makePartyCode()
            XCTAssertTrue(GameCenter.isValidPartyCode(code), code)
        }
        XCTAssertTrue(GameCenter.isValidPartyCode(GameCenter.partyCode(fromInput: "7hqx2m")))
    }

    func testARefusedOwnCodeFallsBackToGameCentersCode() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("party codes need iOS 26") }
        let own = GameCenter.makePartyCode()
        XCTAssertEqual(try GameCenter.startWithOwnCode(own, own: { $0 }, apple: { "2345-CFGH" }), own)
        XCTAssertEqual(try GameCenter.startWithOwnCode(own, own: { _ in throw CocoaError(.featureUnsupported) },
                                                       apple: { "2345-CFGH" }), "2345-CFGH")
        XCTAssertEqual(try GameCenter.startWithOwnCode("AB-CD", own: { $0 }, apple: { "2345-CFGH" }), "2345-CFGH",
                       "not a valid code")
        XCTAssertThrowsError(try GameCenter.startWithOwnCode(own, own: { _ in throw CocoaError(.featureUnsupported) },
                                                             apple: { throw CocoaError(.featureUnsupported) }))
    }
}
