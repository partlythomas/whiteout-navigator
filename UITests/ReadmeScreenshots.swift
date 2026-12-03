// Captures the README screenshots. Skipped unless TEST_RUNNER_SCREENSHOT_DIR is set, so CI never runs it:
//
//   TEST_RUNNER_SCREENSHOT_DIR=$PWD/docs/screenshots xcodebuild test -project WhiteoutNavigator.xcodeproj \
//     -scheme WhiteoutNavigator -destination 'platform=iOS Simulator,name=iPhone 17' \
//     -only-testing:WhiteoutNavigatorUITests/ReadmeScreenshots
//
// It loads live OpenTopoMap tiles, so it needs the internet.
import XCTest

final class ReadmeScreenshots: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to capture README screenshots")
        }
        dir = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func launch(language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshots", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "en" ? "en_GB" : "nb_NO",
                               "-AppleMetricUnits", "YES", "-AppleMeasurementUnits", "Centimeters"]
        app.launch()
        return app
    }

    private func save(_ name: String) throws {
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    func testCaptureScreens() throws {
        let app = launch()

        // 1. Map with a target, once the topo tiles have loaded. With a moving position
        //    (see the README) it also shows the arrow and the heading line.
        XCTAssertTrue(app.buttons["startNavigation"].waitForExistence(timeout: 10))
        sleep(6)
        try save("map")

        // 1b. No target yet: aim with the heading line, "Set target" at its end. Needs a heading.
        app.buttons["clearTarget"].tap()
        let setTarget = app.buttons["targetAtLineEnd"]
        if setTarget.waitForExistence(timeout: 10) {
            sleep(2)
            try save("aim")
            setTarget.tap()
        }

        // 2. Offline maps.
        app.buttons["offlineMapsButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Complete area"].waitForExistence(timeout: 5))
        try save("offline-maps")
        app.buttons["Done"].firstMatch.tap()

        // 3. Settings.
        app.buttons["settingsButton"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        try save("settings")

        // 4. Navigation screen during a simulated trip, while the skier drifts off course.
        let simulate = app.buttons["simulateButton"]
        for _ in 0..<4 where !simulate.exists { app.swipeUp() }
        simulate.tap()
        let phase = app.staticTexts["simulationPhase"]
        XCTAssertTrue(phase.waitForExistence(timeout: 10))
        let drifting = NSPredicate(format: "label CONTAINS 'Drifting right'")
        expectation(for: drifting, evaluatedWith: phase)
        waitForExpectations(timeout: 30)
        sleep(4)
        try save("navigation")
        app.buttons["stopButton"].tap()
    }

    func testCaptureNorwegianNavigation() throws {
        let app = launch(language: "nb")
        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 10))
        app.buttons["settingsButton"].firstMatch.tap()
        let simulate = app.buttons["simulateButton"]
        for _ in 0..<4 where !simulate.exists { app.swipeUp() }
        simulate.tap()
        let phase = app.staticTexts["simulationPhase"]
        XCTAssertTrue(phase.waitForExistence(timeout: 10))
        let overshoot = NSPredicate(format: "label CONTAINS 'For langt mot venstre'")
        expectation(for: overshoot, evaluatedWith: phase)
        waitForExpectations(timeout: 60)
        sleep(4)
        try save("navigation-nb")
        app.buttons["stopButton"].tap()
    }
}
