import XCTest
@testable import CreepSmash

/// The note about a newer version in the App Store (`UpdateHint`).
@MainActor
final class UpdateHintTests: XCTestCase {
    private final class FakeLookup: StoreLookup, @unchecked Sendable {
        var release: StoreRelease?
        var calls = 0
        init(_ version: String?) {
            release = version.map { StoreRelease(version: $0, url: URL(string: "https://apps.apple.com/app/id1")!) }
        }
        func latest() async -> StoreRelease? { calls += 1; return release }
    }

    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "UpdateHintTests")!
        defaults.removePersistentDomain(forName: "UpdateHintTests")
    }

    func testOnlyANewerMajorOrMinorVersionCounts() {
        let mine = StoreVersion("1.2.7")!
        XCTAssertTrue(StoreVersion("1.3")!.isNewerRelease(than: mine))
        XCTAssertTrue(StoreVersion("2.0.0")!.isNewerRelease(than: mine))
        XCTAssertTrue(StoreVersion("1.10")!.isNewerRelease(than: StoreVersion("1.9.3")!))
        XCTAssertFalse(StoreVersion("1.2.9")!.isNewerRelease(than: mine), "a patch alone")
        XCTAssertFalse(StoreVersion("1.2")!.isNewerRelease(than: mine))
        XCTAssertFalse(StoreVersion("1.1.40")!.isNewerRelease(than: mine), "the store is behind (TestFlight)")
        XCTAssertFalse(StoreVersion("0.9")!.isNewerRelease(than: mine))
    }

    func testVersionsThatDoNotFitAreIgnored() {
        for text in ["", "1..2", "1.2b", "v1.3", "1.-3", "abc"] {
            XCTAssertNil(StoreVersion(text), text)
        }
        XCTAssertEqual(StoreVersion(" 1.3 ")?.parts, [1, 3])
    }

    func testTheAnswerOfTheStoreIsCheckedNotTrusted() {
        let good = #"{"resultCount":1,"results":[{"version":"1.3.0","trackViewUrl":"https://apps.apple.com/de/app/id1"}]}"#
        XCTAssertEqual(ITunesLookup.parse(Data(good.utf8))?.version, "1.3.0")
        for bad in ["", "{}", #"{"results":[]}"#, #"{"results":[{"version":"1.3"}]}"#,
                    #"{"results":[{"version":"new","trackViewUrl":"https://apps.apple.com"}]}"#,
                    #"{"results":[{"version":"1.3","trackViewUrl":"http://example.com"}]}"#, "<html>"] {
            XCTAssertNil(ITunesLookup.parse(Data(bad.utf8)), bad)
        }
    }

    func testTheNoteComesOncePerStoreVersion() async {
        let lookup = FakeLookup("1.3.0")
        let hint = UpdateHint(lookup: lookup, defaults: defaults, current: "1.2.7")
        let start = Date(timeIntervalSince1970: 1_000_000)
        await hint.check(now: start)
        XCTAssertEqual(hint.offer?.version, "1.3.0")
        hint.dismiss()
        XCTAssertNil(hint.offer)
        await hint.check(now: start + UpdateHint.checkInterval + 1)
        XCTAssertNil(hint.offer, "not again for 1.3.0")
        lookup.release = StoreRelease(version: "1.4", url: URL(string: "https://apps.apple.com/app/id1")!)
        await hint.check(now: start + 2 * UpdateHint.checkInterval + 2)
        XCTAssertEqual(hint.offer?.version, "1.4", "a newer one again")
    }

    func testAtMostOneLookupPerDay() async {
        let lookup = FakeLookup("1.2.9")
        let hint = UpdateHint(lookup: lookup, defaults: defaults, current: "1.2.7")
        let start = Date(timeIntervalSince1970: 1_000_000)
        await hint.check(now: start)
        await hint.check(now: start + 3600)
        XCTAssertEqual(lookup.calls, 1)
        XCTAssertNil(hint.offer, "a patch is no reason for a note")
        await hint.check(now: start + UpdateHint.checkInterval + 1)
        XCTAssertEqual(lookup.calls, 2)
    }

    func testNoAnswerNoNote() async {
        let hint = UpdateHint(lookup: FakeLookup(nil), defaults: defaults, current: "1.2.7")
        await hint.check()
        XCTAssertNil(hint.offer)
    }
}
