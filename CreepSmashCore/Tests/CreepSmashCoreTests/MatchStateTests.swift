import XCTest
@testable import CreepSmashCore

/// The transitions of the pause and of the handover roles, without devices or connections.
final class MatchStateTests: XCTestCase {
    typealias Pause = NetworkMatch.Pause
    let start = Date(timeIntervalSinceReferenceDate: 1000)

    // MARK: Pause

    func testPausingWhileRunningStartsAPause() {
        let pause = Pause.paused(nil, by: 2, at: start)
        XCTAssertEqual(pause, Pause(player: 2, since: start))
        XCTAssertEqual(pause.phase, .paused)
    }

    func testResumingStartsTheCountdownShortAfterAShortPause() {
        let pause = Pause.paused(nil, by: 1, at: start)
        let short = pause.resumed(by: 1, at: start + 2)
        XCTAssertEqual(short?.phase, .countdown(until: start + 2 + NetworkMatch.shortCountdown))
        let long = pause.resumed(by: 1, at: start + 30)
        XCTAssertEqual(long?.phase, .countdown(until: start + 30 + NetworkMatch.resumeCountdown))
    }

    func testOnlyThePlayerWhoPausedCanResumeAndOnlyOnce() {
        let pause = Pause.paused(nil, by: 1, at: start)
        XCTAssertNil(pause.resumed(by: 0, at: start + 10))
        let counting = pause.resumed(by: 1, at: start + 10)!
        XCTAssertNil(counting.resumed(by: 1, at: start + 11))
    }

    func testPausingAgainDuringTheOwnCountdownKeepsTheTimeAlreadyPaused() {
        let counting = Pause.paused(nil, by: 1, at: start).resumed(by: 1, at: start + 60)!
        let again = Pause.paused(counting, by: 1, at: start + 61)
        XCTAssertEqual(again, Pause(player: 1, since: start))
        XCTAssertTrue(again.isOverLimit(at: start + NetworkMatch.pauseLimit))
    }

    func testAnotherPlayersPauseReplacesTheCountdown() {
        let counting = Pause.paused(nil, by: 1, at: start).resumed(by: 1, at: start + 60)!
        XCTAssertEqual(Pause.paused(counting, by: 2, at: start + 61), Pause(player: 2, since: start + 61))
    }

    func testTheCountdownEndsThePause() {
        let counting = Pause.paused(nil, by: 0, at: start).resumed(by: 0, at: start + 10)!
        XCTAssertEqual(counting.ticking(at: start + 12), counting)
        XCTAssertNil(counting.ticking(at: start + 10 + NetworkMatch.resumeCountdown))
        let paused = Pause.paused(nil, by: 0, at: start)
        XCTAssertEqual(paused.ticking(at: start + 1000), paused, "a pause without countdown does not end by itself")
    }

    func testTheLimitCountsOnlyWhilePaused() {
        let paused = Pause.paused(nil, by: 3, at: start)
        XCTAssertFalse(paused.isOverLimit(at: start + NetworkMatch.pauseLimit - 1))
        XCTAssertTrue(paused.isOverLimit(at: start + NetworkMatch.pauseLimit))
        XCTAssertFalse(paused.isOverLimit(at: start + NetworkMatch.pauseLimit + 5, grace: 10))
        XCTAssertTrue(paused.isOverLimit(at: start + NetworkMatch.pauseLimit - 5, grace: -5))
        let counting = paused.resumed(by: 3, at: start + 50)!
        XCTAssertFalse(counting.isOverLimit(at: start + 500))
    }

    func testAnExpiredPauseCountsDownForTheOthers() {
        let paused = Pause.paused(nil, by: 2, at: start)
        let now = start + NetworkMatch.pauseLimit
        let expired = Pause.expired(paused, of: 2, at: now)
        XCTAssertEqual(expired, Pause(player: 2, since: start, resumesAt: now + NetworkMatch.resumeCountdown))
        XCTAssertEqual(Pause.expired(nil, of: 2, at: now).since, now, "a guest that missed the pause")
    }

    func testAHandoverEndsWithTheNewHostsCountdown() {
        XCTAssertEqual(Pause.handedOver(to: 1, at: start).phase, .countdown(until: start + NetworkMatch.resumeCountdown))
    }

    // MARK: Handover

    func testTheFirstCandidateBecomesTheHostTheOthersItsGuests() {
        let m = NetworkMatch.Migration(oldHost: 0, candidates: [1, 2, 3], since: start)
        XCTAssertEqual(m.role(of: 1), .host)
        XCTAssertEqual(m.role(of: 2), .guest(of: 1))
        XCTAssertEqual(m.role(of: 3), .guest(of: 1))
    }

    func testAnUnreachableCandidateIsDroppedUntilNoneIsLeft() {
        var m = NetworkMatch.Migration(oldHost: 0, candidates: [1, 2], since: start)
        m.drop(1)
        XCTAssertEqual(m.role(of: 2), .host)
        m.drop(2)
        XCTAssertNil(m.role(of: 2), "no candidate left: the handover failed")
    }

    func testEachRoleHasItsTimeLimit() {
        let m = NetworkMatch.Migration(oldHost: 0, candidates: [1, 2], since: start)
        XCTAssertFalse(m.isOverTime(as: .host, at: start + NetworkMatch.handoverWaitTimeout - 1))
        XCTAssertTrue(m.isOverTime(as: .host, at: start + NetworkMatch.handoverWaitTimeout))
        XCTAssertTrue(m.isOverTime(as: .guest(of: 1), at: start + NetworkMatch.handoverConnectTimeout))
        XCTAssertEqual(NetworkMatch.Migration.timeLimit(of: .guest(of: 1), connected: true), NetworkMatch.handoverResumeTimeout)
    }

    func testTheNewHostFinishesWhenEveryOtherCandidateHasReported() {
        let m = NetworkMatch.Migration(oldHost: 0, candidates: [1, 2, 3], since: start)
        XCTAssertFalse(m.everyoneReported(besides: 1))
        XCTAssertTrue(NetworkMatch.Migration(oldHost: 0, candidates: [1], since: start).everyoneReported(besides: 1),
                      "alone: nobody to wait for")
    }
}
