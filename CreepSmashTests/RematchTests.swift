import XCTest
@testable import CreepSmash

/// What the result panel of an online game says below "Rematch" (`OnlineRound.Rematch`).
@MainActor
final class RematchTests: XCTestCase {
    private var language: String?

    override func setUp() {
        super.setUp()
        language = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        UserDefaults.standard.set(AppLanguage.en.rawValue, forKey: AppLanguage.storageKey)
    }

    override func tearDown() {
        UserDefaults.standard.set(language, forKey: AppLanguage.storageKey)
        super.tearDown()
    }

    func testNoNoteWhileARematchIsPossible() {
        XCTAssertNil(OnlineRound.Rematch(possible: true).unavailableNote)
    }

    func testTheOthersHaveLeft() {
        XCTAssertEqual(OnlineRound.Rematch(possible: false).unavailableNote, "The others have left.")
    }

    /// Out after the pause limit, or the own connection was dropped: the others may still play.
    func testThisDeviceIsNoLongerConnected() {
        let rematch = OnlineRound.Rematch(possible: false, connected: false)
        XCTAssertEqual(rematch.unavailableNote, "You are no longer connected.")
    }

    func testGermanText() {
        UserDefaults.standard.set(AppLanguage.de.rawValue, forKey: AppLanguage.storageKey)
        XCTAssertEqual(OnlineRound.Rematch(possible: false, connected: false).unavailableNote,
                       "Du bist nicht mehr verbunden.")
    }
}
