// typed notes (`LineNoteUITests`: a note on a section's heading shows on the chart and Show notes hides it, a tap
// beside a section's heading or in the gap above it opens that heading's note, tapping a line adds a note that can be
// edited and deleted, a leader opening a song from the lineup can share a note, whose sheet says the team sees it also
// when the song is opened from Library, and a private note that moved to a shared note's heading is not shared by
// saving there)

import XCTest

/// Intent (PRD 6.1 C "Notes in songs", Q17): tapping a line or a section's heading on a song's chart adds a typed note that shows on the chart
/// and that the Show notes switch hides again. Drives the real chart of Amazing Grace as a member, who can share nothing, and the leader's
/// Share with the team switch on a lineup song.
final class LineNoteUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String = "song-grace", state: String = "me=member", freshRoot: Bool = true) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-plState", state], freshRoot: freshRoot)
        )
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func write(_ text: String, in app: XCUIApplication) {
        let field = app.textViews["line-note-field"].exists ? app.textViews["line-note-field"] : app.textFields["line-note-field"]
        XCTAssertTrue(app.standsAboveKeys(field, within: 5), "the note sheet did not open with the keyboard")
        field.tap()
        field.typeText(text)
        app.buttons["line-note-save"].tap()
    }

    func testANoteOnASectionHeadingShowsOnTheChartAndShowNotesHidesIt() {
        let app = launch()
        let heading = app.chartHeading("Verse 1")
        XCTAssertTrue(heading.appears(within: 10), "no Verse 1 heading on the chart")
        shot(app, "note-before")
        heading.tap()
        XCTAssertFalse(app.switches["Share with the team"].exists, "a member was offered to share a note")
        shot(app, "note-sheet")
        write("build to the chorus", in: app)
        XCTAssertTrue(app.staticTexts["build to the chorus"].appears(within: 5), "the note is not on the chart")
        shot(app, "note-after")

        // The Show notes switch hides typed notes with the chart's own.
        app.buttons["Display"].firstMatch.tap()
        let show = app.switches["Show notes"]
        XCTAssertTrue(show.appears(within: 5))
        show.tap()
        XCTAssertFalse(app.staticTexts["build to the chorus"].exists, "Show notes off left the typed note on the chart")
    }

    func testTappingALineAddsANoteThatCanBeEditedAndDeleted() {
        let app = launch()
        let piece = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'wretch'")).firstMatch
        XCTAssertTrue(piece.appears(within: 10), "the line with 'wretch' is not on the chart")
        piece.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        write("hold the last chord", in: app)
        shot(app, "line-after")
        // The chart's own comment on this line ("softly here") shares its chip: the typed note stands after it.
        let chip = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'hold the last chord'")).firstMatch
        XCTAssertTrue(chip.appears(within: 5), "the note is not on its line")
        chip.tap()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.appears(within: 5), "tapping the note did not reopen it")
        delete.tap()
        XCTAssertTrue(chip.waitForNonExistence(timeout: 2), "the deleted note is still on the chart")
    }

    /// Intent (PLS-372): a section's heading, whose words stand 13 to 18 points tall, takes the tap that adds its note across its column and
    /// in the space above it, not only on its words. Holy, Holy, Holy's Verse 2 heading reads "VERSE 2" with the chart's "full band" note
    /// beside it (the chart is pinned to one column: in two columns Verse 2 heads the right column, which gives no tap room above it); one tap lands right of that note and one between Verse 1's last line and the heading, and each opens Verse 2's note.
    func testASectionHeadingTakesATapAcrossItsColumnAndAboveItsWords() {
        let app = launch(route: "song-holy", state: "me=member,columns=1")
        let heading = app.chartHeading("Verse 2")
        XCTAssertTrue(heading.appears(within: 10), "no Verse 2 heading on the chart")
        let note = app.staticTexts["full band"]
        XCTAssertTrue(note.exists, "Verse 2's heading shows no full band note")
        let row = heading.frame.union(note.frame)
        let sheetTitle = app.staticTexts["Note on Verse 2"]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (place, point) in [
            ("right of its note", CGVector(dx: row.maxX + 40, dy: row.midY)), ("above its words", CGVector(dx: row.minX + 8, dy: row.minY - 5)),
        ] {
            XCTAssertLessThan(point.dx, app.frame.maxX - 30, "the tap \(place) would land off the chart")
            shot(app, "heading-tap-\(place.replacingOccurrences(of: " ", with: "-"))")
            origin.withOffset(point).tap()
            XCTAssertTrue(sheetTitle.appears(within: 5), "a tap \(place) did not open Verse 2's note")
            shot(app, "heading-tap-\(place.replacingOccurrences(of: " ", with: "-"))-opened")
            let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(app.standsAboveKeys(close, within: 5), "Verse 2's note did not come to rest above the keyboard")
            close.tap()
            XCTAssertTrue(sheetTitle.waitForNonExistence(timeout: 5), "Verse 2's note did not close")
        }
    }

    func testALeaderOpeningASongFromTheLineupCanShareANote() {
        let app = launch(route: "lineup-song-grace", state: "sharedInk=1")
        let heading = app.chartHeading("Verse 1")
        XCTAssertTrue(heading.appears(within: 10))
        heading.tap()
        XCTAssertTrue(app.switches["Share with the team"].appears(within: 5), "the leader was not offered Share with the team")
    }

    /// Intent (PRD 6.6 rule 3): words typed into a note the team sees go to the team, so the sheet says so, also when the song is opened from
    /// Library, where it offers no Share switch.
    func testASharedNoteOpenedFromLibrarySaysTheTeamSeesIt() {
        var app = launch(route: "lineup-song-grace", state: "sharedInk=1")
        var heading = app.chartHeading("Verse 1")
        XCTAssertTrue(heading.appears(within: 10))
        heading.tap()
        let onlyYou = app.staticTexts["Only you see it."]
        XCTAssertTrue(onlyYou.appears(within: 5), "a new note does not say that only its author sees it")
        let share = app.switches["Share with the team"]
        XCTAssertTrue(share.exists, "the leader was not offered Share with the team")
        share.tap()
        write("build here", in: app)

        app = launch(route: "song-grace", state: "me=leader", freshRoot: false)
        heading = app.chartHeading("Verse 1")
        XCTAssertTrue(heading.appears(within: 10))
        heading.tap()
        let save = app.buttons["line-note-save"]
        XCTAssertTrue(app.standsAboveKeys(save, within: 5), "the heading's note did not open")
        XCTAssertFalse(app.switches["Share with the team"].exists, "the song from Library offers the Share switch")
        shot(app, "shared-note-from-library")
        XCTAssertTrue(app.staticTexts["Your team sees it, with your name."].exists, "the sheet does not say that the team sees the note")
        XCTAssertFalse(app.staticTexts["Only you see it."].exists, "the sheet says that only the leader sees a note the team sees")
    }

    /// Intent (PRD 6.6 rule 3): a private note is shown to nobody else until its author shares it. Verse 1's heading shows a shared note and a
    /// private one whose line is gone, both in the one field, so Share with the team starts off and Save leaves it off. The team still sees the shared one, so Save works with nothing typed, to stop that.
    func testAPrivateNoteThatMovedToASharedNotesHeadingIsNotSharedBySavingThere() {
        let app = launch(route: "lineup-song-grace", state: "sharedInk=1,movedNote=1")
        let heading = app.chartHeading("Verse 1")
        XCTAssertTrue(heading.appears(within: 10))
        shot(app, "moved-note-chart")
        heading.tap()
        let share = app.switches["Share with the team"]
        XCTAssertTrue(share.appears(within: 5), "the leader was not offered Share with the team")
        let field = app.textViews["line-note-field"].exists ? app.textViews["line-note-field"] : app.textFields["line-note-field"]
        XCTAssertTrue(app.standsAboveKeys(field, within: 5), "the note sheet did not open with the keyboard")
        XCTAssertEqual(field.value as? String, "build here\nwatch my left hand", "the field does not hold both notes")
        shot(app, "moved-note-sheet")
        XCTAssertEqual(share.value as? String, "0", "the switch says the private note is shared")
        XCTAssertTrue(app.staticTexts["Once you save this, only you see it."].exists, "the sheet does not say that Save stops the sharing")
        let save = app.buttons["line-note-save"]
        XCTAssertTrue(save.isEnabled, "the leader cannot stop sharing the note the team sees")
        write(" softly", in: app)
        heading.tap()
        XCTAssertTrue(share.appears(within: 5), "the heading's note did not open again")
        shot(app, "moved-note-saved")
        XCTAssertEqual(share.value as? String, "0", "saving shared the private note")
        XCTAssertFalse(save.isEnabled, "the sheet still says the team sees a note here")
    }
}
