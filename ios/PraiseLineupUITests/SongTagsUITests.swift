import XCTest

/// Intent (captain, PLS-330): "Song tags and themes. Tags such as Communion, Christmas or Fast, and a Library filter for them when
/// planning." A leader tags a song in the song editor; the Library's tag chip then shows only the tagged songs, and so does the
/// setlist editor's Add from library while a date is planned. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the
/// pages are photographed there.
final class SongTagsUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-showStarterSongs", "1"] + (reset ? ["-plResetStore"] : [])
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Swipes the page until the element can be tapped (the editor is longer than an iPhone, and the keyboard may cover it).
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 8) {
        for _ in 0..<swipes where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element) is not reachable")
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    /// What the audits found, every page's at once, checked when the journey ends.
    private var findings: [String] = []

    /// The checks the Library and the editor pass in AccessibilityAuditTests, here with tags on the page. The text-clipped check is left out
    /// as it is on the Library (it reads one-line song titles as cut although they draw whole), and the contrast check as on the lineup
    /// editor beside a song: the tab bar's glass blurs whatever scrolls under it. The hit-area, label, trait, element and Dynamic Type checks stay.
    /// Three findings on what was there before the tags are ignored: a hit area on text, as AccessibilityAuditTests does, since text is
    /// never a target; the original key's Look it up link above the tags, whose tap area is its words alone (PLS-360); and Dynamic Type on
    /// the toolbar's Save pill, which it reads as fixed although the text scales, as on Combine songs. AccessibilityAuditTests sees neither
    /// of the last two on the editor, since it audits the editor's top and skips Dynamic Type on song pages.
    /// The element check runs alone and first, as in AccessibilityAuditTests (PREB-34): run in one audit with the Dynamic Type check, it
    /// reads the page while that check has grown its text and reports texts with no element.
    /// On the iPad the song's chart is drawn on these pages too: the editor's live preview, the song the Library opens beside the list, and
    /// the setlist's song beside Add from library. The Dynamic Type check reads the chart's chords and words as fixed, since they follow the
    /// chart's own text size, which is why a song page skips that check; the iPad leaves it out, and the iPhone runs keep it for the tags.
    /// On Add from library the iPad's element check also reports text with no element, every run, where the setlist's chart shows beside
    /// the sheet; the same sheet and tags pass it on the iPhone, so the iPad skips that check on the sheet alone.
    private func audit(_ app: XCUIApplication, page: String, sheetBesideChart: Bool = false) throws {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let besideChart: XCUIAccessibilityAuditType = pad ? .dynamicType : []
        if !(pad && sheetBesideChart) { try app.performAccessibilityAudit(for: .elementDetection, judge(page)) }
        try app.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .elementDetection]).subtracting(besideChart), judge(page))
    }

    private func judge(_ page: String) -> (XCUIAccessibilityAuditIssue) -> Bool {
        { issue in
            if let element = issue.element {
                if issue.auditType == .hitRegion, element.elementType == .staticText || element.identifier == "editor-original-key-lookup" { return true }
                if issue.auditType == .dynamicType, element.elementType == .button, element.label == "Save" { return true }
            }
            let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.identifier) \($0.frame)" } ?? "nil"
            self.findings.append("\(page): \(issue.auditType) \(issue.detailedDescription) element=\(element)")
            return true
        }
    }

    func testATagAddedInTheEditorFiltersTheLibraryAndAddFromLibrary() throws {
        // The leader writes Amazing Grace (the editor's sample) and tags it Communion and Slow: one with the return key, one with Add.
        let app = launch(route: "song-editor", state: "editor=sample")
        let field = app.textFields["Add a tag"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the song editor has no tag field")
        reveal(field, in: app)
        field.tap()
        field.typeText("Communion\n")
        XCTAssertTrue(element(app, "editor-tag-Communion").waitForExistence(timeout: 5), "the return key did not add the tag")
        reveal(field, in: app)
        field.tap()
        field.typeText("Slow")
        element(app, "editor-tag-add").tap()
        XCTAssertTrue(element(app, "editor-tag-Slow").waitForExistence(timeout: 5), "Add did not add the tag")
        field.typeText("\n")
        for _ in 0..<3 { app.swipeUp() }
        shoot("editor-tags")
        try audit(app, page: "song editor")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 10), "the tagged song's chart did not open")

        // The Library offers the song's tags; Communion leaves the tagged song alone, and a second tap shows every song again.
        let search = app.textFields["Title, artist or key"]
        if !search.exists {
            let back = app.buttons["BackButton"]
            if back.waitForExistence(timeout: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the Library did not show")
        let communion = element(app, "tag-filter-Communion")
        XCTAssertTrue(communion.waitForExistence(timeout: 5), "the Library offers no Communion tag")
        XCTAssertTrue(element(app, "tag-filter-Slow").exists)
        XCTAssertTrue(element(app, "song-grace").exists, "the starter hymn shows before a tag is picked")
        shoot("library-tags")
        communion.tap()
        XCTAssertTrue(app.staticTexts["1 song"].waitForExistence(timeout: 5), "the Communion tag did not leave one song")
        XCTAssertTrue(element(app, "song-typed-amazinggrace").exists, "the tagged song is not listed under its tag")
        XCTAssertFalse(element(app, "song-grace").exists, "an untagged song is listed under the tag")
        XCTAssertTrue(communion.isSelected, "the picked tag does not read as selected")
        shoot("library-communion")
        try audit(app, page: "Library")
        communion.tap()
        XCTAssertTrue(element(app, "song-grace").waitForExistence(timeout: 5), "taking the tag off did not show every song again")
        app.terminate()

        // Planning: the setlist editor's Add from library offers the same tag and adds the tagged song.
        let planner = launch(route: "lineup-editor", reset: false)
        XCTAssertTrue(planner.staticTexts["Songs · 5"].waitForExistence(timeout: 10), "the setlist editor did not open on this Sunday's five songs")
        planner.buttons["Add from library"].tap()
        let sheetTag = element(planner, "tag-filter-Communion")
        XCTAssertTrue(sheetTag.waitForExistence(timeout: 5), "Add from library offers no Communion tag")
        XCTAssertTrue(element(planner, "add-wayfaring").exists, "an untagged song shows before a tag is picked")
        sheetTag.tap()
        let tagged = element(planner, "add-typed-amazinggrace")
        XCTAssertTrue(tagged.waitForExistence(timeout: 5), "the tagged song is not offered under its tag")
        XCTAssertFalse(element(planner, "add-wayfaring").exists, "an untagged song is offered under the tag")
        shoot("add-from-library-communion")
        try audit(planner, page: "Add from library", sheetBesideChart: true)
        tagged.tap()
        XCTAssertTrue(planner.staticTexts["Songs · 6"].waitForExistence(timeout: 5), "the tagged song was not added to the setlist")
        planner.terminate()
        XCTAssertEqual(findings, [], "the accessibility audit found problems on the pages with tags")
    }
}
