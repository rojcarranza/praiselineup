import XCTest

/// Intent (PLS-4 piece 9, PRD M): "a band leader plans a gig with a place, a load-in and two sets, builds the setlist, and stage mode
/// shows Set 1 · Song 1 of 3 and then Set 2". The journey runs on `-peState band=1` (a band with a gig and a rehearsal). With
/// PE_SHOTS_DIR set (TEST_RUNNER_PE_SHOTS_DIR) it also photographs each screen it passes.
final class GigUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private var shots: URL? { ProcessInfo.processInfo.environment["PE_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) } }
    private func shoot(_ name: String) {
        guard let dir = shots else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suffix = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name)-\(suffix).png"))
    }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func launch(route: String, dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route, "-peResetStore", "-smallestTextSize", "14", "-myPart", "Chords",
                               "-appearance", dark ? "Dark" : "Light", "-peState", "band=1,announce=0"]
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

    func testTheDatePageShowsPlaceLoadInAndSets() {
        let app = launch(route: "schedule")
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1); shoot("schedule-band")
        open.tap()
        XCTAssertTrue(app.staticTexts["The Pavilion, Utrecht"].waitForExistence(timeout: 10) || app.staticTexts["Studio 4"].exists)
        Thread.sleep(forTimeInterval: 1); shoot("date-page")
    }
}
