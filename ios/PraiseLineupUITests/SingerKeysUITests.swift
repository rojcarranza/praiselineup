// the lineup editor (remove and add back, reorder, this Sunday's tempo, publish), singers' keys (`SingerKeysUITests`:
// two singers' keys saved in the song editor and kept on reopening, both moved with a corrected name of the song's key,
// one's old key picked again and kept, then the leader's key on the setlist row and first in its sheet, tapped and saved
// as this Sunday's key)

import XCTest

/// Intent (PLS-328, the captain's pick from the market research): "Keys saved per singer. A song keeps "Anna: G, Ruth: B♭"; the setlist
/// editor offers that key when the person leads." The leader saves two singers' keys on a song, then builds this Sunday's setlist, which
/// Anna Visser leads: the setlist editor shows Anna's key on the song's row and offers it first in the song's sheet, and one tap sets it.
final class SingerKeysUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", reset: Bool) -> XCUIApplication {
        var arguments: [String] =
            ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-showStarterSongs", "1"]
        if !state.isEmpty { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: reset))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Swipes the page up until the element sits in the top part of the screen, clear of the keys and the bottom edge.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 8) {
        for _ in 0..<swipes where !(element.exists && element.isHittable && element.frame.minY < app.frame.height * 0.6) { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element) is not reachable")
    }

    /// Opens the song editor's Add a singer's key menu and picks a person, then their key.
    private func addSingerKey(_ person: String, _ key: String, in app: XCUIApplication) {
        let add = element(app, "editor-add-singer-key")
        reveal(add, in: app)
        add.tap()
        let name = app.buttons[person]
        XCTAssertTrue(name.appears(within: 5), "the menu does not offer \(person)")
        name.tap()
        let pick = app.buttons[key]
        XCTAssertTrue(pick.appears(within: 5), "the menu does not offer \(person) the key \(key)")
        pick.tap()
        XCTAssertTrue(element(app, "editor-singer-key-\(person)").appears(within: 5), "\(person)'s key did not show in the editor")
    }

    func testASongKeepsEachSingersKeyAndTheSetlistEditorOffersTheLeadersKey() {
        // The leader writes Amazing Grace (in G) and saves Anna's key, A, and Esther's, B♭.
        let app = launch(route: "song-editor", state: "editor=sample", reset: true)
        XCTAssertTrue(app.textViews["chart-editor"].appears(within: 10), "the song editor did not open")
        addSingerKey("Anna Visser", "A", in: app)
        addSingerKey("Esther de Vries", "B♭", in: app)
        XCTAssertEqual(element(app, "editor-singer-key-Anna Visser").label, "Key for Anna Visser, A")
        XCTAssertEqual(element(app, "editor-singer-key-Esther de Vries").label, "Key for Esther de Vries, B♭")
        shoot("after-song-editor", app)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 10), "the new song's chart did not open")

        // Opened again, the editor reads both keys back from the saved song.
        app.openTextEditor()
        let anna = element(app, "editor-singer-key-Anna Visser")
        XCTAssertTrue(anna.appears(within: 10), "the saved song lost Anna's key")
        XCTAssertEqual(anna.label, "Key for Anna Visser, A")
        XCTAssertEqual(element(app, "editor-singer-key-Esther de Vries").label, "Key for Esther de Vries, B♭")

        // The leader corrects the name of the song's key: the rows show the keys the save will write, and Anna's old key picked again stays.
        let songKey = element(app, "editor-key")
        reveal(songKey, in: app)
        songKey.tap()
        let f = app.buttons["F"]
        XCTAssertTrue(f.appears(within: 5), "the Key menu offers no F")
        f.tap()
        reveal(anna, in: app)
        XCTAssertEqual(anna.label, "Key for Anna Visser, G")
        XCTAssertEqual(element(app, "editor-singer-key-Esther de Vries").label, "Key for Esther de Vries, A♭")
        shoot("after-corrected-key", app)
        anna.tap()
        let a = app.buttons["A"]
        XCTAssertTrue(a.appears(within: 5), "Anna's menu offers no A")
        a.tap()
        XCTAssertEqual(anna.label, "Key for Anna Visser, A", "the key Anna had, picked again, did not stay")
        shoot("after-old-key-again", app)
        app.terminate()

        // This Sunday is Anna's to lead. The setlist editor adds the song, still in G, and its row names Anna's key.
        let editor = launch(route: "lineup-editor", reset: false)
        XCTAssertTrue(editor.staticTexts["Songs · 5"].appears(within: 10), "the setlist editor did not open on this Sunday")
        editor.buttons["Add from library"].tap()
        let search = editor.textFields["Title, artist or key"]
        XCTAssertTrue(search.appears(within: 5), "the library sheet did not open")
        search.tap()
        search.typeText("Amazing")
        let add = element(editor, "add-typed-amazinggrace")
        XCTAssertTrue(add.appears(within: 5), "the library sheet does not list the saved song")
        add.tap()
        let row = element(editor, "lineup-typed-amazinggrace")
        XCTAssertTrue(row.appears(within: 5), "the song did not join the setlist")
        reveal(row, in: editor)
        XCTAssertTrue(row.label.hasSuffix("key G, 3/4, 72 BPM, Anna sings it in A"), "the row reads: \(row.label)")
        XCTAssertTrue(editor.staticTexts["Anna: A"].exists, "the row does not show Anna's key")
        shoot("after-setlist", editor)

        // The song's sheet offers Anna's key first, marked as hers to lead, then Esther's.
        row.tap()
        XCTAssertTrue(editor.buttons["Save for this Sunday"].appears(within: 5), "the song's sheet did not open")
        let annas = element(editor, "singer-key-Anna Visser")
        let esthers = element(editor, "singer-key-Esther de Vries")
        XCTAssertTrue(annas.appears(within: 5), "the sheet does not offer Anna's key")
        XCTAssertEqual(annas.label, "Anna, A, leads this date")
        XCTAssertEqual(esthers.label, "Esther, B♭")
        XCTAssertTrue(annas.frame.minX < esthers.frame.minX || annas.frame.minY < esthers.frame.minY, "the leader's key is not first")
        XCTAssertFalse(annas.isSelected, "the sheet changed the key before the leader chose")
        shoot("after-setlist-sheet", editor)

        // One tap sets this Sunday's key to Anna's; the library song keeps G.
        annas.tap()
        XCTAssertTrue(annas.isSelected, "Anna's key is not the chosen one")
        // The key grid is the one in the song's sheet: on an iPad the chart beside the setlist has chord buttons named A too.
        let sheet = editor.scrollViews.containing(.any, identifier: "singer-key-Anna Visser").firstMatch
        XCTAssertTrue(sheet.buttons["A"].isSelected, "the key grid does not show A chosen")
        shoot("after-setlist-sheet-chosen", editor)
        editor.buttons["Save for this Sunday"].tap()
        XCTAssertTrue(editor.staticTexts["Key A · was G"].appears(within: 5), "the row does not play the song in Anna's key")
        XCTAssertTrue(editor.staticTexts["Anna: A"].waitForNonExistence(timeout: 5), "the row still offers a key the setlist already uses")
        XCTAssertFalse(row.label.contains("sings it in"), "the row still offers a key the setlist already uses: \(row.label)")
        shoot("after-setlist-chosen", editor)
        editor.terminate()
    }

    /// With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the journey's pictures are kept there; without it nothing is written.
    private func shoot(_ name: String, _ app: XCUIApplication) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}
