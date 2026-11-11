import XCTest

/// Intent (issue #124's goal, PLS-125 item 13): the nightly run measures launch time, memory and stage opening and fails when one gets
/// slower than its saved baseline. These three tests only take the measurements, with XCTest's own metrics, five runs each; they fail
/// only when the screen they drive is missing. `ios/Tools/speed_baseline.py` reads the numbers from the result bundle and compares them
/// with `ios/Tools/speed_baseline.json`, which the nightly run (`nightly_ui_tests.sh`, stage "Speed") calls. They run in that stage, not
/// in the UI suites' stage, so a busy first run of the night never counts as a baseline.
final class PerformanceUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func app(route: String, state: String = "") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        return app
    }

    private var options: XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        return options
    }

    /// The same, for a block that says itself when the measuring starts and stops.
    private var manualOptions: XCTMeasureOptions {
        let options = self.options
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        return options
    }

    /// From the start of the app until it can take a tap, on the sample lineup.
    func testLaunchTime() {
        let app = app(route: "sunday", state: "offline=1")
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) { app.launch() }
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10), "This Sunday did not show")
    }

    /// Peak memory of the app while stage mode pages through the five sample songs.
    func testStageModeMemory() {
        let app = app(route: "stage")
        app.launch()
        XCTAssertTrue(app.buttons["Hold to exit"].waitForExistence(timeout: 10), "stage mode did not open")
        measure(metrics: [XCTMemoryMetric(application: app)], options: options) {
            for _ in 0..<5 { app.buttons["stage-next"].tap() }
            for _ in 0..<5 { app.buttons["stage-previous"].tap() }
        }
        app.terminate()
    }

    /// From the tap on Start stage mode until the first song shows.
    func testStageOpening() {
        let app = app(route: "sunday", state: "offline=1")
        app.launch()
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "This Sunday did not show")
        let hold = app.buttons["Hold to exit"]
        measure(metrics: [XCTClockMetric()], options: manualOptions) {
            startMeasuring()
            start.tap()
            XCTAssertTrue(app.staticTexts["SONG 1 OF 5"].waitForExistence(timeout: 5), "stage mode did not open")
            stopMeasuring()
            hold.press(forDuration: 1.3)
            XCTAssertTrue(start.waitForExistence(timeout: 5), "This Sunday did not come back")
        }
        app.terminate()
    }
}
