// Captures the App Store screenshots in English and Norwegian (#13).
// Skipped unless TEST_RUNNER_STORE_SCREENSHOT_DIR is set, so CI never runs it.
// Use scripts/app-store-screenshots.sh, which also cleans up the status bar.
// It loads live OpenTopoMap tiles, so it needs the internet.
import XCTest

final class AppStoreScreenshots: XCTestCase {
    private var root: URL!

    /// Texts the test waits for or taps, per language.
    private struct Words {
        let done: String, settings: String, turnLeft: String
    }
    private let words: [String: Words] = [
        "en": Words(done: "Done", settings: "Settings", turnLeft: "Turn left"),
        "nb": Words(done: "Ferdig", settings: "Innstillinger", turnLeft: "Drei til venstre"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["STORE_SCREENSHOT_DIR"], !path.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_STORE_SCREENSHOT_DIR to capture App Store screenshots")
        }
        root = URL(fileURLWithPath: path, isDirectory: true)
    }

    func testEnglish() throws { try capture(language: "en") }
    func testNorwegian() throws { try capture(language: "nb") }

    private func capture(language: String) throws {
        let w = try XCTUnwrap(words[language])
        let dir = root.appendingPathComponent(language, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func save(_ name: String) throws {
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        }

        let app = XCUIApplication()
        app.launchArguments = ["-screenshots", "-storeScreenshots", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "en" ? "en_GB" : "nb_NO",
                               "-AppleMetricUnits", "YES", "-AppleMeasurementUnits", "Centimeters"]
        app.launch()

        // The script moves the simulator's position slowly, so the app has a heading and
        // draws the arrow and the heading line.

        // 1. Map with a target, the line to it and the heading line, once the tiles have loaded.
        XCTAssertTrue(app.buttons["startNavigation"].waitForExistence(timeout: 10))
        sleep(8)
        try save("1-map")

        // 2. No target yet: aim with the heading line, with "Set target" at its end.
        app.buttons["clearTarget"].tap()
        let setTarget = app.buttons["targetAtLineEnd"]
        XCTAssertTrue(setTarget.waitForExistence(timeout: 10), "needs a heading: is the position moving?")
        sleep(2)
        try save("2-aim")
        setTarget.tap()                       // navigation below needs a target
        XCTAssertTrue(app.buttons["startNavigation"].waitForExistence(timeout: 5))

        // 3. Offline maps.
        app.buttons["offlineMapsButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Complete area"].waitForExistence(timeout: 5))
        try save("4-offline-maps")
        app.buttons[w.done].firstMatch.tap()

        // 4. Settings.
        app.buttons["settingsButton"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[w.settings].waitForExistence(timeout: 5))
        try save("5-settings")

        // 5. Navigation during a simulated trip, while the skier is told to turn back left.
        let simulate = app.buttons["simulateButton"]
        for _ in 0..<4 where !simulate.exists { app.swipeUp() }
        simulate.tap()
        let status = app.staticTexts["guidanceStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "label BEGINSWITH %@", w.turnLeft), evaluatedWith: status)
        waitForExpectations(timeout: 60)
        sleep(2)
        try save("3-navigation")
        app.buttons["stopButton"].tap()
    }
}
