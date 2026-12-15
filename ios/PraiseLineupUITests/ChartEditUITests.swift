// Moved from ios/README.md, where this suite was described (README line 99):
//
// editing the chart by tapping (`ChartEditUITests`: a member's Edit chart with the chord menu's Hide for me, Strike
// through for me, Play another chord and Back to the team's chord, Undo, Redo and Revert, Done asking about unsaved
// changes, and the marks on the song page and in stage mode across a relaunch; a leader's For everyone removing,
// adding and changing the team's chords on an imported hymn, Save as a version listed under Versions, Discard
// changes, and Edit as text opening the song editor)

import XCTest

/// Intent (PLS-112, the captain's ask): "easily modify the song and chords ... remove the chords, strike through it, change the chords instead of
/// editing the text ... like a word document ... save it or revert it". Done when: the pencil opens Edit chart for a member, whose chord menu
/// hides, strikes or swaps a chord on their own chart; Undo, Redo and Revert step through the changes; Done with unsaved changes asks; after Save
/// the song page and stage mode show the marks and a relaunch keeps them; a leader's For everyone menus remove, add and change the team's chords,
/// Save keeps a version listed under Versions, and Edit as text opens today's editor. Drives the real chart of Amazing Grace and an imported hymn.
final class ChartEditUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", reset: Bool, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + (reset ? ["-plResetStore"] : []) + extra
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The chart as read: each piece reads "chord <name> <words>", a marked chord with its mark after the name.
    private func piece(_ app: XCUIApplication, startingWith text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// A menu row whose label goes on with its detail, such as "Back to the team's chord, G7".
    private func row(_ app: XCUIApplication, startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// Types into a sheet's field once the keyboard is up.
    private func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        field.tap()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        app.type(text, into: field)
    }

    func testAMemberMarksChordsOnTheirOwnChartAndTheMarksStay() {
        var app = launch(route: "song-grace", state: "me=member", reset: true)
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "the song page has no Edit chart button")
        XCTAssertEqual(edit.label, "Edit chart")
        edit.tap()
        let done = app.buttons["edit-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Edit chart did not open")
        XCTAssertFalse(app.buttons["For everyone"].exists, "a member was offered the team's chart")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        shot(app, "edit-member")

        // Strike through for me: the first D is over "me!" in verse 1.
        let d = app.staticTexts["chord D"].firstMatch
        XCTAssertTrue(d.waitForExistence(timeout: 5), "no chord D on the chart")
        d.tap()
        let strike = app.buttons["Strike through for me"]
        XCTAssertTrue(strike.waitForExistence(timeout: 5), "the chord's menu did not open")
        XCTAssertTrue(app.buttons["Hide for me"].exists && app.buttons["Play another chord"].exists, "the menu is missing an action")
        XCTAssertFalse(row(app, startingWith: "Back to the team's chord").exists, "an unmarked chord offered the way back")
        shot(app, "edit-menu")
        strike.tap()
        let struck = app.staticTexts["chord D, struck through for you"].firstMatch
        XCTAssertTrue(struck.waitForExistence(timeout: 5), "the chord was not struck through")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change")

        // Hide for me, Undo, Redo, and Back to the team's chord.
        app.staticTexts["chord G7"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Hide for me"].waitForExistence(timeout: 5))
        app.buttons["Hide for me"].tap()
        let hidden = app.staticTexts["chord G7, hidden for you"].firstMatch
        XCTAssertTrue(hidden.waitForExistence(timeout: 5), "the chord was not hidden")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "2 changes")
        app.buttons["Undo"].tap()
        XCTAssertTrue(hidden.waitForNonExistence(timeout: 5), "Undo did not bring the chord back")
        app.buttons["Redo"].tap()
        XCTAssertTrue(hidden.waitForExistence(timeout: 5), "Redo did not hide it again")
        hidden.tap()
        let back = row(app, startingWith: "Back to the team's chord")
        XCTAssertTrue(back.waitForExistence(timeout: 5), "a hidden chord has no way back")
        XCTAssertEqual(back.label, "Back to the team's chord, G7")
        shot(app, "edit-menu-hidden")
        back.tap()
        XCTAssertTrue(hidden.waitForNonExistence(timeout: 5), "the mark did not go")

        // Play another chord: Cadd9 typed, in the team's C.
        app.staticTexts["chord C"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Play another chord"].waitForExistence(timeout: 5))
        app.buttons["Play another chord"].tap()
        let field = app.textFields["Any chord, like Dsus4"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the chord picker did not open")
        XCTAssertTrue(app.buttons["Chord G"].exists && app.buttons["Chord Em"].exists, "the picker offers the song's chords")
        shot(app, "edit-picker")
        type("cadd9", into: field, in: app)
        app.buttons["Use"].tap()
        let swapped = app.staticTexts["chord Cadd9 for you, the team plays C"].firstMatch
        XCTAssertTrue(swapped.waitForExistence(timeout: 5), "the chord was not swapped")
        shot(app, "edit-marked")

        // Revert throws away everything since the last save, in one step Undo takes back.
        app.buttons["Revert"].tap()
        XCTAssertTrue(struck.waitForNonExistence(timeout: 5), "Revert left a mark")
        XCTAssertFalse(swapped.exists)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        app.buttons["Undo"].tap()
        XCTAssertTrue(struck.waitForExistence(timeout: 5) && swapped.exists, "Undo did not take Revert back")

        // Done with unsaved changes asks; Keep editing stays; Save keeps the marks and closes the editor.
        done.tap()
        XCTAssertTrue(app.buttons["Keep editing"].waitForExistence(timeout: 5), "Done did not ask about the unsaved changes")
        shot(app, "edit-done-asks")
        XCTAssertTrue(app.buttons["Discard changes"].exists)
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(struck.waitForExistence(timeout: 5))
        done.tap()
        let saveAndLeave = app.alerts.buttons["Save"]
        XCTAssertTrue(saveAndLeave.waitForExistence(timeout: 5), "Done did not offer Save")
        saveAndLeave.tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").waitForExistence(timeout: 5), "the song page does not show the struck chord")
        XCTAssertTrue(piece(app, startingWith: "chord Cadd9 for you, the team plays C").exists, "the song page does not show the swapped chord")
        shot(app, "song-marked")
        app.terminate()

        // Kept: a new launch of the same store still shows the marks, and stage mode does too.
        app = launch(route: "song-grace", state: "me=member", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").waitForExistence(timeout: 10), "the marks were not kept")
        app.terminate()
        app = launch(route: "stage", state: "me=member,stageSong=5", reset: false)
        XCTAssertTrue(app.staticTexts["SONG 5 OF 5"].waitForExistence(timeout: 10), "stage mode did not open on Amazing Grace")
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").waitForExistence(timeout: 10), "stage mode does not show the struck chord")
        shot(app, "stage-marked")
        app.terminate()
    }

    /// Intent (PLS-171, the captain's ask): "i want to add chords but i cant" - tap a word in Edit chart, pick a chord, and it stands over the
    /// word on their own chart, which stays after Save, a relaunch and in stage mode, while the team's chart is untouched.
    func testAMemberAddsAChordOverAWordOnTheirOwnChart() {
        var app = launch(route: "song-grace", state: "me=member", reset: true)
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "the song page has no Edit chart button")
        edit.tap()
        XCTAssertTrue(app.buttons["edit-done"].waitForExistence(timeout: 5), "Edit chart did not open")
        // "how" has no chord over it in Amazing Grace: one tap on the word opens the picker. A member cannot save a change to the word (PLS-374),
        // so the picker does not offer Edit the word.
        let word = app.staticTexts["how"].firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 5), "no word without a chord on the chart")
        word.tap()
        XCTAssertTrue(app.textFields["Any chord, like Dsus4"].waitForExistence(timeout: 5), "tapping the word did not open the chord picker")
        XCTAssertFalse(app.buttons["Edit the word"].exists, "the picker offers Edit the word to someone who cannot save it")
        shot(app, "add-picker")
        app.buttons["Chord Em"].tap()
        let added = piece(app, startingWith: "chord Em, added by you")
        XCTAssertTrue(added.waitForExistence(timeout: 5), "the chord was not added over the word")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change")
        shot(app, "add-added")

        // Tapping the added chord offers Change and Remove; Remove takes it away, Undo brings it back.
        added.tap()
        XCTAssertTrue(app.buttons["Remove chord"].waitForExistence(timeout: 5), "the added chord has no menu")
        XCTAssertFalse(app.buttons["Hide for me"].exists, "an added chord was offered Hide")
        app.buttons["Remove chord"].tap()
        XCTAssertTrue(added.waitForNonExistence(timeout: 5), "Remove chord left the chord")
        app.buttons["Undo"].tap()
        XCTAssertTrue(added.waitForExistence(timeout: 5), "Undo did not bring the chord back")

        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.alerts.buttons["Save"].waitForExistence(timeout: 5))
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").waitForExistence(timeout: 5), "the song page does not show the added chord")
        shot(app, "add-song")
        app.terminate()

        app = launch(route: "song-grace", state: "me=member", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").waitForExistence(timeout: 10), "the added chord was not kept")
        app.terminate()
        app = launch(route: "stage", state: "me=member,stageSong=5", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").waitForExistence(timeout: 10), "stage mode does not show the added chord")
        app.terminate()
    }

    /// A hymn in D with the slash chord of the captain's picture.
    private static let hymn = """
    {title: Evening Hymn}
    {key: D}
    {tempo: 72}
    {time: 3/4}
    {start_of_verse: Verse 1}
    [D]Abide with [D/F#]me, fast [G]falls the even[A]tide
    [D]The darkness [Bm]deepens, [A]Lord with me a[D]bide
    {end_of_verse}
    """

    func testALeaderChangesTheTeamsChartByTappingAndSavesAVersion() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.hymn.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let app = launch(route: "song-cho-eveninghymn", reset: true, extra: ["-plImport", file.path, "-plImportSave"])
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 15), "the imported hymn's chart did not open")
        edit.tap()
        let everyone = app.buttons["For everyone"]
        XCTAssertTrue(everyone.waitForExistence(timeout: 5), "the leader was not offered the team's chart")
        everyone.tap()
        XCTAssertTrue(app.buttons["Versions"].waitForExistence(timeout: 5), "For everyone did not show Versions")

        // Remove chord: the D/F# goes for everyone.
        let slash = app.staticTexts["chord D/F♯"].firstMatch
        XCTAssertTrue(slash.waitForExistence(timeout: 5), "no D/F# on the chart")
        slash.tap()
        XCTAssertTrue(app.buttons["Remove chord"].waitForExistence(timeout: 5), "the team's chord menu did not open")
        XCTAssertTrue(app.buttons["Change chord"].exists && app.buttons["Move to another word"].exists)
        shot(app, "edit-team-menu")
        app.buttons["Remove chord"].tap()
        XCTAssertTrue(slash.waitForNonExistence(timeout: 5), "the chord was not removed")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change for everyone")

        // Add a chord here: Dsus4 typed over "falls", which VoiceOver reads with the chord it is under.
        app.staticTexts["falls, under G"].firstMatch.tap()
        // A word tap opens the chord picker at once (PLS-171), with Edit the word inside it.
        let field = app.textFields["Any chord, like Dsus4"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the chord picker did not open")
        XCTAssertTrue(app.buttons["Edit the word"].exists, "the picker did not offer Edit the word")
        type("Dsus4", into: field, in: app)
        app.buttons["Use"].tap()
        XCTAssertTrue(app.staticTexts["chord Dsus4"].firstMatch.waitForExistence(timeout: 5), "the chord was not added")
        shot(app, "edit-team")

        // Save writes a version; Versions lists it with Restore.
        app.buttons["Save"].firstMatch.tap()
        XCTAssertEqual(app.staticTexts["edit-status"].label, "Saved as version 1")
        app.buttons["Versions"].tap()
        XCTAssertTrue(app.buttons["Restore version 1"].waitForExistence(timeout: 5), "Versions does not list the save")
        shot(app, "edit-versions")
        app.buttons["Close"].tap()

        // Change chord, then Done and Discard changes: the saved chart stands.
        app.staticTexts["chord Dsus4"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Change chord"].waitForExistence(timeout: 5))
        app.buttons["Change chord"].tap()
        XCTAssertTrue(app.buttons["Chord D"].waitForExistence(timeout: 5), "the picker does not offer the plain chord")
        app.buttons["Chord D"].tap()
        XCTAssertTrue(app.staticTexts["chord Dsus4"].firstMatch.waitForNonExistence(timeout: 5), "the chord did not change")
        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5), "Done did not ask about the unsaved change")
        app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.buttons["Key, D"].waitForExistence(timeout: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord Dsus4 ").waitForExistence(timeout: 5), "the saved chart lost its Dsus4")
        XCTAssertFalse(piece(app, startingWith: "chord D/F♯ ").exists, "the removed chord is back")

        // Edit as text opens today's editor on the same ChordPro.
        app.openTextEditor()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Edit as text did not open the song editor")
        XCTAssertTrue((editor.value as? String)?.contains("[D]Abide with me, fast [Dsus4]falls the even[A]tide") == true, "the editor shows other text: \(editor.value ?? "")")
    }
}

extension XCUIApplication {
    /// The song editor from a song's chart (PLS-112): the pencil opens Edit chart, and the editor is one tap further, under For everyone.
    func openTextEditor() {
        buttons["Edit chart"].tap()
        let everyone = buttons["For everyone"]
        if everyone.waitForExistence(timeout: 5) { everyone.tap() }
        let text = buttons["Edit as text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5), "Edit chart did not offer Edit as text")
        text.tap()
    }
}
