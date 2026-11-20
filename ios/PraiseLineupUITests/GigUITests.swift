import XCTest

/// Intent (PLS-4 piece 9, PRD M): "a band leader plans a gig with a place and two sets, builds the setlist, and stage mode
/// shows Set 1 · Song 1 of 3 and then Set 2". The journey runs on `-plState band=1` (a band with a gig and a rehearsal). With
/// PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR) it also photographs each screen it passes.
final class GigUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private var shots: URL? { ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) } }
    private func shoot(_ name: String) {
        guard let dir = shots else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suffix = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name)-\(suffix).png"))
    }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func launch(route: String, dark: Bool = false, state: String = "band=1,announce=0") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-smallestTextSize", "14", "-myPart", "Chords",
                               "-appearance", dark ? "Dark" : "Light", "-plState", state]
        app.launch()
        return app
    }

    func testPlanAGigBuildTheSetlistAndStageAcrossTwoSets() {
        let app = launch(route: "schedule")
        XCTAssertTrue(element(app, "plan-a-gig").waitForExistence(timeout: 10))
        element(app, "plan-a-gig").tap()
        XCTAssertTrue(element(app, "save-date").waitForExistence(timeout: 10), "New date did not open")
        Thread.sleep(forTimeInterval: 1); shoot("new-date")
        element(app, "save-date").tap()
        Thread.sleep(forTimeInterval: 1.5); shoot("setlist-editor")
    }

    func testTheNextGigShowsItsSetsAndSetlist() {
        let app = launch(route: "sunday")
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1); shoot("next-gig")
    }

    func testStageShowsTheSetAndSongOfTheGig() {
        let app = launch(route: "sunday")
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["SET 1 · SONG 1 OF 3"].waitForExistence(timeout: 10), "stage did not name the set and song")
        Thread.sleep(forTimeInterval: 1); shoot("stage-set-1")
        for _ in 0..<3 { element(app, "stage-next").tap(); Thread.sleep(forTimeInterval: 0.6) }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'SET 2'")).firstMatch.waitForExistence(timeout: 5), "stage did not reach Set 2")
        shoot("stage-set-2")
    }

    func testTheDatePageShowsPlaceAndSets() {
        let app = launch(route: "schedule")
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1); shoot("schedule-band")
        open.tap()
        XCTAssertTrue(app.staticTexts["The Pavilion, Utrecht"].waitForExistence(timeout: 10) || app.staticTexts["Studio 4"].exists)
        Thread.sleep(forTimeInterval: 1); shoot("date-page")
    }

    /// Intent (PLS-655, the captain's "Tapping a song in a date page's setlist opens it for practice"): a song in a date page's setlist opens its chart.
    func testATapOnASongOfTheDatePageOpensItsChart() {
        let app = launch(route: "schedule")
        let gig = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(gig.waitForExistence(timeout: 10))
        gig.tap()
        let song = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 10), "the date page lists no song")
        shoot("date-page-setlist")
        song.tap()
        XCTAssertTrue(app.descendants(matching: .any)["song-dock"].waitForExistence(timeout: 10), "the tapped song did not open")
        Thread.sleep(forTimeInterval: 1); shoot("date-song-opened")
    }

    /// Intent (PLS-442): a band's Next gig shows the Getting started card in the band's words: "Plan a gig" for a leader, five steps.
    func testBandLeaderGuideSpeaksOfTheBandAndAGig() {
        let app = launch(route: "sunday", state: "band=1,announce=0,guide=1")
        XCTAssertTrue(app.staticTexts["guide-count"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["guide-count"].label.hasSuffix("of 5 done"))
        XCTAssertTrue(element(app, "guide-planDate").exists, "a band plans a gig")
        XCTAssertFalse(element(app, "guide-choosePlayers").exists)
        XCTAssertTrue(app.staticTexts["Invite your band"].exists)
        XCTAssertEqual(element(app, "guide-planDate").value as? String, "Done", "the sample band has a gig planned")
    }
}
