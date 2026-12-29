// UI tests for the screens (issue #5).
// Covers: R1.2, R1.3, R1.5, R1.7, R2.4, R2.7, R3.5, R3.6, R11.4.
// The app runs with -uiTesting: a fresh data folder, the safety notice already accepted and no
// tile network, so these tests need neither GPS nor the internet.
import XCTest

final class WhiteoutNavigatorUITests: XCTestCase {
    private var app: XCUIApplication?

    override func setUp() { continueAfterFailure = false }

    /// Close the app after each test, so the next launch never has to kill a busy instance
    /// (a slow CI runner then fails with "Failed to terminate").
    override func tearDown() {
        app?.terminate()
        app = nil
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(en)", "-AppleLocale", "en_GB"] + extra
        app.launch()
        self.app = app
        return app
    }

    private func longPress(_ app: XCUIApplication, x: CGFloat, y: CGFloat) {
        app.otherElements["map"].coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).press(forDuration: 1.0)
    }

    // R1.2, R1.3, R1.5
    func testLongPressSetsMovesAndClearsTheTarget() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["targetHint"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.otherElements["map"].exists)

        longPress(app, x: 0.4, y: 0.35)
        let summary = app.staticTexts["targetSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.hasPrefix("Target"), summary.label)
        XCTAssertTrue(app.buttons["startNavigation"].exists)
        let first = summary.label

        longPress(app, x: 0.65, y: 0.5)
        let moved = NSPredicate(format: "label != %@", first)
        expectation(for: moved, evaluatedWith: summary)
        waitForExpectations(timeout: 5)

        app.buttons["clearTarget"].tap()
        XCTAssertTrue(app.staticTexts["targetHint"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["startNavigation"].exists)
    }

    // R1.7: first tap asks for location (if needed), then follows the user's position.
    func testLocateButtonStartsFollowing() {
        let app = launch()
        let locate = app.buttons["locateButton"]
        XCTAssertTrue(locate.waitForExistence(timeout: 10))
        XCTAssertEqual(locate.label, "Go to my position")
        locate.tap()
        allowLocationIfAsked()
        if locate.label == "Go to my position" { locate.tap() }   // the first tap only asked for permission
        let following = NSPredicate(format: "label == %@", "Change follow mode")
        expectation(for: following, evaluatedWith: locate)
        waitForExpectations(timeout: 10)
    }

    // R2.4, R2.7
    func testAreaListShowsSizesRetryAndDelete() {
        let app = launch(["-seedAreas"])
        app.buttons["offlineMapsButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Complete area"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Unfinished area"].exists)
        XCTAssertTrue(app.staticTexts["1.2 MB · complete"].exists)
        XCTAssertTrue(app.staticTexts["0.3 MB · incomplete"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Retry").count, 1, "only the unfinished area offers Retry")

        app.staticTexts["Complete area"].swipeLeft()
        app.buttons["Delete"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Complete area"])
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.staticTexts["Unfinished area"].exists)
    }

    // R3.5, R3.6: the guidance screen during a simulated trip, then Stop.
    func testGuidanceScreenShowsAndStops() {
        let app = launch(["-seedTarget"])
        app.buttons["settingsButton"].firstMatch.tap()
        let simulate = app.buttons["simulateButton"]
        // The button is in the last section; list rows only exist once scrolled into view.
        for _ in 0..<4 where !simulate.exists { app.swipeUp() }
        XCTAssertTrue(simulate.waitForExistence(timeout: 5))
        simulate.tap()

        XCTAssertTrue(app.buttons["stopButton"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["sayDirectionButton"].exists)
        XCTAssertTrue(app.staticTexts["simulationPhase"].exists)
        XCTAssertTrue(app.staticTexts["guidanceStatus"].exists)
        let hasDistance = NSPredicate(format: "label CONTAINS ' m' OR label CONTAINS ' km'")
        XCTAssertTrue(app.staticTexts.containing(hasDistance).firstMatch.waitForExistence(timeout: 5))

        app.buttons["stopButton"].tap()
        XCTAssertTrue(app.buttons["startNavigation"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["stopButton"].exists)
    }

    // R11.4: switching language changes the text at once, without a restart.
    func testLanguageSwitchesAtOnce() {
        let app = launch()
        app.buttons["settingsButton"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.buttons["languagePicker"].firstMatch.tap()
        app.buttons["Norsk"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Innstillinger"].waitForExistence(timeout: 5))
        // The Sound section sits below the screen, and the list only builds rows it shows.
        let cueStyle = app.staticTexts["Signaltype"].firstMatch
        for _ in 0..<6 where !cueStyle.exists { app.swipeUp() }
        XCTAssertTrue(cueStyle.exists || app.buttons["Signaltype"].exists)
    }

    /// Taps "Allow While Using App" on the iOS location prompt, if it appears.
    private func allowLocationIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
    }
}
