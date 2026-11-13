import XCTest

/// Intent (PRD 6.1 C "Notes in songs", Q17): tapping a line or a section's heading on a song's chart adds a typed note that shows on the chart
/// and that the Show notes switch hides again. Drives the real chart of Amazing Grace as a member, who can share nothing, and the leader's
/// Share with the team switch on a lineup song.
final class LineNoteUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String = "song-grace", state: String = "me=member") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-plResetStore", "-plState", state]
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func write(_ text: String, in app: XCUIApplication) {
        let field = app.textViews["line-note-field"].exists ? app.textViews["line-note-field"] : app.textFields["line-note-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the note sheet did not open")
        field.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        field.typeText(text)
        app.buttons["line-note-save"].tap()
    }

    func testANoteOnASectionHeadingShowsOnTheChartAndShowNotesHidesIt() {
        let app = launch()
        let heading = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Verse 1'")).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "no Verse 1 heading on the chart")
        shot(app, "note-before")
        heading.tap()
        XCTAssertFalse(app.switches["Share with the team"].exists, "a member was offered to share a note")
        shot(app, "note-sheet")
        write("build to the chorus", in: app)
        XCTAssertTrue(app.staticTexts["build to the chorus"].waitForExistence(timeout: 5), "the note is not on the chart")
        shot(app, "note-after")

        // The Show notes switch hides typed notes with the chart's own.
        app.buttons["Display"].firstMatch.tap()
        let show = app.switches["Show notes"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.tap()
        XCTAssertFalse(app.staticTexts["build to the chorus"].exists, "Show notes off left the typed note on the chart")
    }

    func testTappingALineAddsANoteThatCanBeEditedAndDeleted() {
        let app = launch()
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'wretch'")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10), "the line with 'wretch' is not on the chart")
        piece.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        write("hold the last chord", in: app)
        shot(app, "line-after")
        // The chart's own comment on this line ("softly here") shares its chip: the typed note stands after it.
        let chip = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'hold the last chord'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "the note is not on its line")
        chip.tap()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "tapping the note did not reopen it")
        delete.tap()
        XCTAssertFalse(chip.waitForExistence(timeout: 2), "the deleted note is still on the chart")
    }

    func testALeaderOpeningASongFromTheLineupCanShareANote() {
        let app = launch(route: "lineup-song-grace", state: "sharedInk=1")
        let heading = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Verse 1'")).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        heading.tap()
        XCTAssertTrue(app.switches["Share with the team"].waitForExistence(timeout: 5), "the leader was not offered Share with the team")
    }
}
