// saving an import over unsaved work (`ImportReviewUITests`, iPhone only: a chord sheet scanned from Add song is read while the Library holds an
// unsaved chord in Edit chart, or typed text in Edit as text; its review opens over that page from Tools, or from an unsaved chord in Home, and
// Save 1 song keeps the work)

import XCTest

/// Intent (issue #1567): "On an iPhone, saving an import review that was opened over a Library page with unsaved work (Edit chart, a song's
/// text, Combine) keeps that page and its work". A read goes on while the person uses the app, and its review opens over whatever page the
/// Library holds. On an iPhone that is a song's page: Add song, which opens Combine songs and a new song, is off while an import runs. The sheet
/// is six pages, so the read is still going when the test has reached Tools. PL_SHOTS_DIR (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) keeps a
/// picture of each step.
final class ImportReviewUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad's review takes the page's place, and Review asks first")
    }

    func testSavingAnImportKeepsAnUnsavedChordUnderIt() throws {
        let app = try openASongWhileAnImportWaits()
        let status = hideAChord("C", in: app)
        shoot("chord-1-unsaved")

        saveTheImportFromTools(in: app, "chord")

        XCTAssertTrue(status.appears(within: 10), "saving the import closed Edit chart and its unsaved chord")
        XCTAssertEqual(status.label, "1 change", "Edit chart is back without its unsaved chord")
        shoot("chord-3-after-save")
        XCTAssertTrue(app.buttons["edit-done"].isHittable, "something still covers Edit chart")
        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].appears(within: 5), "Done no longer asks about the chord")
    }

    /// Intent (issue #1574): "opening a waiting import review from Home keeps the Library's page and its work". The question before the review
    /// is about the song in Home, the one on screen, so Discard changes answers nothing for the chord in the Library.
    func testAnImportOpenedFromAnUnsavedChordInHomeKeepsTheOneInTheLibrary() throws {
        let app = try openASongWhileAnImportWaits("own-2", state: "justMe=1,own=2,ownSetlist=1")
        let status = hideAChord("C", in: app)
        shoot("two-tabs-1-library")
        app.section("Home").tap()
        let song = app.descendants(matching: .any)["todays-practice-song-own-1"].firstMatch
        XCTAssertTrue(song.appears(within: 10), "Home does not list the player's first song")
        for _ in 0..<6 where !song.isHittable { app.swipeUp() }
        song.tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 10), "the song did not open in Home")
        _ = hideAChord("G", in: app)
        shoot("two-tabs-2-home")

        app.buttons["import-review"].tap()
        let question = app.alerts["Discard your changes?"]
        XCTAssertTrue(question.appears(within: 5), "Review did not ask about the chord on screen")
        shoot("two-tabs-3-question")
        question.buttons["Discard changes"].tap()
        saveTheReview(in: app, "two-tabs-4")

        shoot("two-tabs-5-after-save")
        XCTAssertTrue(status.appears(within: 10), "the review closed the Library's Edit chart, which the question did not name")
        XCTAssertEqual(status.label, "1 change", "Edit chart is back without its unsaved chord")
        XCTAssertTrue(app.staticTexts["My song 2"].firstMatch.exists, "another song came back than the one left in the Library")
    }

    func testSavingAnImportKeepsASongsTypedTextUnderIt() throws {
        let app = try openASongWhileAnImportWaits()
        app.openTextEditor()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "Edit as text did not open")
        // At the end of the chart, so the words are a line of their own.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.98)).tap()
        XCTAssertTrue(app.givesKeys(to: editor, within: 10), "the chart box did not take the keyboard")
        editor.typeText("\nEbbs out its little day")
        XCTAssertTrue(typed(in: editor), "the chart box did not take the words")
        // The keys go down only with a finger that is dragged onto them, and they cover the tabs. Dragged in the page's margin, beside the box.
        let margin = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: editor.frame.minX - 8, dy: editor.frame.minY + 40))
        margin.press(
            forDuration: 0.05, thenDragTo: margin.withOffset(CGVector(dx: 0, dy: app.frame.maxY - editor.frame.minY - 60)), withVelocity: .slow,
            thenHoldForDuration: 0.2)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed over the tabs")
        shoot("text-1-unsaved")

        saveTheImportFromTools(in: app, "text")

        XCTAssertTrue(editor.appears(within: 10), "the import closed the text editor and the words typed in it")
        XCTAssertTrue(typed(in: editor), "the text editor is back without the typed words: \(editor.value ?? "")")
        shoot("text-3-after-save")
        app.buttons["editor-back"].tap()
        XCTAssertTrue(app.alerts["Discard your changes?"].appears(within: 5), "Back no longer asks about the typed words")
    }

    // MARK: Steps

    private static let verses = [
        ["Amazing grace, how sweet the sound", "That saved a wretch like me"], ["I once was lost, but now am found", "Was blind, but now I see"],
        ["Twas grace that taught my heart to fear", "And grace my fears relieved"], ["How precious did that grace appear", "The hour I first believed"],
        ["Through many dangers, toils and snares", "I have already come"], ["Tis grace hath brought me safe thus far", "And grace will lead me home"],
    ]

    /// Two verses' lines on each page, with their chords above the words, as a scanned sheet has them.
    private func sheet() -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let font = UIFont.monospacedSystemFont(ofSize: 24, weight: .regular)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            for (number, verse) in Self.verses.enumerated() {
                context.beginPage()
                let lines = (number == 0 ? ["Amazing Grace"] : []) + ["G       C        G", verse[0], "G         Em        D", verse[1]]
                for (row, line) in lines.enumerated() {
                    (line as NSString).draw(at: CGPoint(x: 40, y: 60 + CGFloat(row) * 56), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                }
            }
        }
    }

    private func file(_ name: String, _ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(name)")
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// Scans the sheet from Add song, goes to Tools at once so its review waits, and opens one of the player's own songs in the Library.
    private func openASongWhileAnImportWaits(_ id: String = "own-1", state: String = "justMe=1,own=1") throws -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                route: "library", state: state,
                arguments: ["-smallestTextSize", "14", "-appearance", "Light", "-plScan", try file("sheet.pdf", sheet()).path]))
        XCTAssertTrue(app.buttons["Add song"].appears(within: 30), "the Library did not open")
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.buttons["add-song-import"].appears(within: 5), "Add song did not open")
        app.buttons["add-song-import"].tap()
        let scan = app.buttons["add-song-scan"]
        XCTAssertTrue(scan.appears(within: 5), "Import a chord sheet does not offer the scan")
        for _ in 0..<3 where !scan.isHittable { app.scrollViews.containing(.button, identifier: "add-song-scan").firstMatch.swipeUp() }
        scan.tap()
        XCTAssertTrue(scan.waitForNonExistence(timeout: 10), "Add song stayed open")
        app.section("Tools").tap()
        XCTAssertTrue(app.buttons["import-review"].appears(within: 240), "the scanned sheet's review does not wait")

        app.section("Library").tap()
        let row = app.descendants(matching: .any)["song-\(id)"].firstMatch
        XCTAssertTrue(row.appears(within: 10), "the player's own song is not in the Library")
        row.tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 10), "the song did not open")
        return app
    }

    /// Hides a chord of the open song for this person and leaves it unsaved; gives Edit chart's count of changes.
    private func hideAChord(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["song-edit"].tap()
        let chord = app.staticTexts["chord \(name)"].firstMatch
        XCTAssertTrue(chord.appears(within: 10), "Edit chart did not open")
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open")
        app.buttons["Hide for me"].tap()
        let status = app.staticTexts["edit-status"]
        XCTAssertTrue(status.appears(within: 5))
        XCTAssertEqual(status.label, "1 change")
        return status
    }

    /// Opens the waiting review from Tools and saves it.
    private func saveTheImportFromTools(in app: XCUIApplication, _ name: String) {
        app.section("Tools").tap()
        XCTAssertTrue(app.navigationBars["Tools"].appears(within: 5), "Tools did not come to the front")
        app.buttons["import-review"].tap()
        saveTheReview(in: app, "\(name)-2")
    }

    private func saveTheReview(in app: XCUIApplication, _ name: String) {
        XCTAssertTrue(app.buttons["check-looks-right"].appears(within: 15), "the scanned song did not open on the check page")
        app.buttons["check-looks-right"].tap()
        let save = app.buttons["Save 1 song"]
        XCTAssertTrue(save.appears(within: 10), "the review does not save the scanned song")
        shoot("\(name)-review")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10), "the review stayed open")
    }

    private func typed(in editor: XCUIElement) -> Bool { (editor.value as? String)?.contains("Ebbs out its little day") == true }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("import-\(name).png"))
    }
}
