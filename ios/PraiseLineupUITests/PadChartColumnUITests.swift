import XCTest

/// Intent (follow-up to PLS-1124, filed as PLS-1135): on an iPad, when a leader takes the song whose chart is open beside a page out of the
/// setlist, the chart column stops showing that song. Unsaved Edit chart work is kept until it is saved or discarded (LeaveGate's contract).
/// The empty column's hint reads with enough contrast.
final class PadChartColumnUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "the chart column beside the page is the iPad's")
    }

    private func launch(route: String, state: String) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-plState", state,
                    "-lastEditScope", "Just for me",
                ], freshRoot: true))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func remove(_ title: String, in app: XCUIApplication) {
        let remove = app.buttons["Remove \(title)"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10), "the editor did not offer to remove \(title)")
        remove.tap()
    }

    func testTheChartColumnStopsShowingASongTakenOutOfThisSundaysSetlist() {
        let app = launch(route: "sunday", state: "announce=0")
        let holy = element(app, "song-holy")
        XCTAssertTrue(holy.waitForExistence(timeout: 15), "This Sunday did not open")
        holy.tap()
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForNonExistence(timeout: 10), "the chart did not open beside This Sunday")
        shoot("this-sunday-before-removal")
        app.buttons["Edit setlist"].tap()
        remove("Holy, Holy, Holy", in: app)
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForExistence(timeout: 5), "the chart column kept showing a song taken out of the setlist")
        shoot("this-sunday-after-removal")
    }

    /// Intent: the empty column beside This Sunday shows its hint at 4.5:1 or more, as the Library's empty pane does. The page audit
    /// (`AccessibilityAuditTests`) opens This Sunday with a chart in the column, and skips contrast there on the iPad, so it never reads it.
    func testTheEmptyColumnsHintHasEnoughContrast() throws {
        let app = launch(route: "sunday", state: "announce=0")
        let editSetlist = app.buttons["Edit setlist"]
        XCTAssertTrue(editSetlist.waitForExistence(timeout: 15), "This Sunday did not open")
        editSetlist.tap()
        remove("Holy, Holy, Holy", in: app)
        let hint = "Pick a song from the setlist to see its chart."
        XCTAssertTrue(app.staticTexts[hint].waitForExistence(timeout: 5), "the chart column is not empty")
        shoot("empty-setlist-column")
        var findings: [String] = []
        try app.performAccessibilityAudit(for: .contrast) { issue in
            if issue.element?.label == hint { findings.append(issue.detailedDescription) }
            return true
        }
        XCTAssertTrue(findings.isEmpty, "\(hint) \(findings.joined(separator: "; "))")
    }

    func testTheChartColumnStopsShowingASongTakenOutOfADatesSetlist() {
        let app = launch(route: "schedule", state: "band=1,announce=0,rehearsalSetlist=1")
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(dates.waitForExistence(timeout: 10), "the Schedule shows no date")
        let open = app.buttons["Open rehearsal"].firstMatch
        let folded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).firstMatch
        if !open.exists, folded.exists { folded.tap() }
        XCTAssertTrue(open.waitForExistence(timeout: 5), "the Schedule has no Open rehearsal button")
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        open.tap()
        let vision = element(app, "song-vision")
        XCTAssertTrue(vision.waitForExistence(timeout: 10), "the rehearsal's setlist does not list Be Thou My Vision")
        vision.tap()
        XCTAssertTrue(app.buttons["Key, E"].waitForExistence(timeout: 10), "the rehearsal's chart did not open beside its page")
        shoot("date-before-removal")
        element(app, "edit-setlist").tap()
        remove("Be Thou My Vision", in: app)
        XCTAssertTrue(
            app.staticTexts["Choose a song"].waitForExistence(timeout: 5),
            "the chart column kept showing a song taken out of the date's setlist")
        shoot("date-after-removal")
    }

    func testAnEditChartSessionSurvivesItsSongLeavingTheSetlistUntilItEnds() {
        let app = launch(route: "sunday", state: "announce=0")
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 15), "no chart is open beside This Sunday")
        edit.tap()
        let chord = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'chord D'")).firstMatch
        XCTAssertTrue(chord.waitForExistence(timeout: 5), "Edit chart did not open")
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].waitForExistence(timeout: 5), "the chord's menu did not open")
        app.buttons["Hide for me"].tap()
        app.buttons["Edit setlist"].tap()
        remove("Holy, Holy, Holy", in: app)
        XCTAssertFalse(app.staticTexts["Choose a song"].waitForExistence(timeout: 3), "the unsaved Edit chart work was dropped when its song left the setlist")
        XCTAssertTrue(app.buttons["edit-done"].exists, "Edit chart closed under the leader")
        app.buttons["edit-done"].tap()
        let asks = app.alerts["Save your changes?"]
        XCTAssertTrue(asks.waitForExistence(timeout: 5), "Done did not ask about the unsaved chart change")
        asks.buttons["Discard changes"].tap()
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForExistence(timeout: 10), "the column kept a song taken out of the setlist after the edit ended")
    }

    /// Intent (the captain's choice on the review of PLS-1135): the column follows the song the chart shows, so a drummer's Next moves
    /// what counts as the open song.
    func testTheChartColumnFollowsADrummersNext() {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "sunday", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "announce=0"], freshRoot: true))
        let holy = element(app, "song-holy")
        XCTAssertTrue(holy.waitForExistence(timeout: 15), "This Sunday did not open")
        holy.tap()
        let next = app.buttons["Next song"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "the drummer's chart has no Next song")
        next.tap()
        XCTAssertTrue(app.staticTexts["Come Thou Fount"].waitForExistence(timeout: 5), "Next did not move the chart to Come Thou Fount")
        // The row of the song the chart opened as is no longer the open one: a tap on it opens Holy, the first song, again.
        holy.tap()
        XCTAssertTrue(app.buttons["Previous song"].isEnabled == false, "a tap on Holy did not bring its chart back")
        next.tap()
        XCTAssertTrue(app.staticTexts["Come Thou Fount"].waitForExistence(timeout: 5), "Next did not move the chart on again")
        app.buttons["Edit setlist"].tap()
        remove("Holy, Holy, Holy", in: app)
        XCTAssertFalse(app.staticTexts["Choose a song"].waitForExistence(timeout: 3), "taking out the first song cleared a chart that shows another")
        remove("Come Thou Fount", in: app)
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForExistence(timeout: 5), "the chart stayed after the song it shows left the setlist")
    }

    /// Intent (the review of this change): a tap on a song opens its chart even after the song the chart showed has left the setlist.
    func testATapOpensASongAfterTheSongTheChartShowedLeftTheSetlist() {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "sunday", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "announce=0"], freshRoot: true))
        let holy = element(app, "song-holy")
        XCTAssertTrue(holy.waitForExistence(timeout: 15), "This Sunday did not open")
        holy.tap()
        let next = app.buttons["Next song"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "the drummer's chart has no Next song")
        next.tap()
        XCTAssertTrue(app.staticTexts["Come Thou Fount"].waitForExistence(timeout: 5), "Next did not move the chart to Come Thou Fount")
        app.buttons["Edit setlist"].tap()
        remove("Come Thou Fount", in: app)
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForExistence(timeout: 5), "the chart stayed after its song left the setlist")
        app.buttons["BackButton"].tap()
        XCTAssertTrue(holy.waitForExistence(timeout: 10), "This Sunday did not come back")
        holy.tap()
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForNonExistence(timeout: 5), "a tap on Holy opened nothing")
    }
}
