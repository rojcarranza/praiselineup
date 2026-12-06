import XCTest

/// Intent (PLS-750, the captain's words): "I can see the order of the song for example intro -> verse 1 -> chorus -> verse 2 -> chorus ->
/// bridge. I can also modify the ordering based on the agreement with the team. This would consider as a guide, this can be enabled and
/// disabled feature. The ordering by default based on the song written." The song page shows the order under the title and opens Song
/// order on a tap; someone who may change the chart drags, adds and saves it; a Songbook song's order is read only; the Display switch
/// hides it on every song, stage mode included; the page and the sheet pass the accessibility audit.
final class SongOrderUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    /// A public domain hymn as a band charts it, its sections in the captain's example order. Imported, it is the person's own song, which
    /// they may change for everyone.
    private static let blessedAssurance = """
        {title: Blessed Assurance}
        {lyricist: Fanny Crosby}
        {key: D}
        {tempo: 76}
        {time: 4/4}
        {start_of_intro}
        [D] [G] [D] [A]
        {end_of_intro}
        {start_of_verse: Verse 1}
        [D]Blessed as[G]surance, [D]Jesus is mine
        [D]Oh, what a [E7]foretaste of [A]glory divine
        {end_of_verse}
        {start_of_chorus}
        [D]This is my story, [G]this is my [D]song
        [D]Praising my [A]Saviour all the day [D]long
        {end_of_chorus}
        {start_of_verse: Verse 2}
        [D]Perfect sub[G]mission, [D]perfect delight
        [D]Visions of [E7]rapture now [A]burst on my sight
        {end_of_verse}
        {chorus}
        {start_of_bridge}
        [G] [D] [A] [D]
        {end_of_bridge}
        """

    /// `shown` true starts with the Display switch on, whatever an earlier run left on the simulator; false reads what it left.
    private func launch(route: String, state: String = "", shown: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            [
                "-plRoute", route, "-plResetStore", "-plSilentAudio", "-plSongOrder", "-myPart", "Chords", "-smallestTextSize", "14",
                "-appearance", "Light",
            ] + (shown ? ["-songOrder", "YES"] : []) + extra
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testTheOrderIsChangedByAgreementAndSavedForTheTeam() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.blessedAssurance.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let app = launch(route: "song-cho-blessedassurance", extra: ["-plImport", file.path, "-plImportSave"])

        let strip = app.buttons["song-order"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "the song page shows no song order")
        XCTAssertEqual(strip.label, "Song order: Intro, Verse 1, Chorus, Verse 2, Chorus, Bridge", "the order is not the written one")
        shot(app, "song-order-page")
        strip.tap()

        let source = app.staticTexts["song-order-source"]
        XCTAssertTrue(source.waitForExistence(timeout: 5), "Song order did not open")
        XCTAssertEqual(source.label, "As the song is written")
        let save = app.buttons["song-order-save"]
        XCTAssertFalse(save.isEnabled, "Save is offered before anything changed")
        XCTAssertFalse(app.buttons["song-order-written"].isEnabled, "Back to written order is offered on the written order")
        shot(app, "song-order-sheet")

        // The team agrees to play the Bridge before the last Chorus: press and hold the Bridge, then drag it onto the Chorus above it.
        element(app, "song-order-row-6").press(forDuration: 1.0, thenDragTo: element(app, "song-order-row-5"), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(save.isEnabled, "the drag changed nothing")
        XCTAssertEqual(source.label, "The team's order")
        shot(app, "song-order-dragged")
        save.tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5), "Save did not close Song order")
        XCTAssertEqual(strip.label, "Song order: Intro, Verse 1, Chorus, Verse 2, Bridge, Chorus", "the saved order is not shown")

        // And to end on the Chorus twice: Add a section puts another Chorus last, and the strip shows the two as one tag with its count.
        strip.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.label, "The team's order", "the sheet opened on the written order, not the saved one")
        app.buttons["song-order-add"].tap()
        let chorus = app.buttons["Chorus"]
        XCTAssertTrue(chorus.waitForExistence(timeout: 5), "Add a section does not offer the Chorus")
        XCTAssertFalse(app.buttons["Verse 3"].exists, "Add a section offers a section the chart does not have")
        chorus.tap()
        XCTAssertTrue(element(app, "song-order-row-7").waitForExistence(timeout: 5), "the Chorus was not added")
        XCTAssertTrue(app.buttons["Remove this Chorus"].exists, "a Chorus played three times cannot lose one")
        XCTAssertFalse(app.buttons["Remove this Bridge"].exists, "the only Bridge can be taken out of the order")
        save.tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5))
        XCTAssertEqual(strip.label, "Song order: Intro, Verse 1, Chorus, Verse 2, Bridge, Chorus 2 times")
        shot(app, "song-order-saved")

        // Back to written order undoes the agreement.
        strip.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        app.buttons["song-order-written"].tap()
        XCTAssertEqual(source.label, "As the song is written")
        save.tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5))
        XCTAssertEqual(strip.label, "Song order: Intro, Verse 1, Chorus, Verse 2, Chorus, Bridge")
    }

    // PRE-9 (captain): "an accessibility audit passes on each page": the song page with its order, and Song order as someone who may change it.
    // The page skips the checks AccessibilityAuditTests skips on every song, for the chart's reasons; the sheet runs the whole audit, less the
    // element check on the iPad (below).
    func testTheOrderAndItsSheetPassTheAccessibilityAudit() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.blessedAssurance.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let app = launch(route: "song-cho-blessedassurance", extra: ["-plImport", file.path, "-plImportSave"])
        let strip = app.buttons["song-order"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "the song page shows no song order")
        let page = try AccessibilityAuditTests.audit(app, route: "song-order-page", types: .all.subtracting([.contrast, .dynamicType, .textClipped]))
        XCTAssertTrue(page.isEmpty, page.joined(separator: "; "))

        strip.tap()
        XCTAssertTrue(app.buttons["song-order-save"].waitForExistence(timeout: 5), "Song order did not open")
        // On the iPad Song order is a form sheet with the Library and the chart dimmed around it. The element check reads their texts, which
        // have no element while the sheet is up: it reports four texts with no element over Song order, four over Display too, and none on the
        // page alone (iPad Pro 11-inch, iOS 27). The iPad's audit of the sheet leaves that check out, as FirstSongsUITests does for the
        // Songbook picker; the iPhone's sheet is the height of the screen and keeps it.
        var sheetTypes: XCUIAccessibilityAuditType = .all
        if UIDevice.current.userInterfaceIdiom == .pad { sheetTypes.subtract(.elementDetection) }
        let sheet = try AccessibilityAuditTests.audit(app, route: "song-order-sheet", types: sheetTypes)
        XCTAssertTrue(sheet.isEmpty, sheet.joined(separator: "; "))
    }

    func testASongbookSongsOrderIsReadOnly() {
        let app = launch(route: "song-well")
        let strip = app.buttons["song-order"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "the song page shows no song order")
        XCTAssertEqual(strip.label, "Song order: Verse 1, Chorus, Verse 3, Chorus")
        strip.tap()
        let why = app.staticTexts["song-order-why"]
        XCTAssertTrue(why.waitForExistence(timeout: 5), "Song order did not say why it cannot be changed")
        XCTAssertEqual(why.label, "Songbook songs keep the order they are written in.")
        XCTAssertFalse(app.buttons["song-order-save"].exists, "a Songbook song's order can be saved")
        XCTAssertFalse(app.buttons["song-order-add"].exists, "a Songbook song's order can be added to")
        shot(app, "song-order-read-only")
    }

    func testTheDisplaySwitchHidesTheOrderOnEverySong() {
        let app = launch(route: "song-well", state: "sheet=display")
        let toggle = app.switches["Song order"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "Display has no Song order switch")
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["It Is Well with My Soul"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["song-order"].exists, "the song order still shows after it was turned off")

        // The switch is kept on the device for every song: stage mode leaves the order out too.
        let stage = launch(route: "stage", state: "offline=1,stageSong=4", shown: false)
        XCTAssertTrue(stage.staticTexts["It Is Well with My Soul"].waitForExistence(timeout: 15), "stage mode did not open on It Is Well")
        XCTAssertFalse(element(stage, "song-order").exists, "stage mode shows the song order that was turned off")

        // Turned on again, the order is back.
        let again = launch(route: "song-well", state: "sheet=display", shown: false)
        let off = again.switches["Song order"]
        XCTAssertTrue(off.waitForExistence(timeout: 15))
        XCTAssertEqual(off.value as? String, "0", "the switch was not kept off")
        off.tap()
        again.buttons["Close"].tap()
        XCTAssertTrue(again.buttons["song-order"].waitForExistence(timeout: 5), "the song order did not come back")
    }

    func testStageModeShowsTheOrderAboveTheChart() throws {
        let app = launch(route: "stage", state: "offline=1,stageSong=4")
        let strip = element(app, "song-order")
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "stage mode shows no song order")
        XCTAssertEqual(strip.label, "Song order: Verse 1, Chorus, Verse 3, Chorus")
        let title = app.staticTexts.matching(NSPredicate(format: "label == %@", "It Is Well with My Soul")).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertLessThan(try XCTUnwrap(title, "the song's title is not on screen").frame.maxY, strip.frame.minY, "the order is not under the title")
        shot(app, "song-order-stage")
    }
}
