import XCTest

/// Intent (docs/PRD.md, Setlist editor states): "After a leader takes every song out of a setlist the team has seen, the leader's phone says
/// what the team still sees and offers a way to bring the team up to date." A real leader against the real server, as the rest of
/// LineupServerGroupUITests, on each page that shows the setlist: the editor, This Sunday, the date's page and the Schedule.
extension LineupServerGroupUITests {
    func testAnEmptiedSetlistSaysWhatTheTeamStillSeesUntilItIsPublished() throws {
        let id = "lineup-emptied-\(UUID().uuidString.prefix(8))"
        let (editor, session) = try leaderAfterTheFirstPublish(id)

        // On the editor of the published setlist, the leader takes out both songs.
        for title in ["All Hail the Power of Jesus' Name", "A Mighty Fortress Is Our God"] {
            let remove = editor.buttons["Remove \(title)"]
            wait(remove, 15, "the published setlist has no row for \(title)")
            if !remove.isHittable { editor.swipeDown() }
            remove.tap()
        }
        let offered = publishChanges(editor).appears(within: 10)
        try waitForServer(session, "the emptied setlist waiting") { !$0.published && $0.lineup.isEmpty }
        shoot("emptied-1-editor")
        XCTAssertTrue(offered && publishChanges(editor).isEnabled, "the emptied setlist offers no way to bring the team up to date")
        XCTAssertTrue(teamStillSees(editor).exists, "the editor does not say what the team still sees")

        // This Sunday says the same, and leads back to the editor.
        editor.buttons["BackButton"].tap()
        let editSetlist = editor.buttons["Edit setlist"]
        let leadsBack = editSetlist.appears(within: 15)
        shoot("emptied-2-this-sunday")
        XCTAssertTrue(leadsBack && teamStillSees(editor).exists, "This Sunday reads as if the team had no setlist")
        XCTAssertFalse(editor.staticTexts["No setlist yet"].exists, "This Sunday reads as if the team had no setlist")
        editSetlist.tap()
        wait(publishChanges(editor), 15, "the reopened editor offers no Publish changes")
        let sunday = try remote(session).sundayID
        editor.terminate()

        // So does the date's page, which a tapped push opens in the app started again. Publish changes there brings the team up to date.
        let app = launch(id, reset: false, push: #"{"aps":{"alert":{"body":"Rota changed for New Life Church"}},"kind":"rota","sundayID":"\#(sunday)"}"#)
        let opensEditor = app.buttons["edit-setlist"]
        wait(opensEditor, 30, "the tapped push did not open the date's page")
        shoot("emptied-3-date")
        XCTAssertTrue(teamStillSees(app).exists && opensEditor.label == "Edit setlist", "the date's page reads as if the team had no setlist")
        opensEditor.tap()
        wait(publishChanges(app), 15, "the editor opened from the date's page offers no Publish changes")
        if !publishChanges(app).isHittable { app.swipeUp() }
        publishChanges(app).tap()
        XCTAssertTrue(app.buttons["Add from library"].waitForNonExistence(timeout: 10), "Publish changes left the leader on the setlist editor")
        try waitForServer(session, "the empty setlist published") { $0.published && $0.lineup.isEmpty }

        // Once the team has it, the editor says they see no songs, and the other pages that there is no setlist yet.
        wait(app.staticTexts["No setlist yet."], 15, "the date's page still speaks of an earlier setlist")
        opensEditor.tap()
        wait(publishedNote(app), 15, "the reopened editor does not show the setlist published")
        XCTAssertTrue(publishedNote(app).label.contains("sees no songs"), "the published empty setlist reads: \(publishedNote(app).label)")
        shoot("emptied-4-editor-published")
        app.buttons["BackButton"].firstMatch.tap()
        wait(app.staticTexts["No setlist yet."], 15, "the editor did not go back to the date's page")
        app.buttons["BackButton"].firstMatch.tap()
        if !app.navigationBars["Schedule"].appears(within: 3) { openSchedule(app) }
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).firstMatch
        wait(card.staticTexts["No setlist yet"], 15, "the Schedule says the date has a setlist")
        shoot("emptied-5-schedule")
    }

    private func publishChanges(_ app: XCUIApplication) -> XCUIElement { app.buttons["Publish changes"] }

    private func teamStillSees(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Edited. Your team still sees the earlier setlist'")).firstMatch
    }
}
