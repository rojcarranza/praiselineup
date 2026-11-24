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

    /// Peak memory of the app while stage mode pages through the five sample songs, in a newly launched app for each run, from the moment
    /// stage mode shows until the last page turn. A peak counts everything the app holds, so in one launch a block of memory kept from one
    /// run on would raise every later run's peak and with it the median: on 20 November 2026 one run kept 10 MB from the first measured run
    /// on and failed the nightly speed stage at +17%, with no change to the app. Launched afresh, each run stands on its own and the median
    /// of five ignores one such run.
    func testStageModeMemory() {
        let app = app(route: "stage")
        measure(metrics: [XCTMemoryMetric(application: app)], options: manualOptions) {
            app.launch()
            XCTAssertTrue(app.buttons["Hold to exit"].waitForExistence(timeout: 30), "stage mode did not open")
            startMeasuring()
            for _ in 0..<5 { app.buttons["stage-next"].tap() }
            for _ in 0..<5 { app.buttons["stage-previous"].tap() }
            stopMeasuring()
            app.terminate()
        }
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

    /// Intent (PLS-567): a tap on Lineup, Library or Tools shows the tab within a quarter of a second in a church of real size. At 400 church
    /// songs, 133 band songs and 25 of one's own (559 Library rows) each switch took 0.6 to 1.1 s. The app marks each switch with a signpost
    /// from the change of tab to the next frame (`TabSwitchTiming`), and this reads those intervals with `XCTOSSignpostMetric`, five rounds, one
    /// measurement per destination. The nightly run builds the app as Release for this test alone (`nightly_ui_tests.sh`, stage "Speed"), as a
    /// debug build is several times slower than what a person holds; `speed_baseline.py` holds each switch to a ceiling of 0.25 s.
    func testTabSwitches() {
        let app = app(route: "sunday", state: "groups=2,large=400")
        app.launch()
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 30), "the tab bar did not show")
        let metrics = ["ToLibrary", "ToTools", "ToLineup"].map {
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "TabSwitch", name: $0)
        }
        func visit(_ tab: String) {
            bar.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 10), "\(tab) did not show")
            // Leaves the switch's own work, and what it set going after the frame, time to finish before the next tap.
            Thread.sleep(forTimeInterval: 1.5)
        }
        // A first visit builds screens once, which is not what a switch costs the next time; one tour of the tabs goes first.
        for tab in ["Library", "Tools", "Lineup"] { visit(tab) }
        measure(metrics: metrics, options: options) {
            for tab in ["Library", "Tools", "Lineup"] { visit(tab) }
        }
        app.terminate()
    }

    /// Intent (PLS-743): at 5,000 songs the first Library open and each letter typed into its search are as quick as at 400. The app marks
    /// the first open (`TabSwitchTiming`, to when the tab's content is drawn) and each search (`LibraryTiming`); a new launch for each of five
    /// rounds, so every open is a first one, the way a person opens Library after starting the app. Release build, with the tab switches.
    private func libraryJourney(songs: Int) {
        let app = app(route: "sunday", state: "groups=2,large=\(songs)")
        let metrics = [XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "TabSwitch", name: "ToLibrary"),
                       XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Library", name: "Search")]
        measure(metrics: metrics, options: options) {
            app.launch()
            let bar = app.tabBars.firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 60), "the tab bar did not show")
            bar.buttons["Library"].tap()
            let search = app.textFields["Title, artist or key"]
            XCTAssertTrue(search.waitForExistence(timeout: 30), "Library did not show")
            search.tap()
            search.typeText("g")
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 30), "the search did not answer")
            // Leaves the letter's own work time to finish before the app goes.
            Thread.sleep(forTimeInterval: 1.5)
            app.terminate()
        }
    }

    func testLibraryAt2000Songs() { libraryJourney(songs: 2000) }
    func testLibraryAt5000Songs() { libraryJourney(songs: 5000) }
}
