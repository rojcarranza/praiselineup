import XCTest

/// Intent (PLS-923, the captain's words): "kinda confusing that there already existing 5 songs below. the user should be the one selecting
/// the songs he wants. we just help the user navigate the app. let's fix the bug and work flow for the new users navigating the app",
/// answered "Start empty; pick from the Songbook or add your own". With no feature switch (PLS-1074), a new Just me start
/// lists no songs, step one of Getting started picks from the Songbook or adds a song of their own, and the picks fill Keep practising,
/// the Library and the setlist picker. Runs on the iPhone and the iPad Pro 11-inch, whose layout the captain's report came from.
final class FirstSongsUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func launch(state: String? = nil, route: String? = nil, extra: [String] = [], appearance: String = "Light") -> XCUIApplication {
        let app = XCUIApplication()
        let base = ["-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", appearance]
        app.launchArguments = base + extra
        if let state { app.launchArguments += ["-plState", state] }
        if let route { app.launchArguments += ["-plRoute", route] }
        app.launch()
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(name).png"))
    }

    /// Welcome, Just me and Skip, as a new install goes, to Practice.
    private func startJustMe(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 10), "a fresh app opens on Welcome")
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["choice-just-me"].waitForExistence(timeout: 5))
        app.buttons["choice-just-me"].tap()
        XCTAssertTrue(app.buttons["instrument-skip"].waitForExistence(timeout: 5))
        app.buttons["instrument-skip"].tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10), "Just me opens Practice")
    }

    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// A list's "N songs" line, in the app's own words. The app counts the Songbook it carries, so no test types the Songbook's size, and
    /// writes the number with the region's grouping ("1,013" in the US, "1.013" in the Netherlands), so a later list is checked against
    /// these words rather than a number the test writes again.
    private func songsLine(_ line: XCUIElement) -> String? {
        guard line.waitForExistence(timeout: 5), line.label.hasSuffix(" songs") else { return nil }
        return line.label
    }

    /// The number in such a line. The test runner shares the simulator's region with the app, so the system's number reading takes the
    /// grouping the app wrote.
    private func songCount(_ line: String) -> Int? {
        let number = NumberFormatter()
        number.numberStyle = .decimal
        return number.number(from: String(line.dropLast(" songs".count)))?.intValue
    }

    func testANewStartListsNoSongsThenPicksTwoFromTheSongbook() throws {
        let app = launch()
        startJustMe(app)
        XCTAssertEqual(app.staticTexts["guide-count"].label, "0 of 4 done")
        XCTAssertTrue(app.descendants(matching: .any)["guide-chooseSongs"].exists, "step one is Choose your first songs")
        XCTAssertTrue(app.buttons["guide-pick-songbook"].exists && app.buttons["guide-add-own"].exists, "with its two buttons")
        XCTAssertFalse(app.staticTexts["Keep practising"].exists, "no songs are listed")
        XCTAssertFalse(row(app, "A Mighty Fortress Is Our God").exists)
        XCTAssertFalse(app.buttons["guide-starter-songs"].exists, "the guide no longer offers every Songbook song")
        XCTAssertFalse(app.buttons["guide-openSong"].label.contains("Done"), "Open a song is not ticked")
        shoot(app, "1-practice-new")

        app.buttons["build-setlist"].tap()
        XCTAssertTrue(app.buttons["setlist-pick-songbook"].waitForExistence(timeout: 5), "the setlist sheet offers the Songbook")
        XCTAssertFalse(app.buttons["setlist-pick-mighty-fortress"].exists, "and lists no song to pick")
        shoot(app, "2-setlist-no-songs")
        app.buttons["Close"].tap()

        app.buttons["guide-pick-songbook"].tap()
        let songbookLine = try XCTUnwrap(songsLine(app.staticTexts["songbook-picker-count"]), "the picker counts the Songbook")
        XCTAssertGreaterThan(try XCTUnwrap(songCount(songbookLine), songbookLine), 2, "the picker lists the Songbook")
        XCTAssertEqual(app.buttons["songbook-picker-add"].label, "Add songs")
        XCTAssertFalse(app.buttons["songbook-picker-add"].isEnabled, "nothing to add yet")
        app.searchSongbookPicker("fortress")
        app.buttons["songbook-pick-mighty-fortress"].tap()
        app.searchSongbookPicker("praise to the")
        app.buttons["songbook-pick-praise-to-the-lord"].tap()
        XCTAssertEqual(app.buttons["songbook-pick-praise-to-the-lord"].value as? String, "Picked")
        XCTAssertEqual(app.buttons["songbook-picker-add"].label, "Add 2 songs")
        shoot(app, "3-picker")
        app.buttons["songbook-picker-add"].tap()

        XCTAssertTrue(app.staticTexts["Keep practising"].waitForExistence(timeout: 5), "the picks are listed")
        XCTAssertEqual(app.staticTexts["guide-count"].label, "1 of 4 done", "step one ticked itself")
        XCTAssertTrue(row(app, "A Mighty Fortress Is Our God").exists && row(app, "Praise to the Lord, the Almighty").exists)
        XCTAssertFalse(row(app, "All Hail the Power of Jesus' Name").exists, "and no other Songbook song")
        shoot(app, "4-practice-picked")

        app.buttons["build-setlist"].tap()
        XCTAssertTrue(app.buttons["setlist-pick-mighty-fortress"].waitForExistence(timeout: 5), "the setlist picker lists the picks")
        XCTAssertTrue(app.buttons["setlist-pick-praise-to-the-lord"].exists)
        XCTAssertFalse(app.buttons["setlist-pick-all-hail"].exists)
        app.buttons["Close"].tap()

        // The Songbook library lists the whole Songbook, drawing only the rows on screen, and offers Pick songs while its switch is off.
        app.section("Library").tap()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(app.openLibrary("Starter"), "the Songbook did not open")
        XCTAssertTrue(any["library-pick-songbook"].firstMatch.waitForExistence(timeout: 5), "the Songbook offers Pick songs")
        shoot(app, "5-library-songbook")

        // Unticking one in the picker takes it out of every list.
        app.buttons["library-pick-songbook"].tap()
        XCTAssertTrue(app.staticTexts["songbook-picker-count"].waitForExistence(timeout: 5), "the Songbook tab opens the picker")
        app.searchSongbookPicker("praise to the")
        XCTAssertEqual(app.buttons["songbook-pick-praise-to-the-lord"].value as? String, "Picked", "an earlier pick opens ticked")
        app.buttons["songbook-pick-praise-to-the-lord"].tap()
        XCTAssertEqual(app.buttons["songbook-picker-add"].label, "Save")
        app.buttons["songbook-picker-add"].tap()
        app.section("Practice").tap()
        XCTAssertTrue(row(app, "A Mighty Fortress Is Our God").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Praise to the Lord, the Almighty").exists, "the unticked song left Keep practising")
    }

    /// PLS-1190 plan, two-menus: Import a chord sheet and Create a song each open their own rows, one panel at a time, and Paste is the system's button.
    func testTheAddSongSheetOpensOneMenuAtATimeWithPasteAmongTheImportRows() {
        let app = launch()
        startJustMe(app)
        app.buttons["guide-add-own"].tap()
        let importRow = app.buttons["add-song-import"]
        XCTAssertTrue(importRow.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["add-song-files"].exists, "the import rows start folded")
        XCTAssertFalse(app.buttons["add-song-write"].exists, "the create rows start folded")
        importRow.tap()
        XCTAssertTrue(app.buttons["add-song-files"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["add-song-photos"].exists)
        XCTAssertTrue(app.buttons["add-song-paste"].exists || app.otherElements["add-song-paste"].exists, "Paste is on the import rows")
        XCTAssertEqual(importRow.value as? String, "Expanded")
        app.buttons["add-song-create"].tap()
        XCTAssertTrue(app.buttons["add-song-write"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["add-song-combine"].exists)
        XCTAssertFalse(app.buttons["add-song-files"].exists, "opening Create a song folds the import rows")
        XCTAssertEqual(importRow.value as? String, "Collapsed")
    }

    /// PLS-1190 plan, "Paste takes the clipboard: text opens a new editor with the text already read", and model rule 7 (typed work is kept):
    /// a chord sheet copied elsewhere comes in through the sheet's Paste button, is read at once, and Back asks before it is lost.
    func testPasteInTheAddSongSheetOpensANewSongWithTheCopiedSheetReadAndBackAsks() {
        addTeardownBlock { UIPasteboard.general.items = [] }
        UIPasteboard.general.string = "Verse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\n"
        let app = launch()
        startJustMe(app)
        app.buttons["guide-add-own"].tap()
        app.buttons["add-song-import"].tap()
        let paste = app.buttons["add-song-paste"].exists ? app.buttons["add-song-paste"] : app.otherElements["add-song-paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "Add song's Paste is there")
        paste.tap()
        XCTAssertTrue(app.textViews["chart-editor"].waitForExistence(timeout: 10), "Paste opened the editor")
        XCTAssertTrue(app.staticTexts["New song"].exists || app.navigationBars["New song"].exists, "it is a new song")
        XCTAssertEqual(app.descendants(matching: .any)["chart-status"].label, "4 chords read, written above the words", "the copied sheet was read at once")
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.alerts["Discard your changes?"].waitForExistence(timeout: 5), "Back asks before the pasted sheet is lost")
    }

    /// PLS-1190 plan, "Paste takes the clipboard" and "a web address offers Read this page": a page address copied in Safari and brought by the
    /// sheet's Paste opens the editor offering Read this page, which fills the chart from the served saved page.
    func testPasteInTheAddSongSheetBringsAWebAddressThatOffersReadThisPage() throws {
        guard let address = ProcessInfo.processInfo.environment["PL_SHARE_PAGE_URL"] else {
            throw XCTSkip("Run through ios/Tools/with_share_page.sh, which serves the saved chord page.")
        }
        addTeardownBlock { UIPasteboard.general.items = [] }
        UIPasteboard.general.string = address
        let app = launch()
        startJustMe(app)
        pasteFromTheSheet(app)
        XCTAssertTrue(app.textViews["chart-editor"].waitForExistence(timeout: 10), "Paste opened the editor")
        let read = app.descendants(matching: .any)["read-this-page"]
        XCTAssertTrue(read.waitForExistence(timeout: 10), "the pasted address did not offer Read this page")
        read.tap()
        let status = app.descendants(matching: .any)["chart-status"]
        expectation(for: NSPredicate(format: "label CONTAINS 'chords read'"), evaluatedWith: status)
        waitForExpectations(timeout: 60)
        XCTAssertFalse((app.textViews["chart-editor"].value as? String ?? "").contains("http"), "the address stayed in the box")
    }

    /// The sheet's Paste button, on a picture or a PDF copied elsewhere: the app tells them from text by what the clipboard holds and starts an
    /// import (PLS-1190 plan, "a picture or PDF starts an import"), where text would have opened the editor.
    private static let sheetLines = [
        "Amazing Grace", "G       C        G", "Amazing grace, how sweet the sound", "G         Em        D", "That saved a wretch like me",
    ]

    private func drawSheet(in rect: CGRect) {
        let font = UIFont.monospacedSystemFont(ofSize: 28, weight: .regular)
        for (index, line) in Self.sheetLines.enumerated() {
            (line as NSString).draw(at: CGPoint(x: 40, y: 40 + CGFloat(index) * 60), withAttributes: [.font: font, .foregroundColor: UIColor.black])
        }
    }

    private func pasteFromTheSheet(_ app: XCUIApplication) {
        app.buttons["guide-add-own"].tap()
        app.buttons["add-song-import"].tap()
        let paste = app.buttons["add-song-paste"].exists ? app.buttons["add-song-paste"] : app.otherElements["add-song-paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "Add song's Paste is there")
        paste.tap()
    }

    func testPasteInTheAddSongSheetTakesACopiedPictureAndStartsAnImport() {
        addTeardownBlock { UIPasteboard.general.items = [] }
        let bounds = CGRect(x: 0, y: 0, width: 900, height: 420)
        UIPasteboard.general.image = UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            drawSheet(in: bounds)
        }
        let app = launch()
        startJustMe(app)
        pasteFromTheSheet(app)
        XCTAssertFalse(app.textViews["chart-editor"].waitForExistence(timeout: 2), "a picture does not open the editor")
        XCTAssertTrue(
            app.buttons["check-looks-right"].waitForExistence(timeout: 180), "the copied picture opened on the check page, as every picture song does")
    }

    func testPasteInTheAddSongSheetTakesACopiedPDFAndReadsItsText() {
        addTeardownBlock { UIPasteboard.general.items = [] }
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 400)
        let pdf = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            drawSheet(in: bounds)
        }
        UIPasteboard.general.setData(pdf, forPasteboardType: "com.adobe.pdf")
        let app = launch()
        startJustMe(app)
        pasteFromTheSheet(app)
        XCTAssertFalse(app.textViews["chart-editor"].waitForExistence(timeout: 2), "a PDF does not open the editor")
        let song = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Amazing Grace'")).firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 120), "the copied PDF's song is in the import")
    }

    /// The captain's words: "clicking add a song of your own, nothing happen and crashed". Add your own opens Add song, whose first row picks
    /// from the Songbook, and a song written in the one editor is listed first under Keep practising.
    func testAddYourOwnOpensAddSongAndTheSongIsListedFirst() {
        let app = launch()
        startJustMe(app)
        app.buttons["guide-add-own"].tap()
        let songbook = app.buttons["add-song-songbook"]
        let importRow = app.buttons["add-song-import"]
        XCTAssertTrue(songbook.waitForExistence(timeout: 5), "Add song opened, with Pick from the Songbook")
        XCTAssertLessThan(songbook.frame.minY, importRow.frame.minY, "Pick from the Songbook is the first row")
        shoot(app, "6-add-song")
        app.buttons["add-song-create"].tap()
        app.buttons["add-song-write"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Write it opened the editor")
        let copyright = app.textFields["Public domain, or © and the publisher"]
        for _ in 0..<6 where !copyright.isHittable { app.swipeUp() }
        copyright.tap()
        copyright.typeText("Public domain")
        for _ in 0..<6 where !editor.isHittable { app.swipeDown() }
        editor.tap()
        editor.typeText("{title: Zion Morning}\n{lyricist: Roj}\nG       C\nZion morning, sing\n")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 10), "the song's chart opened")
        app.section("Practice").tap()
        XCTAssertTrue(app.staticTexts["Keep practising"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Zion Morning").exists, "the song is listed under Keep practising")
        XCTAssertEqual(app.staticTexts["guide-count"].label, "2 of 4 done", "a song of their own ticks step one, and saving it opened its chart")

        // A Songbook pick made after it is listed under it: own songs come first.
        app.section("Library").tap()
        // On the iPhone the saved song's chart opened inside the Library tab, so the tab shows it again; its back button, labelled
        // Library, leads to the list.
        let back = app.buttons["BackButton"]
        if back.waitForExistence(timeout: 2) { back.tap() }
        app.openLibrary("Starter")
        app.buttons["library-pick-songbook"].tap()
        app.searchSongbookPicker("fortress")
        app.buttons["songbook-pick-mighty-fortress"].tap()
        app.buttons["songbook-picker-add"].tap()
        app.section("Practice").tap()
        let pick = row(app, "A Mighty Fortress Is Our God")
        XCTAssertTrue(pick.waitForExistence(timeout: 5), "the pick is listed under Keep practising")
        XCTAssertLessThan(row(app, "Zion Morning").frame.minY, pick.frame.minY, "the song of their own is listed first")
        shoot(app, "7-practice-own")
    }

    /// A Songbook song's page puts it in the person's lists and takes it out again.
    func testASongbookSongsPageAddsItToMySongs() {
        let app = launch(state: "justMe=1", route: "song-mighty-fortress")
        let button = app.buttons["song-my-songs"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "a Songbook song offers Add to my songs")
        XCTAssertEqual(button.label, "Add to my songs")
        button.tap()
        XCTAssertEqual(button.label, "In my songs")
        shoot(app, "8-song-in-my-songs")
        app.section("Practice").tap()
        XCTAssertTrue(row(app, "A Mighty Fortress Is Our God").waitForExistence(timeout: 5), "the song joined Keep practising")
    }

    /// With Getting started hidden and no songs, Practice shows one No songs yet card with the same two buttons.
    func testHiddenGuideLeavesOneNoSongsCard() {
        let app = launch(state: "justMe=1", route: "sunday")
        XCTAssertTrue(app.buttons["guide-hide"].waitForExistence(timeout: 10))
        app.buttons["guide-hide"].tap()
        XCTAssertTrue(app.buttons["no-songs-pick-songbook"].waitForExistence(timeout: 5), "the card offers the Songbook")
        XCTAssertTrue(app.buttons["no-songs-add-own"].exists, "and a song of their own")
        XCTAssertFalse(app.staticTexts["No songs yet. Tap Add song in the Library, or turn on Songbook in Settings."].exists, "the old line is gone")
        shoot(app, "9-no-songs")
        app.buttons["no-songs-pick-songbook"].tap()
        XCTAssertTrue(app.buttons["songbook-picker-add"].waitForExistence(timeout: 5), "and opens the picker")
    }

    /// A player whose Songbook switch is already on keeps every Songbook song.
    func testAPlayerWithTheSongbookOnKeepsEverySong() throws {
        let app = launch(state: "justMe=1", route: "sunday", extra: ["-showStarterSongs", "1"])
        XCTAssertTrue(app.staticTexts["Keep practising"].waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, "A Mighty Fortress Is Our God").exists)
        app.section("Library").tap()
        XCTAssertTrue(app.openLibrary("Starter"), "the Songbook did not open")
        XCTAssertTrue(app.descendants(matching: .any)["song-mighty-fortress"].firstMatch.waitForExistence(timeout: 5), "the Songbook lists every song")
        XCTAssertFalse(app.buttons["library-pick-songbook"].exists, "and offers no picking, as the switch is on")
    }

    /// The picker and Practice pass the accessibility audit; the picker in Dark at the largest text size keeps its words.
    func testThePickerAndPracticePassTheAudit() throws {
        let app = launch(state: "justMe=1", route: "sunday")
        XCTAssertTrue(app.buttons["guide-pick-songbook"].waitForExistence(timeout: 10))
        // On the iPad the Dynamic Type check reads Practice with one finding that names no element (8 of 10 runs, with step one's title
        // and description as one element or as two), so it cannot be traced to a text; there it is left out, as the iPad leaves checks out
        // of other pages' audits. The iPhone keeps it on the same page, where it passes.
        var practiceTypes: XCUIAccessibilityAuditType = .all.subtracting([.textClipped])
        if UIDevice.current.userInterfaceIdiom == .pad { practiceTypes.subtract(.dynamicType) }
        let practice = try AccessibilityAuditTests.audit(app, route: "first-songs practice", types: practiceTypes)
        XCTAssertTrue(practice.isEmpty, practice.joined(separator: "; "))
        app.buttons["guide-pick-songbook"].tap()
        XCTAssertTrue(app.staticTexts["songbook-picker-count"].waitForExistence(timeout: 10))
        // With all the Songbook listed, the rows past the sheet's bottom edge and under its Add button are on the screen to the audit, which
        // reads them on the pixels that cover them (on the iPad, every row title and writer there, and the button over them); searched down to
        // one song, every row it reads is the one a person sees.
        app.searchSongbookPicker("Mighty Fortress")
        app.typeText("\n")
        XCTAssertTrue(app.buttons["songbook-pick-mighty-fortress"].waitForExistence(timeout: 5))
        app.buttons["songbook-pick-mighty-fortress"].tap()
        // The picker's rows are built as they scroll, as the Library's are, and the Dynamic Type check fires on their words as it does on
        // the Library's rows (AccessibilityAuditTests skips it there); the row's growth at the largest text size below shows they scale.
        // On the iPad the picker is a form sheet with the Practice page dimmed around it: the element check reads that page's texts, which
        // have no element while the sheet is up, and the contrast check fails the Add button's text-on-accent pair, which
        // LightThemeReadabilityTests holds at 4.5:1. The iPad audit of the picker skips those two; the iPhone's, a sheet the height of the screen, keeps them.
        var pickerTypes: XCUIAccessibilityAuditType = .all.subtracting([.textClipped, .dynamicType])
        if UIDevice.current.userInterfaceIdiom == .pad { pickerTypes.subtract([.elementDetection, .contrast]) }
        let picker = try AccessibilityAuditTests.audit(app, route: "songbook picker", types: pickerTypes)
        XCTAssertTrue(picker.isEmpty, picker.joined(separator: "; "))
        let rowHeight = app.buttons["songbook-pick-mighty-fortress"].frame.height
        app.terminate()

        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let large = launch(state: "justMe=1", route: "sunday", extra: largest, appearance: "Dark")
        XCTAssertTrue(large.buttons["guide-pick-songbook"].waitForExistence(timeout: 10))
        shoot(large, "10-practice-largest-dark")
        large.buttons["guide-pick-songbook"].tap()
        XCTAssertTrue(large.staticTexts["songbook-picker-count"].waitForExistence(timeout: 10))
        // At this size only the first rows of the full list are built, so the row is searched for, as above.
        large.searchSongbookPicker("Mighty Fortress")
        large.typeText("\n")
        XCTAssertTrue(large.buttons["songbook-pick-mighty-fortress"].waitForExistence(timeout: 5))
        large.buttons["songbook-pick-mighty-fortress"].tap()
        XCTAssertGreaterThan(large.buttons["songbook-pick-mighty-fortress"].frame.height, rowHeight * 1.5, "a row's words grow with the text size")
        shoot(large, "11-picker-largest-dark")
    }
}
