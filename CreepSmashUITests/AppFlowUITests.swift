import XCTest

/// Flows through the real app: start, menu, a game against the computer, pause, back to the menu, and a
/// demo game with autopilot that has to make progress.
final class AppFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // English, no introduction, no sound; a fresh language choice for every run.
        app.launchArguments = ["-noTour", "-language", "en", "-soundEnabled", "NO", "-musicEnabled", "NO"] + arguments
        app.launch()
        return app
    }

    func testMenuShows() {
        let app = launch()
        XCTAssertTrue(app.buttons["Vs computer"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Multiplayer"].exists)
    }

    func testPlayPauseAndLeave() {
        let app = launch()
        app.buttons["Vs computer"].tapWhenReady()
        // Setup page: start the game.
        app.buttons["Start game"].tapWhenReady()
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 20), "the game screen did not appear")
        pause.tap()
        XCTAssertTrue(app.staticTexts["Pause"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Resume"].exists)
        app.buttons["Give up"].tapWhenReady()
        XCTAssertTrue(app.buttons["Vs computer"].waitForExistence(timeout: 10), "not back in the menu")
    }

    func testDemoGameMakesProgress() {
        // From the start (no fast-forward), so the game time can be watched as it goes on.
        let app = launch(["-demo", "-demoFromStart"])
        // The income timer counts the seconds down to the next payment (its label: "Income in N seconds").
        let timer = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Income in'")).firstMatch
        XCTAssertTrue(timer.waitForExistence(timeout: 20), "the game screen did not appear")
        var seen: Set<String> = []
        for _ in 0..<12 {
            seen.insert(timer.label)
            Thread.sleep(forTimeInterval: 0.5)
        }
        // About 6 s of play: the countdown shows several different seconds, unless the game hangs.
        XCTAssertGreaterThanOrEqual(seen.count, 4, "the game did not make progress: \(seen.sorted())")
    }
}

private extension XCUIElement {
    func tapWhenReady(timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: timeout), "\(self) not found", file: file, line: line)
        tap()
    }
}
