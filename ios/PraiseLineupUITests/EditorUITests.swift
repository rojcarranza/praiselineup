// the song editor (typing PRD 7.5's song, saving, editing it again, finding it by search; a web address read as a chord page by
// Read this page, or kept in the box with a line when the page does not load; a new song set to E minor
// from the Key menu and its recording key to F♯ minor from the Original key menu, both kept on the chart's Key sheet;
// a long chart in its box of 300 points, where added sections and a second paste show, ready to type, with Paste level with the section
// chips, and the box's whole border staying between the top bar and the keyboard; only Back leaving once a field has the keyboard;
// a picture sheet with no writers or copyright line renamed and saved, and saved from its check page's Edit, over the
// Other Sources folder read in place; an import of a typed sheet and one with a scanned page, where Save keeps the first alone)

import XCTest

/// Intent (captain's plan PRE-9, piece 6 done-when): "pasting the Amazing Grace text from PRD 7.5 and filling the credits saves a
/// song that search finds" (typed here, as the editor's other way in), the leader's Edit on a church song keeps its chart, and
/// "a lineup can be built, reordered and published, and a lineup tempo leaves the song's own tempo alone".
final class EditorUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private static let longSong = "song-editor-C0C0C0C0-0000-4000-8000-000000000198"

    /// PRD 7.5's sample song, typed as a person would.
    private static let amazingGrace = """
        {title: Amazing Grace}
        {lyricist: John Newton}
        {key: G}
        {tempo: 72}
        {time: 3/4}
        {start_of_verse}
        A[G]mazing [G7]grace, how [C]sweet the [G]sound
        That [G]saved a [Em]wretch like [D]me
        {end_of_verse}
        """

    private func launch(route: String, state: String = "", reset: Bool = true, extra: [String] = []) -> XCUIApplication {
        var arguments: [String] =
            ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-showStarterSongs", "1"]
        if !state.isEmpty { arguments += ["-plState", state] }
        arguments += extra
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: reset))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Swipes the page until the element can be tapped (the page is longer than an iPhone, and a keyboard may cover it).
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 6) {
        for _ in 0..<swipes where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element) is not reachable")
    }

    /// Read this page sits right under the chart box, so with the keyboard up it is behind the keys, and a swipe coasts it past the top.
    /// A slow drag held at its end moves the page only as far as the finger goes.
    private func dragIntoView(_ element: XCUIElement, in app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        for _ in 0..<4 where !element.isHittable {
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element.isHittable, "\(element) is not reachable")
    }

    private func back(_ app: XCUIApplication) {
        let back = app.buttons["BackButton"]
        if back.appears(within: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
    }

    /// PLS-272 option B: the editor offers to find the original key from a recording; the sheet offers the microphone and a file and
    /// changes nothing until a key is tapped. (The microphone and the file picker are the system's; the matching is in KeyFinderTests.)
    func testEditorOffersToFindTheOriginalKeyFromARecording() {
        let app = launch(route: "song-editor", state: "editor=sample")
        let find = element(app, "editor-original-key-detect")
        reveal(find, in: app)
        find.tap()
        XCTAssertTrue(element(app, "key-detect-listen").appears(within: 5))
        XCTAssertTrue(element(app, "key-detect-file").exists)
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(element(app, "editor-original-key").appears(within: 5))
        XCTAssertEqual(element(app, "editor-original-key").label, "Original key, not set")
    }

    func testTypingAmazingGraceAndFillingTheCreditsSavesASongSearchFinds() {
        let app = launch(route: "song-editor", state: "justMe=1")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "Save is off until the chart and credits are there")
        // The copyright line first, below the fold, so the keyboard never covers it afterwards.
        let copyright = app.textFields["Public domain, or © and the publisher"]
        reveal(copyright, in: app)
        copyright.tap()
        copyright.typeText("Public domain")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText(Self.amazingGrace)
        // The typed directives filled the title and the writers; the live preview shows the song.
        XCTAssertTrue(
            app.textFields["Amazing Grace"].appears(within: 5)
                || app.textFields.matching(NSPredicate(format: "value == 'Amazing Grace'")).firstMatch.exists,
            "the title field did not fill from the title directive")
        XCTAssertTrue(app.buttons["Save"].isEnabled, "Save did not come on with the chart and credits filled")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 10), "the new song's chart did not open")
        XCTAssertTrue(app.staticTexts["John Newton · 3/4 · 72 BPM"].exists)

        // The leader's Edit opens the same song with its revision; a tempo change saves and the chart keeps its chords.
        app.openTextEditor()
        XCTAssertTrue(
            app.staticTexts["Revision history"].appears(within: 10) || revealed(app, "Revision history"), "the editor did not show the saved revision"
        )
        let tempo = element(app, "editor-tempo")
        reveal(tempo, in: app)
        app.buttons["Increase"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["John Newton · 3/4 · 73 BPM"].appears(within: 10), "the edited tempo did not show on the chart")
        XCTAssertTrue(app.buttons["Key, G"].exists, "the chart lost its key")

        // The open library's search finds the typed song. On an iPhone the chart covers the Library; on an iPad both show.
        let search = app.librarySearch
        if !search.exists { back(app) }
        XCTAssertTrue(search.appears(within: 5), "the Library did not show")
        search.tap()
        search.typeText("Newton")
        XCTAssertTrue(element(app, "song-typed-amazinggrace").appears(within: 5), "search did not find the typed song")
        XCTAssertTrue(app.staticTexts["1 song"].exists, "the starter hymn of the same name is not a church song")
        app.terminate()
    }

    /// Intent (issue #1006): the song editor's Key and Original key menus offer minor keys, so a song can be set to a key such as Em without
    /// typing a key line in ChordPro. A new song is set to E minor from the Key menu, then its recording key to F♯ minor from the Original
    /// key menu, which offers the keys in the song's mode; the chart and its Key sheet keep both as minor keys.
    func testANewSongSetToAMinorKeyFromTheMenusKeepsItsMinorKeys() {
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        let key = element(app, "editor-key")
        reveal(key, in: app)
        key.tap()
        XCTAssertTrue(app.staticTexts["Minor keys"].appears(within: 5), "the Key menu offers no minor keys")
        app.buttons["Em"].tap()
        XCTAssertEqual(key.label, "Key, Em", "the Key menu did not set the song to E minor")

        let copyright = app.textFields["Public domain, or © and the publisher"]
        reveal(copyright, in: app)
        copyright.tap()
        copyright.typeText("Public domain")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText("{title: God Rest Ye Merry, Gentlemen}\n{lyricist: Traditional}\n[Em]God rest ye merry, gentlemen, let [C]nothing you dis[B7]may\n")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, Em"].appears(within: 10), "the saved song's chart is not in E minor")

        app.openTextEditor()
        XCTAssertTrue(key.appears(within: 10), "the song editor did not open again")
        XCTAssertEqual(key.label, "Key, Em", "the editor did not open the saved song in E minor")
        let original = element(app, "editor-original-key")
        reveal(original, in: app)
        original.tap()
        XCTAssertTrue(app.buttons["F♯m"].appears(within: 5), "the Original key menu offers no minor keys on a song in a minor key")
        XCTAssertFalse(app.buttons["F♯"].exists, "the Original key menu offers major keys on a song in a minor key")
        app.buttons["F♯m"].tap()
        XCTAssertEqual(original.label, "Original key, F♯m")
        app.buttons["Save"].tap()

        let chartKey = app.buttons["Key, Em"]
        XCTAssertTrue(chartKey.appears(within: 10), "the chart lost its minor key")
        chartKey.tap()
        XCTAssertTrue(app.staticTexts["The original recording is in F♯m."].appears(within: 5), "the Key sheet does not name the minor recording key")
        XCTAssertEqual(element(app, "key-play-in-original").label, "Play in F♯m, the original key")
        app.terminate()
    }

    /// Intent (PLS-1183's approved plan): the chart is a box of 300 points that scrolls inside itself; + Verse, + Chorus and + Bridge bring the
    /// end of a long chart into the box, with the caret on the new section's empty line and the keyboard as it was, and Undo takes the section
    /// out again. The song is Soldiers of Christ, Arise, 175 lines.
    func testAnAddedSectionShowsInTheChartBoxReadyToType() {
        let app = launch(route: Self.longSong, state: "groups=2,large=200")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 60), "the song editor did not open")
        XCTAssertEqual(editor.frame.height, 300, accuracy: 1, "the chart is not in a box of 300 points")

        app.buttons["Add verse"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.appears(within: 2), "adding a section brought the keyboard up")
        shoot("box-verse-added-keys-down", app)
        // Two thirds down the box stands a line of the chart's last screenful, so what is typed there lands near the end.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.66)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10), "the box did not take the keyboard")
        editor.typeText("Zz")
        let typed = (editor.value as? String) ?? ""
        XCTAssertTrue(typed.suffix(200).contains("Zz"), "the box did not show the end of the chart: \(typed.suffix(200))")

        app.buttons["Add chorus"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.exists, "adding a section put the keyboard away")
        editor.typeText("Glory")
        shoot("box-chorus-typed", app)
        XCTAssertTrue(
            ((editor.value as? String) ?? "").hasSuffix("{start_of_chorus: Chorus}\nGlory\n{end_of_chorus}\n"),
            "what was typed did not land on the new section's empty line")

        let beforeBridge = (editor.value as? String) ?? ""
        app.buttons["Add bridge"].tap()
        XCTAssertTrue(((editor.value as? String) ?? "").hasSuffix("{start_of_bridge: Bridge}\n\n{end_of_bridge}\n"))
        // A second Undo would take out "Glory" too, so only a finished read may say the first did nothing: one read of this chart takes over 2
        // seconds on an iPad, and an `XCTWaiter` that ends during a read answers no.
        editor.press(XCUIKeyboardKey(rawValue: "z"), modifiers: .command, until: "Undo takes out the added section and nothing else") {
            let deadline = Date().addingTimeInterval(10)
            repeat {
                if editor.value as? String == beforeBridge { return true }
            } while Date() < deadline
            return false
        }
        app.terminate()
    }

    /// Intent (PLS-1183's approved plan, and issue #1305: "its whole border shows wherever the whole box fits: the bottom 8 points above the
    /// keyboard, and the top 8 points below the top bar when the page moves back down"): the page moves only when needed, and never past the
    /// chart box. A caret sent to the end of a long chart, and a key typed after the page was dragged either way, leave the whole bordered box
    /// between the top bar and the keyboard.
    func testTheWholeChartBoxStaysAboveTheKeyboard() {
        let app = launch(route: Self.longSong, state: "groups=2,large=200")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 60), "the song editor did not open")
        if UIDevice.current.userInterfaceIdiom == .pad {
            addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10), "the box did not take the keyboard")
        // Read once: a bar the simulator leaves out of the page for a moment measures as zero, and a box behind it would then pass.
        let barEnd = app.navigationBars["Song editor"].frame.maxY
        let box = element(app, "chart-box")
        // The suggestion bar is the keyboard's top edge; the keyboard's own frame leaves it out. The system names it one way when the keys first
        // come up and the other once a Command key has folded them away and back.
        let suggestions = app.otherElements.matching(NSPredicate(format: "identifier IN %@", ["SystemInputAssistantView", "inputAssistantView"])).firstMatch
        let keysTop = suggestions.frame.minY
        // An iPad Pro 11 on its side leaves 320 points between the top bar and the keyboard, 4 more than the box: 2 at each end.
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let clear: CGFloat = isPad ? 2 : 8
        func assertWholeBorderShows(_ after: String) {
            let keysAreUp = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in suggestions.exists && suggestions.frame.minY == keysTop }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [keysAreUp], timeout: 20), .completed, "after \(after) the keys did not come back")
            // The page moves once the keys have stopped, a few looks after they stand in place.
            let placed = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    box.frame.minY >= barEnd + clear - 0.5 && box.frame.maxY <= keysTop - clear + 0.5
                }, object: nil)
            XCTAssertEqual(
                XCTWaiter.wait(for: [placed], timeout: 10), .completed,
                "after \(after) the box's border, \(box.frame.minY) to \(box.frame.maxY), is not \(clear) points inside \(barEnd) to \(keysTop)")
            XCTAssertEqual(box.frame.height, 316, accuracy: 1, "the box is not its 300 points of chart with 8 points above and below")
        }
        // An iPad folds its keys away on a Command key and brings them back. Where the caret went shows only in where what is typed next lands.
        func typedAtTheEnd() -> Bool { (editor.value as? String)?.hasSuffix("Zz") == true }
        editor.press(.downArrow, modifiers: .command, until: "what is typed next lands at the chart's end", tries: 5) {
            assertWholeBorderShows("Command-Down")
            editor.typeText("Zz")
            return typedAtTheEnd()
        }
        shoot("box-after-end-typed", app)
        assertWholeBorderShows("typing at the end")

        // Dragged in the page's margin beside the box, and never onto the keys, which a drag takes down.
        func dragPage(from y: CGFloat, by points: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: editor.frame.minX - 8, dy: barEnd + y))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: points)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        dragPage(from: 250, by: -200)
        XCTAssertLessThan(box.frame.minY, barEnd, "the drag did not take the box's top behind the top bar")
        editor.typeText("Q")
        shoot("box-after-drag-up-typed", app)
        assertWholeBorderShows("a key typed with the page dragged up")
        // An iPhone's page is at its top with the whole box still above the keyboard, so only an iPad's drag down can hide the box's end.
        if isPad {
            dragPage(from: 100, by: 200)
            XCTAssertGreaterThan(box.frame.maxY, keysTop, "the drag did not take the box's end behind the keyboard")
            editor.typeText("R")
            shoot("box-after-drag-down-typed", app)
            assertWholeBorderShows("a key typed with the page dragged down")
        }
        app.terminate()
    }

    /// Intent (the design page's Chart field, issue #1305): where the box is taller than the room, as on an iPhone at the largest text size, as
    /// much of it as fits shows: all of its text, with one edge of the border.
    func testAtTheLargestTextSizeTheChartsTextStaysWholeAboveTheKeyboard() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an upright iPad has room for the whole box at every text size")
        let app = launch(
            route: Self.longSong, state: "groups=2,large=200",
            extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 60), "the song editor did not open")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.1)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10), "the box did not take the keyboard")
        editor.typeText("Zz")
        shoot("box-largest-typed", app)
        let bar = app.navigationBars["Song editor"]
        XCTAssertGreaterThanOrEqual(editor.frame.minY, bar.frame.maxY - 1, "the chart's text starts behind the top bar")
        XCTAssertEqual(editor.frame.height, 420, accuracy: 1, "the chart's text ends behind the keyboard")
        app.terminate()
    }

    /// Intent (PLS-1183's approved plan): the Back that asks is put up once a field takes the keyboard, so a swipe from the left edge no
    /// longer leaves from then, and Back still leaves at once when nothing changed.
    func testOnceAFieldHasTheKeyboardOnlyBackLeaves() {
        // Opened from a chart, so the editor is pushed on iPad too: opened on its own it fills the iPad's detail column, with no Back.
        let app = launch(route: "song-editor", state: "editor=sample")
        XCTAssertTrue(app.textViews["chart-editor"].appears(within: 10), "the song editor did not open")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 10), "the new song's chart did not open")
        app.openTextEditor()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        editor.tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10))
        let back = app.buttons["editor-back"]
        XCTAssertTrue(back.appears(within: 5), "the Back that asks was not put up with the keyboard")
        // From the left edge of the editor's own column: on iPad the screen's edge brings the sidebar instead.
        let column = app.navigationBars["Song editor"].frame
        let edge = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: column.minX + 1, dy: app.frame.height * 0.3))
        edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: column.width * 0.8, dy: 0)))
        XCTAssertFalse(editor.waitForNonExistence(timeout: 3), "a swipe from the edge left the editor")
        back.tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 10), "Back did not leave an editor with nothing changed")
        XCTAssertFalse(app.alerts["Discard your changes?"].exists, "Back asked with nothing changed")
        app.terminate()
    }

    /// Intent (PLS-1183's approved plan): the system Paste button puts a sheet into the chart box, a second paste joins it at the end and shows
    /// there, and the button stands level with the section chips beside it.
    func testPasteFillsTheBoxAndASecondPasteShowsItsEnd() {
        addTeardownBlock { UIPasteboard.general.items = [] }
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        let paste = app.descendants(matching: .any)["paste-chordpro"].firstMatch
        XCTAssertEqual(paste.frame.midY, app.buttons["Add verse"].frame.midY, accuracy: 1, "Paste does not stand level with the chips")
        UIPasteboard.general.string = (1...30).map { "[G]Line \($0)" }.joined(separator: "\n")
        paste.tap()
        let status = element(app, "chart-status")
        XCTAssertTrue(status.appears(within: 10), "the pasted sheet was not read")
        XCTAssertEqual(status.label, "30 chords read, in ChordPro brackets")
        shoot("box-pasted-once", app)
        UIPasteboard.general.string = "[C]The very end"
        paste.tap()
        expectation(for: NSPredicate(format: "label == '31 chords read, in ChordPro brackets'"), evaluatedWith: status)
        waitForExpectations(timeout: 10)
        shoot("box-pasted-twice", app)
        // The lowest line of the box is the chart's last one once its end shows.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.97)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10), "the box did not take the keyboard")
        editor.typeText("!")
        XCTAssertTrue(((editor.value as? String) ?? "").hasSuffix("[C]The very end!"), "the second paste's end did not show in the box")
        app.terminate()
    }

    /// Intent (issue #1291): at the largest text size the Paste button stood about 16 points higher than + Verse. The test above reads the row at
    /// the default size only, where the button and the chips are equally tall and no alignment shows.
    func testPasteStandsLevelWithTheChipsAtTheLargestTextSize() {
        let app = launch(route: "song-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let paste = app.descendants(matching: .any)["paste-chordpro"].firstMatch
        XCTAssertTrue(paste.appears(within: 10), "the song editor did not open")
        let verse = app.buttons["Add verse"].frame
        XCTAssertGreaterThan(verse.minX, paste.frame.maxX, "+ Verse is not beside Paste, so their heights compare nothing")
        XCTAssertGreaterThan(abs(verse.height - paste.frame.height), 2, "Paste is as tall as the chips, so no alignment shows")
        XCTAssertEqual(paste.frame.midY, verse.midY, accuracy: 1, "Paste does not stand level with the chips")
        shoot("paste-row-largest", app)
        app.terminate()
    }

    /// Intent (PRD 6.2 J, piece 2, and PLS-1190's plan: one editor that reads chords above the words, ChordPro and a mix): text with chords on
    /// the line above the words becomes ChordPro, with a preview to check before saving, a line saying how many chords were read, and a list of
    /// the lines the app could not read.
    func testChordsAboveWordsTypedIntoTheOneEditorShowTheChartAndSaveIt() {
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "Save is off until there is a chart and credits")
        let copyright = app.textFields["Public domain, or © and the publisher"]
        reveal(copyright, in: app)
        copyright.tap()
        copyright.typeText("Public domain")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText(
            "{title: Amazing Grace}\n{lyricist: John Newton}\nVerse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\nG  C  D  repeat\n")
        XCTAssertTrue(element(app, "unreadable-lines").appears(within: 5), "the line the app could not read as chords was not listed")
        XCTAssertEqual(element(app, "chart-status").label, "4 chords read, written above the words", "the status line did not count the chords")
        XCTAssertFalse(app.otherElements["beats-editor"].exists, "Beats per chord shows only for bracket chords")
        XCTAssertTrue(app.buttons["Save"].isEnabled, "Save did not come on with the chart and credits filled")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 10), "the pasted song's chart did not open")
        XCTAssertTrue(app.staticTexts["John Newton · 4/4 · 80 BPM"].exists)
        app.terminate()
    }

    /// Intent (PLS-1190 pasted-link): a web address alone in the chart box offers Read this page; with no connection the line says so, the address
    /// stays in the box and Save stays off. An address edited since then drops that line, so the box's keys still reach the page reading.
    func testAnAddressThatDoesNotLoadSaysSoAndStaysInTheBox() {
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText("http://127.0.0.1:1/song")
        let read = element(app, "read-this-page")
        XCTAssertTrue(read.appears(within: 5), "a lone web address did not offer Read this page")
        dragIntoView(read, in: app)
        shoot("read-page-offer", app)
        read.tap()
        let warning = app.staticTexts["This page did not load. Check your connection. The address stays in the box."]
        XCTAssertTrue(warning.appears(within: 30), "the failed reading was not said")
        shoot("read-page-offline", app)
        XCTAssertEqual(editor.value as? String, "http://127.0.0.1:1/song", "the address left the box")
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        // Reading put the keyboard away. Low in the box, below its one line, the caret lands at the address's end.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.appears(within: 10), "the box did not take the keyboard")
        editor.typeText("2")
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5), "editing the address left the failed reading's line up")
        app.terminate()
    }

    /// Intent (PLS-1190 pasted-link): Read this page fills the title and the chart box with the page's song. The saved chord page is served by
    /// `ios/Tools/with_share_page.sh` (the nightly serves it too) and its address comes in `TEST_RUNNER_PL_SHARE_PAGE_URL`.
    func testReadThisPageFillsTheTitleAndTheChart() throws {
        guard let address = ProcessInfo.processInfo.environment["PL_SHARE_PAGE_URL"] else {
            throw XCTSkip("Run through ios/Tools/with_share_page.sh, which serves the saved chord page.")
        }
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText(address)
        let read = element(app, "read-this-page")
        XCTAssertTrue(read.appears(within: 5), "a lone web address did not offer Read this page")
        dragIntoView(read, in: app)
        read.tap()
        let status = element(app, "chart-status")
        let readIt = NSPredicate(format: "label CONTAINS 'chords read'")
        expectation(for: readIt, evaluatedWith: status)
        waitForExpectations(timeout: 60)
        XCTAssertFalse((editor.value as? String ?? "").contains("http"), "the address stayed in the box")
        shoot("read-page-filled-chart", app)
        let title = app.staticTexts["Amazing Grace"]
        reveal(title, in: app, swipes: 12)
        shoot("read-page-filled-title", app)
        XCTAssertFalse(app.staticTexts["Untitled"].exists, "the page's title did not fill the live preview")
        app.terminate()
    }

    /// Intent (PLS-1190 pasted-link, "then the reading ShareImport does"): a page that states no key fills the key the share panel would save,
    /// the key of its first chord, not the editor's default G. The saved hymn in D sits beside the served page.
    func testAPageThatStatesNoKeyFillsTheKeyOfItsFirstChord() throws {
        guard let served = ProcessInfo.processInfo.environment["PL_SHARE_PAGE_URL"] else {
            throw XCTSkip("Run through ios/Tools/with_share_page.sh, which serves the saved chord page.")
        }
        let address = served.replacingOccurrences(of: "chord-page-amazing-grace.html", with: "chord-page-in-d.html")
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        app.revealBelowTheBar(editor, bar: app.navigationBars.firstMatch)
        editor.tap()
        editor.typeText(address)
        let read = element(app, "read-this-page")
        XCTAssertTrue(read.appears(within: 5), "a lone web address did not offer Read this page")
        dragIntoView(read, in: app)
        read.tap()
        expectation(for: NSPredicate(format: "label CONTAINS 'chords read'"), evaluatedWith: element(app, "chart-status"))
        waitForExpectations(timeout: 60)
        let key = element(app, "editor-key")
        reveal(key, in: app)
        XCTAssertEqual(key.label, "Key, D", "the key of the page's first chord did not fill")
        app.terminate()
    }

    /// Intent (PLS-46, the captain's words after scanning a sheet): "i want to change the title, i can't save to change the title of the
    /// song". The sheet they scanned, Hosanna in the Other Sources folder, has no writers or copyright line. It is imported in place,
    /// renamed in the song editor and saved. Skipped where the folder is absent; no song text is printed.
    func testAnImportedSheetWithNoCreditsSavesANewTitle() throws {
        let app = launch(route: "library", state: "justMe=1,events=solo-leader", extra: ["-plImport", try NotSongSelect.hosanna(), "-plImportSave"])
        let row = showChurchSongs(app)
        XCTAssertTrue(row.appears(within: 10), "the imported sheet is not in the Library")
        row.tap()
        XCTAssertTrue(app.buttons["Edit chart"].appears(within: 10), "the leader's Edit is not on the imported song's chart")
        app.openTextEditor()

        // The Library's search, which still reads "Hosanna", stays on screen beside the editor on an iPad.
        let title = app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Hosanna' AND NOT placeholderValue CONTAINS 'Search'")).firstMatch
        XCTAssertTrue(title.appears(within: 10), "the editor did not open on the imported title")
        // A whole song's live preview sits above the credits.
        reveal(title, in: app, swipes: 20)
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let typed = (title.value as? String) ?? ""
        title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count) + "Hosanna\n")
        // typeText can return while the app is still taking the keys, the keyboard still over the credits. A swipe then reaches
        // the page once the return key has put the keyboard away, coasts to the page's foot and leaves the copyright line under the
        // navigation bar, where swiping up never brings it back. So the page is read only once the return key has been taken.
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 15), "the app did not take the typed title and its return key")
        reveal(app.textFields["Public domain, or © and the publisher"], in: app, swipes: 20)
        shoot("editor-renamed-credits", app)
        XCTAssertTrue(app.buttons["Save"].isEnabled, "Save stayed off for a song that came without writers or a copyright line")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["Hosanna"].appears(within: 10), "the chart did not show the new title")
        shoot("chart-renamed", app)
        back(app)
        XCTAssertTrue(row.appears(within: 5), "the Library did not show")
        XCTAssertTrue(row.label.hasPrefix("Hosanna"), "the Library row lost the song")
        XCTAssertFalse(row.label.contains("Acoustic"), "the Library still shows the title read off the sheet")
        app.terminate()
    }

    /// Intent (PLS-1141): the import review draws its song list lazily, so a folder of more than 100 songs opens without the Debug
    /// stop on an eager `PLListGroup`.
    func testAFolderOfOver100SongsOpensInTheImportReview() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("long-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for number in 1...120 {
            let title = String(format: "Song %03d", number)
            try "{title: \(title)}\n{key: G}\n{start_of_verse}\n[G]Amazing [C]grace how [G]sweet\n{end_of_verse}\n"
                .write(to: folder.appendingPathComponent("\(title).cho"), atomically: true, encoding: .utf8)
        }
        let app = launch(route: "import", extra: ["-plImport", folder.path])
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Song 001'")).firstMatch
        XCTAssertTrue(first.appears(within: 120), "the import review did not open on a folder of 120 songs")
        app.terminate()
    }

    /// Intent (docs/PRD.md, section 6.6, rules 25 and 26): "Nothing a person brings to Add song is saved before they tap Save" and "A file the
    /// app could not read fully is never saved with chords missing", for a typed sheet and one whose second page is a scan.
    func testSaveKeepsTheWholeSheetAndNotTheOneWithAnUnreadPage() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("part-read-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = "Key: G\n\nVerse 1\nG         G7        C      G\nAmazing grace, how sweet the sound\nEm       D\nThat saved a wretch like me"
        let second = "Verse 2\nG         C         G\nTwas grace that taught my heart to fear\nAm        D7        G\nAnd grace my fears relieved"
        try sheet(["Whole Grace\n\(first)", second], scanned: []).write(to: folder.appendingPathComponent("Whole Grace.pdf"))
        try sheet(["Half Grace\n\(first)", second], scanned: [1]).write(to: folder.appendingPathComponent("Half Grace.pdf"))

        // Alone, as a launch with no state is a sample person whose saved songs no library lists.
        let app = launch(route: "import", state: "justMe=1", extra: ["-plImport", folder.path])
        XCTAssertTrue(app.navigationBars["Import songs"].appears(within: 120), "the import review did not open")
        shoot("import-part-read", app)
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Half Grace.pdf' AND label CONTAINS 'Page 2 could not be read'"))
                .firstMatch.appears(within: 5), "the sheet with a scanned page is not named with its page")
        let save = app.buttons["Save 1 song"]
        XCTAssertTrue(save.appears(within: 5), "the review does not offer the whole sheet alone")
        save.tap()

        XCTAssertTrue(app.librarySearch.appears(within: 10), "the library did not open after the save")
        app.librarySearch.tap()
        app.librarySearch.typeText("Grace")
        let songs = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND label CONTAINS 'Grace'"))
        XCTAssertTrue(songs.matching(NSPredicate(format: "label BEGINSWITH 'Whole Grace'")).firstMatch.appears(within: 10), "Save did not save the whole sheet")
        XCTAssertFalse(songs.matching(NSPredicate(format: "label BEGINSWITH 'Half Grace'")).firstMatch.exists, "the half read sheet was saved")
        shoot("library-after-part-read", app)
        app.terminate()
    }

    /// A PDF with these pages, the scanned ones as a picture of the page.
    private func sheet(_ pages: [String], scanned: Set<Int>) -> Data {
        let paper = CGRect(x: 0, y: 0, width: 612, height: 792)
        func write(_ page: String) {
            for (index, line) in page.components(separatedBy: "\n").enumerated() {
                let place = CGPoint(x: 40, y: 40 + 18 * index)
                (line as NSString).draw(at: place, withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)])
            }
        }
        return UIGraphicsPDFRenderer(bounds: paper).pdfData { pdf in
            for (index, page) in pages.enumerated() {
                pdf.beginPage()
                if scanned.contains(index) {
                    UIGraphicsImageRenderer(bounds: paper).image { context in
                        UIColor.white.setFill()
                        context.fill(paper)
                        write(page)
                    }.draw(in: paper)
                } else {
                    write(page)
                }
            }
        }
    }

    /// The same sheet before it is saved: the check page's Edit opens the editor on it, and the editor saves it without the credits
    /// the sheet never had.
    func testASheetEditedOnItsCheckPageSavesWithoutCredits() throws {
        let app = launch(route: "import", extra: ["-plImport", try NotSongSelect.hosanna()])
        let edit = element(app, "check-edit")
        XCTAssertTrue(edit.appears(within: 120), "the check page did not open on the sheet")
        edit.tap()
        XCTAssertTrue(
            app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Hosanna'")).firstMatch.appears(within: 10),
            "the editor did not open on the sheet's title")
        XCTAssertTrue(app.buttons["Save"].isEnabled, "Save stayed off for a sheet that came without writers or a copyright line")
        app.buttons["Save"].tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 10), "the check page stayed open after the editor saved the sheet")
        app.terminate()
    }

    /// Intent (PLS-50's goal): a song with no writers shows "4/4 · 80 BPM" under its title in the Library and on its chart, with no
    /// leading dot. The Hosanna sheet came without writers, as pictures often do.
    func testASheetWithoutWritersShowsTimeAndTempoUnderItsTitle() throws {
        let app = launch(route: "library", state: "justMe=1,events=solo-leader", extra: ["-plImport", try NotSongSelect.hosanna(), "-plImportSave"])
        let row = showChurchSongs(app)
        XCTAssertTrue(row.appears(within: 10), "the imported sheet is not in the Library")
        reveal(row, in: app)
        shoot("library-no-writers", app)
        let rowLabel = row.label
        row.tap()
        XCTAssertTrue(app.buttons["Edit chart"].appears(within: 10), "the imported song's chart did not open")
        shoot("chart-no-writers", app)
        // The row's words are title, subtitle and key, in that order.
        XCTAssertTrue(rowLabel.contains(", 4/4 · 80 BPM, "), "the Library row reads: \(rowLabel)")
        XCTAssertFalse(rowLabel.contains("· 4/4"), "the Library row reads: \(rowLabel)")
        XCTAssertTrue(app.staticTexts["4/4 · 80 BPM"].exists, "the chart's line under the title is not \"4/4 · 80 BPM\"")
        app.terminate()
    }

    /// PLS-489 piece 2: with no beats entered the editor shows the beats guessed from the words (a beat for each syllable in whole bars, each
    /// chord starting on a bar line or half way through one), and a tap on a chord corrects the guess.
    func testTheEditorShowsTheGuessedBeatsAndACorrectionReplacesThem() {
        let app = launch(route: "song-editor")
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor did not open")
        editor.tap()
        editor.typeText(Self.amazingGrace)
        // A guessed chord starts on a bar line or half way through a bar, and a bar of 3/4 has no half: each of the first line's four
        // chords holds a whole bar, so G is held three beats.
        let chord = element(app, "beats-0.0-0")
        XCTAssertTrue(chord.appears(within: 5), "the beats editor did not show")
        // The keyboard covers the card: drag the page up in small steps until the chord clears it.
        for _ in 0..<8 where !chord.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        }
        XCTAssertTrue(chord.isHittable, "the beats editor is not reachable")
        XCTAssertEqual(chord.label, "G, 3 beats", "the editor did not show the guess")
        shoot("beats-guess", app)
        chord.tap()
        app.buttons["6 beats"].tap()
        XCTAssertEqual(element(app, "beats-0.0-0").label, "G, 6 beats", "the correction did not replace the guess")
        XCTAssertTrue(element(app, "beats-clear-0.0").exists, "a corrected line offers to go back to the guess")
        shoot("beats-corrected", app)
        app.terminate()
    }

    /// The imported sheet's Library row, found through Library's search across libraries. The app reads the sheet at launch, before the Library shows, so the
    /// library's search waits as long as the reading takes. The library draws only the rows on screen, and in A to Z the sheet is among
    /// the church's own songs, where it is found by its id.
    private func showChurchSongs(_ app: XCUIApplication) -> XCUIElement {
        let back = app.buttons["library-back"]
        if back.appears(within: 120) { back.tap() }
        let every = app.textFields["Search all libraries"]
        if every.appears(within: 20) {
            every.tap()
            every.typeText("Hosanna")
        }
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND label CONTAINS[c] 'hosanna'")).firstMatch
        _ = row.appears(within: 120)
        return row
    }

    /// With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), a journey's pictures are kept there; without it nothing is written.
    private func shoot(_ name: String, _ app: XCUIApplication) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        // The screen, not the app: the app's own picture comes out cut on an iPad on its side.
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    private func revealed(_ app: XCUIApplication, _ text: String) -> Bool {
        for _ in 0..<6 where !app.staticTexts[text].exists { app.swipeUp() }
        return app.staticTexts[text].exists
    }

    func testLeaderBuildsReordersAndPublishesTheLineup() {
        let app = launch(route: "lineup-editor")
        XCTAssertTrue(app.staticTexts["Songs · 5"].appears(within: 10), "the lineup editor did not open on this Sunday's five songs")
        XCTAssertTrue(app.staticTexts["Published"].exists, "the sample lineup starts published")
        // Build: take Amazing Grace out, then add a starter hymn from the library. Amazing Grace is one of the old starter songs, which
        // the library no longer offers (PLS-445); the lineup keeps playing the ones it has.
        let remove = app.buttons["Remove Amazing Grace"]
        reveal(remove, in: app)
        remove.tap()
        XCTAssertTrue(app.staticTexts["Songs · 4"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Draft"].exists, "an edit makes the lineup a draft")
        for _ in 0..<6 where !app.buttons["Add from library"].isHittable { app.swipeDown() }
        app.buttons["Add from library"].tap()
        app.searchSongSheet("Amazing Grace")
        XCTAssertTrue(app.staticTexts["No songs match “Amazing Grace”."].appears(within: 5), "the library sheet offers an old starter song")
        app.searchSongSheet("A Mighty Fortress")
        let fortress = element(app, "add-mighty-fortress")
        XCTAssertTrue(fortress.appears(within: 5), "the library sheet did not show the starter hymn")
        fortress.tap()
        XCTAssertTrue(app.staticTexts["Songs · 5"].appears(within: 5))
        // Reorder: Come Thou Fount to the top.
        // Press and hold the song, then drag it above the first one (PLS-61: drag instead of the arrows).
        let fountRow = element(app, "lineup-fount")
        let firstRow = element(app, "lineup-holy")
        fountRow.press(forDuration: 1.0, thenDragTo: firstRow, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(element(app, "lineup-fount").frame.minY < element(app, "lineup-holy").frame.minY, "Come Thou Fount did not move above Holy, Holy, Holy")
        // This Sunday's tempo for A Mighty Fortress Is Our God: 86, two steps up from its own 84.
        let fortressRow = element(app, "lineup-mighty-fortress")
        reveal(fortressRow, in: app)
        fortressRow.tap()
        XCTAssertTrue(app.buttons["Save for this Sunday"].appears(within: 5), "the song's sheet did not open")
        app.buttons["Increase"].tap()
        app.buttons["Increase"].tap()
        app.buttons["Save for this Sunday"].tap()
        XCTAssertTrue(app.staticTexts["86 BPM"].appears(within: 5), "the row did not show this Sunday's tempo")
        // Publish.
        let publish = app.buttons["Publish and notify the team"]
        reveal(publish, in: app)
        publish.tap()
        // Intent (task PREB-24): the editor stops saying telling the team comes with a later build.
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH 'Published on this' AND label ENDSWITH 'Your team is told once you create or join a church.'")
            ).firstMatch.appears(within: 5), "the lineup did not publish")

        // This Sunday shows the new order and tempo; the library keeps the song's own tempo.
        back(app)
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 5), "This Sunday did not come back")
        let fount = element(app, "song-fount")
        let holy = element(app, "song-holy")
        XCTAssertTrue(fount.exists && holy.exists)
        XCTAssertTrue(fount.frame.minY < holy.frame.minY, "This Sunday does not show Come Thou Fount first")
        XCTAssertTrue(app.staticTexts["Martin Luther; tr. Frederic H. Hedge · 4/4 · 86 BPM"].exists, "This Sunday does not show the lineup's tempo")
        app.terminate()
        let library = launch(route: "library", reset: false)
        XCTAssertTrue(library.openLibrary("Starter"), "the Songbook did not open")
        library.searchLibrary("Mighty Fortress")
        XCTAssertTrue(
            library.staticTexts["Martin Luther; tr. Frederic H. Hedge · 4/4 · 84 BPM"].appears(within: 10), "the library's own tempo changed")
        library.terminate()
    }
}
