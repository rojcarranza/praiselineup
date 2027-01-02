// editing the chart by tapping (`ChartEditUITests`: a member's Edit chart with the chord menu's Hide for me, Strike
// through for me, Play another chord and Back to the team's chord, Undo, Redo and Revert, Done asking about unsaved
// changes, and the marks on the song page and in stage mode across a relaunch; a leader's For everyone removing,
// adding and changing the team's chords on an imported hymn, Save as a version listed under Versions, Discard
// changes, and Edit as text opening the song editor; a band's Key sheet, Edit chart and tempo panel saying band)

import XCTest

/// Intent (PLS-112, the captain's ask): "easily modify the song and chords ... remove the chords, strike through it, change the chords instead of
/// editing the text ... like a word document ... save it or revert it". Done when: the pencil opens Edit chart for a member, whose chord menu
/// hides, strikes or swaps a chord on their own chart; Undo, Redo and Revert step through the changes; Done with unsaved changes asks; after Save
/// the song page and stage mode show the marks and a relaunch keeps them; a leader's For everyone menus remove, add and change the team's chords,
/// Save keeps a version listed under Versions, and Edit as text opens today's editor. Drives the real chart of Amazing Grace and an imported hymn.
final class ChartEditUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", part: String = "Chords", reset: Bool, extra: [String] = []) -> XCUIApplication {
        var arguments: [String] =
            ["-plRoute", route, "-myPart", part, "-smallestTextSize", "14", "-appearance", "Light"] + extra
        if !state.isEmpty { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: reset))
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

    /// Types into the field of a sheet that opens with the keyboard, once both are up.
    private func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(app.standsAboveKeys(field, within: 5), "the sheet did not come to rest above the keyboard")
        field.tap()
        app.type(text, into: field)
    }

    func testAMemberMarksChordsOnTheirOwnChartAndTheMarksStay() {
        var app = launch(route: "song-grace", state: "me=member", reset: true)
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.appears(within: 10), "the song page has no Edit chart button")
        XCTAssertEqual(edit.label, "Edit chart")
        edit.tap()
        let done = app.buttons["edit-done"]
        XCTAssertTrue(done.appears(within: 5), "Edit chart did not open")
        XCTAssertFalse(app.buttons["For everyone"].exists, "a member was offered the team's chart")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        shot(app, "edit-member")

        // Strike through for me: the first D is over "me!" in verse 1.
        let d = app.staticTexts["chord D"].firstMatch
        XCTAssertTrue(d.appears(within: 5), "no chord D on the chart")
        d.tap()
        let strike = app.buttons["Strike through for me"]
        XCTAssertTrue(strike.appears(within: 5), "the chord's menu did not open")
        XCTAssertTrue(app.buttons["Hide for me"].exists && app.buttons["Play another chord"].exists, "the menu is missing an action")
        XCTAssertFalse(row(app, startingWith: "Back to the team's chord").exists, "an unmarked chord offered the way back")
        shot(app, "edit-menu")
        strike.tap()
        let struck = app.staticTexts["chord D, struck through for you"].firstMatch
        XCTAssertTrue(struck.appears(within: 5), "the chord was not struck through")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change")

        // Hide for me, Undo, Redo, and Back to the team's chord.
        app.staticTexts["chord G7"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5))
        app.buttons["Hide for me"].tap()
        let hidden = app.staticTexts["chord G7, hidden for you"].firstMatch
        XCTAssertTrue(hidden.appears(within: 5), "the chord was not hidden")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "2 changes")
        app.buttons["Undo"].tap()
        XCTAssertTrue(hidden.waitForNonExistence(timeout: 5), "Undo did not bring the chord back")
        app.buttons["Redo"].tap()
        XCTAssertTrue(hidden.appears(within: 5), "Redo did not hide it again")
        hidden.tap()
        let back = row(app, startingWith: "Back to the team's chord")
        XCTAssertTrue(back.appears(within: 5), "a hidden chord has no way back")
        XCTAssertEqual(back.label, "Back to the team's chord, G7")
        shot(app, "edit-menu-hidden")
        back.tap()
        XCTAssertTrue(hidden.waitForNonExistence(timeout: 5), "the mark did not go")

        // Play another chord: Cadd9 typed, in the team's C.
        app.staticTexts["chord C"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Play another chord"].appears(within: 5))
        app.buttons["Play another chord"].tap()
        let field = app.textFields["Any chord, like Dsus4"]
        XCTAssertTrue(field.appears(within: 5), "the chord picker did not open")
        XCTAssertTrue(app.buttons["Chord G"].exists && app.buttons["Chord Em"].exists, "the picker offers the song's chords")
        shot(app, "edit-picker")
        type("cadd9", into: field, in: app)
        app.buttons["Use"].tap()
        let swapped = app.staticTexts["chord Cadd9 for you, the team plays C"].firstMatch
        XCTAssertTrue(swapped.appears(within: 5), "the chord was not swapped")
        shot(app, "edit-marked")

        // Revert throws away everything since the last save, in one step Undo takes back.
        app.buttons["Revert"].tap()
        XCTAssertTrue(struck.waitForNonExistence(timeout: 5), "Revert left a mark")
        XCTAssertFalse(swapped.exists)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        app.buttons["Undo"].tap()
        XCTAssertTrue(struck.appears(within: 5) && swapped.exists, "Undo did not take Revert back")

        // Done with unsaved changes asks; Keep editing stays; Save keeps the marks and closes the editor.
        done.tap()
        XCTAssertTrue(app.buttons["Keep editing"].appears(within: 5), "Done did not ask about the unsaved changes")
        shot(app, "edit-done-asks")
        XCTAssertTrue(app.buttons["Discard changes"].exists)
        app.buttons["Keep editing"].tap()
        XCTAssertTrue(struck.appears(within: 5))
        done.tap()
        let saveAndLeave = app.alerts.buttons["Save"]
        XCTAssertTrue(saveAndLeave.appears(within: 5), "Done did not offer Save")
        saveAndLeave.tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").appears(within: 5), "the song page does not show the struck chord")
        XCTAssertTrue(piece(app, startingWith: "chord Cadd9 for you, the team plays C").exists, "the song page does not show the swapped chord")
        shot(app, "song-marked")
        app.terminate()

        // Kept: a new launch of the same store still shows the marks, and stage mode does too.
        app = launch(route: "song-grace", state: "me=member", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").appears(within: 10), "the marks were not kept")
        app.terminate()
        app = launch(route: "stage", state: "me=member,stageSong=5", reset: false)
        XCTAssertTrue(app.staticTexts["SONG 5 OF 5"].appears(within: 10), "stage mode did not open on Amazing Grace")
        XCTAssertTrue(piece(app, startingWith: "chord D, struck through for you").appears(within: 10), "stage mode does not show the struck chord")
        shot(app, "stage-marked")
        app.terminate()
    }

    /// Intent (PLS-171, the captain's ask): "i want to add chords but i cant" - tap a word in Edit chart, pick a chord, and it stands over the
    /// word on their own chart, which stays after Save, a relaunch and in stage mode, while the team's chart is untouched.
    func testAMemberAddsAChordOverAWordOnTheirOwnChart() {
        var app = launch(route: "song-grace", state: "me=member", reset: true)
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.appears(within: 10), "the song page has no Edit chart button")
        edit.tap()
        XCTAssertTrue(app.buttons["edit-done"].appears(within: 5), "Edit chart did not open")
        // "how" has no chord over it in Amazing Grace: one tap on the word opens the picker. A member cannot save a change to the word (PLS-374),
        // so the picker does not offer Edit the word.
        let word = app.staticTexts["how"].firstMatch
        XCTAssertTrue(word.appears(within: 5), "no word without a chord on the chart")
        word.tap()
        XCTAssertTrue(app.textFields["Any chord, like Dsus4"].appears(within: 5), "tapping the word did not open the chord picker")
        XCTAssertFalse(app.buttons["Edit the word"].exists, "the picker offers Edit the word to someone who cannot save it")
        shot(app, "add-picker")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["Chord Em"], within: 5), "the picker did not come to rest above the keyboard")
        app.buttons["Chord Em"].tap()
        let added = piece(app, startingWith: "chord Em, added by you")
        XCTAssertTrue(added.appears(within: 5), "the chord was not added over the word")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change")
        shot(app, "add-added")

        // Tapping the added chord offers Change and Remove; Remove takes it away, Undo brings it back.
        added.tap()
        XCTAssertTrue(app.buttons["Remove chord"].appears(within: 5), "the added chord has no menu")
        XCTAssertFalse(app.buttons["Hide for me"].exists, "an added chord was offered Hide")
        app.buttons["Remove chord"].tap()
        XCTAssertTrue(added.waitForNonExistence(timeout: 5), "Remove chord left the chord")
        app.buttons["Undo"].tap()
        XCTAssertTrue(added.appears(within: 5), "Undo did not bring the chord back")

        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.alerts.buttons["Save"].appears(within: 5))
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").appears(within: 5), "the song page does not show the added chord")
        shot(app, "add-song")
        app.terminate()

        app = launch(route: "song-grace", state: "me=member", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").appears(within: 10), "the added chord was not kept")
        app.terminate()
        app = launch(route: "stage", state: "me=member,stageSong=5", reset: false)
        XCTAssertTrue(piece(app, startingWith: "chord Em, added by you").appears(within: 10), "stage mode does not show the added chord")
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

    /// Intent (PRD 7.7, a band reads band): what the Key sheet, Edit chart and the tempo say of the people who play the song names the group that
    /// holds it. A member reads a band's song while a church is open; the leader of a band changes a key, a tempo and everyone's chart.
    func testABandsKeyTempoAndEditChartSayBand() throws {
        // A band's song opened while a church is open: a member's marks.
        var app = launch(route: "song-BA0D0000-0000-4000-8000-000000000000", state: "groups=2,large=40", reset: true)
        let key = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Key, '")).firstMatch
        XCTAssertTrue(key.appears(within: 20), "the band's song did not open")
        let songKey = String(key.label.dropFirst("Key, ".count))
        key.tap()
        says("Just for you. The band still plays in \(songKey).", app, "key-sheet")
        app.buttons["Close"].tap()
        app.buttons["song-edit"].tap()
        XCTAssertTrue(app.buttons["edit-done"].appears(within: 5), "Edit chart did not open")
        let chord = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'chord '")).firstMatch
        XCTAssertTrue(chord.appears(within: 5), "the chart shows no chord")
        let name = String(chord.label.split(separator: " ")[1])
        chord.tap()
        XCTAssertTrue(app.buttons["Play another chord"].appears(within: 5), "the chord's menu did not open")
        says("Only your chart changes. The rest of the band still sees \(name).", app, "menu")
        app.buttons["Play another chord"].tap()
        let field = app.textFields["Any chord, like Dsus4"]
        XCTAssertTrue(field.appears(within: 5), "the chord picker did not open")
        says("On your chart, in the band's \(name). The rest of the band still sees \(name).", app, "picker")
        type("Bbdim", into: field, in: app)
        app.buttons["Use"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the chord picker did not close")
        let swapped = piece(app, startingWith: "chord B♭dim for you, ")
        XCTAssertTrue(swapped.appears(within: 5), "the chord was not swapped")
        XCTAssertTrue(swapped.label.contains("the band plays \(name)"), "VoiceOver reads \(swapped.label)")
        shot(app, "band-swapped")
        // The chord stands at the piece's top left; its middle is on the words.
        swapped.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        let back = row(app, startingWith: "Back to the ")
        XCTAssertTrue(back.appears(within: 5), "a swapped chord has no way back")
        XCTAssertEqual(back.label, "Back to the band's chord, \(name)")
        says("You play B♭dim here. The rest of the band still sees \(name).", app, "menu-swapped")
        app.terminate()

        // The band's leader, on a gig's song: the key for the date and the tempo.
        app = launch(route: "sunday", state: "band=1,announce=0", reset: true)
        let song = app.descendants(matching: .any).matching(identifier: "song-holy").firstMatch
        XCTAssertTrue(song.appears(within: 15), "the gig's setlist did not open")
        for _ in 0..<4 where !song.isHittable { app.swipeUp() }
        song.tap()
        XCTAssertTrue(key.appears(within: 10), "the gig's song did not open")
        key.tap()
        XCTAssertTrue(app.buttons["For the band"].appears(within: 5), "the leader is not offered the band's key")
        shot(app, "band-key-sheet-leader")
        app.buttons["Close"].tap()
        app.buttons["Click"].tap()
        XCTAssertTrue(app.buttons["Faster"].appears(within: 5), "Click did not show the tempo bar")
        app.buttons["Faster"].tap()
        XCTAssertTrue(app.buttons["Band tempo"].appears(within: 5), "no way back to the band's tempo")
        let practising = piece(app, startingWith: "Practising at ")
        XCTAssertTrue(practising.appears(within: 5) && practising.label.contains(", band tempo "), "the bar reads \(practising.label)")
        shot(app, "band-tempo-bar")
        app.terminate()

        // A drummer's tempo panel on the same song.
        app = launch(route: "lineup-song-holy", state: "band=1,announce=0", part: "Drums", reset: true)
        XCTAssertTrue(app.buttons["Faster"].appears(within: 15), "the drummer's tempo panel did not show")
        app.buttons["Faster"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to '")).firstMatch.appears(within: 5), "no way back")
        let chip = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "(Band|Team) tempo [0-9]+")).firstMatch
        let save = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "Save [0-9]+ for (band|team)")).firstMatch
        XCTAssertTrue(chip.appears(within: 5) && save.appears(within: 5), "the panel offers no tempo to go back to or save")
        shot(app, "band-tempo-panel")
        XCTAssertTrue(chip.label.hasPrefix("Band tempo "), "the chip reads \(chip.label)")
        XCTAssertTrue(save.label.hasSuffix(" for band"), "the button reads \(save.label)")
        app.terminate()

        // The same leader changes everyone's chart of the band's own hymn.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.hymn.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        app = launch(route: "song-cho-eveninghymn", state: "band=1,announce=0", reset: true, extra: ["-plImport", file.path, "-plImportSave"])
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 15), "the imported hymn's chart did not open")
        app.buttons["song-edit"].tap()
        XCTAssertTrue(app.buttons["For everyone"].appears(within: 5), "the leader was not offered the band's chart")
        app.buttons["For everyone"].tap()
        app.staticTexts["chord D/F♯"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Change chord"].appears(within: 5), "the chord's menu did not open")
        app.buttons["Change chord"].tap()
        says("In the band's chart, in place of D/F♯. Saves for everyone.", app, "change")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["Chord D"], within: 5), "the picker did not come to rest above the keyboard")
        app.buttons["Chord D"].tap()
        app.buttons["Save"].firstMatch.tap()
        app.buttons["Versions"].tap()
        XCTAssertTrue(app.buttons["Restore version 1"].appears(within: 5), "Versions does not list the save")
        says("Restore puts a version in the editor. Nothing changes for the band until you save.", app, "versions")
        app.terminate()
    }

    private func says(_ text: String, _ app: XCUIApplication, _ picture: String) {
        let found = app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch.appears(within: 5)
        shot(app, "band-\(picture)")
        XCTAssertTrue(found, "not on screen: \(text)")
    }

    func testALeaderChangesTheTeamsChartByTappingAndSavesAVersion() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.hymn.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let app = launch(route: "song-cho-eveninghymn", reset: true, extra: ["-plImport", file.path, "-plImportSave"])
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.appears(within: 15), "the imported hymn's chart did not open")
        edit.tap()
        let everyone = app.buttons["For everyone"]
        XCTAssertTrue(everyone.appears(within: 5), "the leader was not offered the team's chart")
        everyone.tap()
        XCTAssertTrue(app.buttons["Versions"].appears(within: 5), "For everyone did not show Versions")

        // Remove chord: the D/F# goes for everyone.
        let slash = app.staticTexts["chord D/F♯"].firstMatch
        XCTAssertTrue(slash.appears(within: 5), "no D/F# on the chart")
        slash.tap()
        XCTAssertTrue(app.buttons["Remove chord"].appears(within: 5), "the team's chord menu did not open")
        XCTAssertTrue(app.buttons["Change chord"].exists && app.buttons["Move to another word"].exists)
        shot(app, "edit-team-menu")
        app.buttons["Remove chord"].tap()
        XCTAssertTrue(slash.waitForNonExistence(timeout: 5), "the chord was not removed")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change for everyone")

        // Add a chord here: Dsus4 typed over "falls", which VoiceOver reads with the chord it is under.
        app.staticTexts["falls, under G"].firstMatch.tap()
        // A word tap opens the chord picker at once (PLS-171), with Edit the word inside it.
        let field = app.textFields["Any chord, like Dsus4"]
        XCTAssertTrue(field.appears(within: 5), "the chord picker did not open")
        XCTAssertTrue(app.buttons["Edit the word"].exists, "the picker did not offer Edit the word")
        type("Dsus4", into: field, in: app)
        app.buttons["Use"].tap()
        XCTAssertTrue(app.staticTexts["chord Dsus4"].firstMatch.appears(within: 5), "the chord was not added")
        shot(app, "edit-team")

        // Save writes a version; Versions lists it with Restore.
        app.buttons["Save"].firstMatch.tap()
        XCTAssertEqual(app.staticTexts["edit-status"].label, "Saved as version 1")
        app.buttons["Versions"].tap()
        XCTAssertTrue(app.buttons["Restore version 1"].appears(within: 5), "Versions does not list the save")
        shot(app, "edit-versions")
        app.buttons["Close"].tap()

        // Change chord, then Done and Discard changes: the saved chart stands.
        app.staticTexts["chord Dsus4"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Change chord"].appears(within: 5))
        app.buttons["Change chord"].tap()
        XCTAssertTrue(app.buttons["Chord D"].appears(within: 5), "the picker does not offer the plain chord")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["Chord D"], within: 5), "the picker did not come to rest above the keyboard")
        app.buttons["Chord D"].tap()
        XCTAssertTrue(app.staticTexts["chord Dsus4"].firstMatch.waitForNonExistence(timeout: 5), "the chord did not change")
        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].appears(within: 5), "Done did not ask about the unsaved change")
        app.buttons["Discard changes"].tap()
        XCTAssertTrue(app.buttons["Key, D"].appears(within: 5), "the song page did not come back")
        XCTAssertTrue(piece(app, startingWith: "chord Dsus4 ").appears(within: 5), "the saved chart lost its Dsus4")
        XCTAssertFalse(piece(app, startingWith: "chord D/F♯ ").exists, "the removed chord is back")

        // Edit as text opens today's editor on the same ChordPro.
        app.openTextEditor()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "Edit as text did not open the song editor")
        XCTAssertTrue(
            (editor.value as? String)?.contains("[D]Abide with me, fast [Dsus4]falls the even[A]tide") == true,
            "the editor shows other text: \(editor.value ?? "")")
    }
}

extension XCUIApplication {
    /// The song editor from a song's chart (PLS-112): the pencil opens Edit chart, and the editor is one tap further, under For everyone.
    func openTextEditor() {
        buttons["Edit chart"].tap()
        let everyone = buttons["For everyone"]
        if everyone.appears(within: 5) { everyone.tap() }
        let text = buttons["Edit as text"]
        XCTAssertTrue(text.appears(within: 5), "Edit chart did not offer Edit as text")
        text.tap()
    }
}
