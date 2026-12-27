import XCTest

/// Intent (issue #124's goal, PLS-125 item 13): the nightly run measures launch time, memory and stage opening and fails when one gets
/// slower than its saved baseline. These three tests only take the measurements, with XCTest's own metrics, five runs each; they fail
/// only when the screen they drive is missing. `ios/Tools/speed_baseline.py` reads the numbers from the result bundle and compares them
/// with `ios/Tools/speed_baseline.json`, which the nightly run (`nightly_ui_tests.sh`, stage "Speed") calls. They run in that stage, not
/// in the UI suites' stage, so a busy first run of the night never counts as a baseline.
final class PerformanceUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func app(route: String, state: String = "", songbook: Bool = false) -> XCUIApplication {
        var arguments = ["-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
        if songbook { arguments += ["-showStarterSongs", "1"] }
        return prepared(LaunchScenario(route: route, state: state, arguments: arguments, freshRoot: true))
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
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) { launchOnFreshDataRoot(app) }
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 10), "This Sunday did not show")
    }

    /// Peak memory of the app while stage mode pages through the five sample songs, in a newly launched app for each run, from the moment
    /// stage mode shows until the last page turn. A peak counts everything the app holds, so in one launch a block of memory kept from one
    /// run on would raise every later run's peak and with it the median: on 20 November 2026 one run kept 10 MB from the first measured run
    /// on and failed the nightly speed stage at +17%, with no change to the app. Launched afresh, each run stands on its own and the median
    /// of five ignores one such run.
    func testStageModeMemory() {
        let app = app(route: "stage")
        measure(metrics: [XCTMemoryMetric(application: app)], options: manualOptions) {
            launchOnFreshDataRoot(app)
            XCTAssertTrue(app.buttons["Hold to exit"].appears(within: 30), "stage mode did not open")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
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
        start(app)
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.appears(within: 10), "This Sunday did not show")
        let hold = app.buttons["Hold to exit"]
        measure(metrics: [XCTClockMetric()], options: manualOptions) {
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            startMeasuring()
            start.tap()
            XCTAssertTrue(app.staticTexts["SONG 1 OF 5"].appears(within: 5), "stage mode did not open")
            stopMeasuring()
            hold.press(forDuration: 1.3)
            XCTAssertTrue(start.appears(within: 5), "This Sunday did not come back")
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
        start(app)
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.appears(within: 30), "the tab bar did not show")
        let metrics = ["ToLibrary", "ToTools", "ToLineup"].map {
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "TabSwitch", name: $0)
        }
        func visit(_ tab: String) {
            bar.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].appears(within: 10), "\(tab) did not show")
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
    /// rounds, so every open is a first one, the way a person opens Library after starting the app. Speed build, with the tab switches.
    private func libraryJourney(songs: Int) {
        let app = app(route: "sunday", state: "groups=2,large=\(songs)")
        let metrics = [
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "TabSwitch", name: "ToLibrary"),
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Library", name: "Search"),
        ]
        measure(metrics: metrics, options: options) {
            launchOnFreshDataRoot(app)
            let bar = app.tabBars.firstMatch
            XCTAssertTrue(bar.appears(within: 60), "the tab bar did not show")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            bar.buttons["Library"].tap()
            let search = app.textFields["Search all libraries"]
            XCTAssertTrue(search.appears(within: 30), "Library did not show")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            search.tap()
            search.typeText("g")
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
            XCTAssertTrue(row.appears(within: 30), "the search did not answer")
            // Leaves the letter's own work time to finish before the app goes.
            Thread.sleep(forTimeInterval: 1.5)
            app.terminate()
        }
    }

    func testLibraryAt2000Songs() { libraryJourney(songs: 2000) }
    func testLibraryAt5000Songs() { libraryJourney(songs: 5000) }

    /// Intent (PLS-1116): with the Songbook on (1,182 songs) Add from library opens within half a second and draws each typed letter within
    /// 0.15 s. It took 4.9 s to open and 3.7 s for "h" while the sheet built a row for every song. The app marks the opening (`SheetTiming`,
    /// to the sheet's drawn list) and each letter (`timedSearch("AddSearch")`); a new launch for each of five rounds, Speed build.
    func testAddFromLibrary() {
        let app = app(route: "lineup-editor", songbook: true)
        let metrics = [
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Sheet", name: "AddFromLibraryOpen"),
            XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Library", name: "AddSearch"),
        ]
        measure(metrics: metrics, options: options) {
            launchOnFreshDataRoot(app)
            let add = app.buttons["Add from library"]
            XCTAssertTrue(add.appears(within: 60), "the lineup editor did not open")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            for _ in 0..<6 where !add.isHittable { app.swipeDown() }
            add.tap()
            let search = app.textFields["Title, artist or key"]
            XCTAssertTrue(search.appears(within: 30), "Add from library did not open")
            // Leaves the opening's own work time to finish before the first letter.
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            search.tap()
            search.typeText("h")
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-'")).firstMatch
            XCTAssertTrue(row.appears(within: 30), "the search did not answer")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            app.terminate()
        }
    }

    /// Intent (issue #1209): each key typed into the song editor on a long song, in its chart and in its title or credits, is taken well under
    /// the time between keys (about 100 ms when typing fast or holding delete), so typing and a held delete keep up. The app marks each key
    /// (`EditorTiming`, from the text being set to the second frame after it) on Soldiers of Christ, Arise (175 lines, among the Songbook's
    /// longest charts), which the large church holds as a song it can edit: one launch for the chart and one for the title, as the title is
    /// far below the chart, and a letter in each of five rounds. Speed build, with the other journeys.
    private func openLongSongInEditor() -> XCUIApplication {
        let app = app(route: "song-editor-C0C0C0C0-0000-4000-8000-000000000198", state: "groups=2,large=200")
        start(app)
        let chart = app.textViews["chart-editor"]
        XCTAssertTrue(chart.appears(within: 60), "the song editor did not open")
        // The seed picks its charts by position among the starter songs, so a starter song added, removed or moved would open another
        // chart here and the journeys would time a short one without failing.
        let eyebrow = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Editing · Soldiers of Christ, Arise")).firstMatch
        XCTAssertTrue(eyebrow.exists, "the editor opened another song than Soldiers of Christ, Arise")
        let lines = ((chart.value as? String) ?? "").split(separator: "\n", omittingEmptySubsequences: false).count
        XCTAssertGreaterThanOrEqual(lines, 150, "the chart is not the long one the journeys time")
        return app
    }

    /// Taps until the field holds the keyboard, as `searchLibrary` does: keys typed after a tap the field has not taken yet are dropped.
    private func takesKeys(_ field: XCUIElement, tapping point: XCUICoordinate, in app: XCUIApplication) -> Bool {
        for _ in 0..<4 {
            point.tap()
            if app.givesKeys(to: field, within: 5) { return true }
        }
        return false
    }

    private func measureKeys(into field: XCUIElement, as signpost: String, in app: XCUIApplication) {
        // A sitting's first change also turns on Save, which later keys do not: it goes before the measuring.
        field.typeText("s")
        Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
        let metric = XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Editor", name: signpost)
        measure(metrics: [metric], options: options) {
            field.typeText("s")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
        }
        app.terminate()
    }

    /// Drags from low on the screen, below the chart's box, which takes a drag that starts on it: fast down the page, then slowly back to
    /// the title if it went past.
    private func reachTitle(_ title: XCUIElement, in app: XCUIApplication) {
        func drag(_ from: CGFloat, _ to: CGFloat, _ speed: XCUIGestureVelocity) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from)).press(
                forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)), withVelocity: speed,
                thenHoldForDuration: 0)
        }
        for _ in 0..<40 where !(title.exists && title.isHittable) { drag(0.86, 0.3, .fast) }
        for _ in 0..<20 where !(title.exists && title.isHittable) { drag(0.35, 0.6, .slow) }
    }

    func testSongEditorChartTyping() {
        let app = openLongSongInEditor()
        let chart = app.textViews["chart-editor"]
        // The chart is the editor's first card: this puts the cursor in the words of its third line.
        let words = chart.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0)).withOffset(CGVector(dx: 200, dy: 60))
        XCTAssertTrue(takesKeys(chart, tapping: words, in: app), "the chart did not take the keyboard")
        measureKeys(into: chart, as: "EditorChartKey", in: app)
    }

    func testSongEditorTitleTyping() {
        let app = openLongSongInEditor()
        // Below the chart, its beats and its preview.
        let title = app.textFields["Amazing Grace"]
        reachTitle(title, in: app)
        let end = title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5))
        XCTAssertTrue(takesKeys(title, tapping: end, in: app), "the title did not take the keyboard")
        measureKeys(into: title, as: "EditorFieldKey", in: app)
    }

    /// Intent (PLS-1116): the same for Just me's Build a setlist, which lists every song to pick from: with the Songbook on it opens within
    /// half a second. Speed build, five launches.
    func testBuildASetlist() {
        let app = app(route: "sunday", state: "justMe=1", songbook: true)
        let metrics = [XCTOSSignpostMetric(subsystem: "com.rojcarranza.praiselineup.speed", category: "Sheet", name: "SetlistOpen")]
        measure(metrics: metrics, options: options) {
            launchOnFreshDataRoot(app)
            let build = app.buttons["build-setlist"]
            XCTAssertTrue(build.appears(within: 60), "Practice did not show")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            for _ in 0..<6 where !build.isHittable { app.swipeUp() }
            build.tap()
            XCTAssertTrue(app.buttons["save-setlist"].appears(within: 30), "Build a setlist did not open")
            Thread.sleep(forTimeInterval: 1.5)  // a measurement must not overlap the previous step's own work
            app.terminate()
        }
    }
}
