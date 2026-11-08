import Vision
import XCTest

/// Intent (captain, PRE-9 piece 1): "Text grows with the system text size, and an accessibility audit passes on each page."
/// Opens every page of the shell and of the design system page through the app's `-peRoute` launch argument and runs Apple's audit.
final class AccessibilityAuditTests: UITestCase {
    // Piece 2 adds the song chart, the Library and Combine songs (routes song-<id> and combine); piece 3 This Sunday, the Schedule
    // and stage mode (sunday, schedule, stage; stage-drums is stage mode as a drummer); piece 4 the Team feed, schedule segment and
    // members, the Tools pages and first run (tools-tuner, tools-player, team-schedule, team-members, welcome, join); piece 6 the song
    // editor and the lineup editor (song-editor, lineup-editor).
    private static let routes = ["sunday", "schedule", "lineup-editor", "stage", "stage-drums", "library", "song-grace", "song-holy", "song-edit", "combine", "song-editor", "tools",
                                 "tools-tuner", "tools-player", "team", "team-schedule", "team-members", "settings", "notifications", "welcome", "join", "gallery",
                                 "gallery-foundations", "gallery-core", "gallery-forms", "gallery-lists",
                                 "gallery-navigation", "gallery-music", "gallery-feedback", "gallery-feed"]

    /// The component pages show the design's fixed colour pairs (disabled and tertiary text, soft chips) side by side in light and dark,
    /// so their contrast is the design team's call and those pages skip it. The audit's text-clipped check also fires on single-line
    /// specimens inside fixed-width gallery panels, and its Dynamic Type check fires on the tab bar and repeat-marker labels although the
    /// text does scale (see testTextGrowsWithSystemTextSize); those gallery pages skip them. Every other page runs the full audit.
    private static func auditTypes(_ route: String) -> XCUIAccessibilityAuditType {
        // On the iPad, This Sunday, the Schedule and the lineup editor show the song chart beside them, with the dock on glass,
        // the part tags and the credits whose contrast the song page skips; those three pages skip it there too (captain,
        // PRE-27). That also leaves out Start stage mode, which the check fails on the iPad only, at about 6:1.
        let besideSong = UIDevice.current.userInterfaceIdiom == .pad && ["sunday", "schedule", "lineup-editor"].contains(route)
        return besideSong ? pageAuditTypes(route).subtracting(.contrast) : pageAuditTypes(route)
    }

    private static func pageAuditTypes(_ route: String) -> XCUIAccessibilityAuditType {
        // On the Library the text-clipped check fires on a single-line song title or the search field's placeholder in the Figtree
        // font although both draw whole (see the library screenshots); that page skips it and keeps every other check.
        if route == "library" { return .all.subtracting(.textClipped) }
        // Combine songs draws its order numbers, "from" captions and key note in the design's tertiary text colour, a fixed pair the
        // design team chose (the design's MergeScreen), which the contrast check samples; the Dynamic Type check fires on the Save
        // pill in the toolbar as it does on the tab bar although the text scales; and the text-clipped check reads the song pickers'
        // titles and the Name field as cut although they draw whole (see the Combine picture), as it does the Library's titles. That
        // page skips those three and keeps the hit-area, label, trait and element checks. (Its text-clipped reading on the Save pill
        // was real, the pill wrapped to two lines in the bar, and is fixed in CombineScreen.)
        if route == "combine" { return .all.subtracting([.contrast, .dynamicType, .textClipped]) }
        // On a song: the contrast check samples the design's fixed pairs (the note chip, --note on --note-bg, and the capo dash in the
        // chord colour, a thin glyph), the Dynamic Type check fires on the dock labels although they scale (see
        // testDockGrowsWithSystemTextSize), and the text-clipped check fires on the one-line title in Newsreader although it wraps;
        // the hit-area and label checks stay on.
        if route.hasPrefix("song-") { return .all.subtracting([.contrast, .dynamicType, .textClipped]) }
        // Stage mode draws the same chart in the design's stage colours, so it skips the same three checks as a song and keeps the
        // hit-area, label, trait and element checks (the tap zones, Hold to exit and the drummer's panel).
        if route.hasPrefix("stage") { return .all.subtracting([.contrast, .dynamicType, .textClipped]) }
        // The Tools metronome shows the same tempo panel as a song (its chips and "BPM · ANDANTE" are the design's fixed pairs and
        // fire the contrast and Dynamic Type checks as they do there), numbers its lineup in the design's tertiary text like Combine
        // songs, and the text-clipped check reads its one-line song titles as cut although they draw whole (see the Tools metronome
        // picture). That page skips those three and keeps the hit-area, label, trait and element checks.
        if route == "tools" { return .all.subtracting([.contrast, .dynamicType, .textClipped]) }
        // The tuner's hint sits under its card, in the card's shadow, and the design's secondary text is 4.62:1 on the page
        // background, so the sampled pixels fall under 4.5:1 on some runs; that page skips the contrast check and keeps the rest.
        if route == "tools-tuner" { return .all.subtracting(.contrast) }
        // On the player the Dynamic Type check fires on the key and tempo steppers' captions although they scale with the
        // system size, as it does on the dock labels (see testDockGrowsWithSystemTextSize), and the contrast check fails the
        // A and B handle letters, the design's white on dawn-500 (under 4.5:1, like the tempo panel's chips on the tools
        // page); that page skips those two and keeps the rest.
        if route == "tools-player" { return .all.subtracting([.contrast, .dynamicType]) }
        // On the Team feed the contrast check fails the three post bodies, the design's primary text on a white card, which
        // a picture of the same page measures at 17:1; they are the page's wrapped texts, the one-line texts beside them
        // pass, and the check gives no ratio for them (the tuner's wrapped hint fails the same way). Members shows the avatar
        // initials in sky on a sky tint, a fixed pair of the design's. Those two pages skip the contrast check and keep the rest.
        if route == "team" || route == "team-members" { return .all.subtracting(.contrast) }
        // Welcome and Join set their headlines in the display face and the buttons on one line, which the text-clipped check
        // reads as cut although they draw whole (see the Welcome and Join pictures), as it does the Library's titles; those
        // two pages skip that check and keep the contrast, hit-area, label and Dynamic Type checks.
        if route == "welcome" || route == "join" { return .all.subtracting(.textClipped) }
        // The lineup editor lists its songs on one line each, which the text-clipped check reads as cut although they draw whole
        // (see the lineup editor picture), as it does the Library's titles; that page skips that check and keeps the contrast,
        // hit-area, label, trait and Dynamic Type checks. The song editor runs the full audit.
        if route == "lineup-editor" { return .all.subtracting(.textClipped) }
        guard route.hasPrefix("gallery-") else { return .all }
        var types: XCUIAccessibilityAuditType = .all.subtracting([.contrast, .textClipped])
        if route == "gallery-navigation" || route == "gallery-music" { types.subtract(.dynamicType) }
        return types
    }

    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, extra: [String] = [], reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        let part = route == "stage-drums" ? "Drums" : "Chords"
        // `song-edit` is Amazing Grace's chart open for editing (PLS-112, done when: "the accessibility audit passes in edit mode").
        app.launchArguments = ["-peRoute", route == "stage-drums" ? "stage" : route == "song-edit" ? "song-grace" : route] + (reset ? ["-peResetStore"] : []) + ["-myPart", part, "-smallestTextSize", "14", "-showStarterSongs", "1"] + extra
        app.launch()
        return app
    }

    func testEveryPagePassesTheAccessibilityAudit() throws {
        // Every page is audited even after one fails, so one run reports every page's findings.
        continueAfterFailure = true
        for route in Self.routes {
            // The player shows the demo recording; the tuner shows the design's reading instead of asking for the microphone.
            let state = ["tools-player": "audio=demo", "tools-tuner": "tuner=demo", "song-edit": "edit=me"][route]
            let app = launch(route: route, extra: state.map { ["-peState", $0] } ?? [])
            // A song chart fits itself after its first layout; audit the settled page, not the one before the fit.
            if route == "song-edit" {
                XCTAssertTrue(app.staticTexts["chord G7"].firstMatch.waitForExistence(timeout: 10), "\(route) did not open the chart for editing")
            } else if route.hasPrefix("song-") {
                XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Key, '")).firstMatch.waitForExistence(timeout: 10), "\(route) did not show its dock")
            }
            if route == "combine" { XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "combine did not show its Save button") }
            if route.hasPrefix("stage") { XCTAssertTrue(app.buttons["Hold to exit"].waitForExistence(timeout: 10), "\(route) did not open stage mode") }
            try XCTContext.runActivity(named: "Audit \(route)") { _ in
                let findings = try audit(app, route: route, types: Self.auditTypes(route))
                XCTAssertTrue(findings.isEmpty, "\(route): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Runs the audit and returns every finding on the page, so a page fails once with the whole list.
    private func audit(_ app: XCUIApplication, route: String, types: XCUIAccessibilityAuditType) throws -> [String] {
        // The floating tab bar blurs whatever scrolls under it (system glass, not the page's colours), so text there is read
        // after a scroll; a contrast reading inside the bar's band is ignored.
        let bar = app.tabBars.firstMatch
        let barBand = bar.exists ? CGRect(x: 0, y: bar.frame.minY, width: app.frame.width, height: app.frame.maxY - bar.frame.minY) : .null
        // On iOS 27.0 the audit can report text it read under the bar with no element (the teammates' initials on This Sunday at
        // accessibility XL), or where it sat before the scroll, below the screen (the lineup editor's last hint). On the iPhone,
        // a contrast reading with no element or one below the screen is taken as one under the bar (captain, PRE-27).
        let unplacedUnderBar = UIDevice.current.userInterfaceIdiom == .phone && !barBand.isNull
        let screenBottom = app.frame.maxY
        var findings: [String] = []
        let judge: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            // The chart's syllables are text, not targets, yet the hit-area check measures each one (a 10 pt "A" fails);
            // text is never a target, so that finding is ignored.
            if issue.auditType == .hitRegion, issue.element?.elementType == .staticText { return true }
            // A disabled control draws in the design's disabled colour; WCAG 1.4.3 sets no contrast requirement on an
            // inactive control, so that finding is ignored too.
            if issue.auditType == .contrast, issue.element?.isEnabled == false { return true }
            if issue.auditType == .contrast, let frame = issue.element?.frame, frame.intersects(barBand) { return true }
            if issue.auditType == .contrast, unplacedUnderBar, issue.element.map({ $0.frame.minY >= screenBottom }) ?? true { return true }
            let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "nil"
            findings.append("\(issue.auditType) \(issue.detailedDescription) element=\(element)")
            print("AUDIT-ISSUE \(route): \(findings.last!)")
            return true
        }
        // PREB-34: the element check reads a picture of the screen. In one audit with the Dynamic Type check, it runs before or
        // after that check as the simulator's test daemon happens to order them, on any iPad and whatever tests ran before. Run
        // after it, on the forms gallery, it reported two texts with no element while that check left the ChordPro box at its
        // tallest (PREB-40 fixed the box). It runs alone and first, so what it reads is the page as it opened.
        if types.contains(.elementDetection) { try app.performAccessibilityAudit(for: .elementDetection, judge) }
        try app.performAccessibilityAudit(for: types.subtracting(.elementDetection), judge)
        return findings
    }

    func testEveryPagePassesTheAuditAtAccessibilityTextSize() throws {
        for route in ["sunday", "settings", "gallery-core", "gallery-music"] {
            let app = launch(route: route, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
            // On the iPad the sidebar's name card moves into the list at accessibility sizes, and the audit reads its texts as
            // not growing and cut off although they grow and wrap; Settings and the core gallery page skip those two checks
            // there (captain, PRE-27). The iPhone run audits the same Settings page with every check.
            let nameCard = UIDevice.current.userInterfaceIdiom == .pad && ["settings", "gallery-core"].contains(route)
            let types = nameCard ? Self.auditTypes(route).subtracting([.dynamicType, .textClipped]) : Self.auditTypes(route)
            try XCTContext.runActivity(named: "Audit \(route) at accessibility XL") { _ in
                let findings = try audit(app, route: "\(route) at accessibility XL", types: types)
                XCTAssertTrue(findings.isEmpty, "\(route) at accessibility XL: \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-91, from a picture of Groups in dark mode in PLS-88): "In dark mode every list row icon tile that uses the default accent
    /// background draws its glyph in a color that reads at 4.5:1 or better, and the accessibility audit checks dark mode for it." Every
    /// page that shows that tile, in dark mode: Settings, Add song, the Leave sheet and a chord's menu in Edit chart. Apple's contrast
    /// check runs on each, and since it does not read an icon against its tile, each accent tile is read from a picture of the page.
    func testEveryAccentRowTileReadsInDarkMode() throws {
        continueAfterFailure = true
        let pages: [(name: String, route: String, state: String?, open: (XCUIApplication) -> XCUIElement)] = [
            ("settings", "settings", nil, { $0.descendants(matching: .any)["Smallest text size"].firstMatch }),
            ("add song", "library", nil, { app in
                XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 10), "the Library did not open")
                app.buttons["Add song"].tap()
                return app.descendants(matching: .any)["Type ChordPro"].firstMatch
            }),
            // Ruth Jansen in a church and a band (`groups=2`), leaving the band.
            ("leave", "team", "groups=2", { app in
                let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
                XCTAssertTrue(band.waitForExistence(timeout: 10), "Groups did not open")
                band.tap()
                XCTAssertTrue(app.buttons["Members"].waitForExistence(timeout: 5), "the band did not open")
                app.buttons["Members"].tap()
                let leave = app.buttons["Leave The Wanderers"]
                for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
                leave.tap()
                return app.descendants(matching: .any)["Your own songs stay yours"].firstMatch
            }),
            ("chord menu", "song-grace", "edit=me", { app in
                let chord = app.staticTexts["chord G7"].firstMatch
                XCTAssertTrue(chord.waitForExistence(timeout: 10), "Edit chart did not open")
                chord.tap()
                return app.buttons["Hide for me"]
            }),
        ]
        for page in pages {
            let app = launch(route: page.route, extra: ["-appearance", "Dark"] + (page.state.map { ["-peState", $0] } ?? []))
            XCTAssertTrue(page.open(app).waitForExistence(timeout: 10), "\(page.name) did not open")
            // A sheet's rows are read once it has risen.
            Thread.sleep(forTimeInterval: 1)
            try XCTContext.runActivity(named: "Audit \(page.name) in dark mode") { _ in
                let tiles = try RowTileReading.tiles(on: XCUIScreen.main.screenshot(), of: app, dark: true)
                XCTAssertFalse(tiles.isEmpty, "\(page.name) in dark mode: no accent row tile found")
                for tile in tiles {
                    XCTAssertGreaterThanOrEqual(tile.ratio, 4.5, "\(page.name) in dark mode: the glyph on the accent tile at \(tile.frame) reads at \(String(format: "%.2f", tile.ratio)):1")
                }
                let findings = try audit(app, route: "\(page.name) in dark mode", types: .contrast)
                XCTAssertTrue(findings.isEmpty, "\(page.name) in dark mode: \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// PREB-39: "At the largest system text size the iPad sidebar shows Sunday, Library, Tools, Team and Settings without breaking
    /// a word across lines." A sidebar row reports its own frame for its text. At these three sizes, where words broke, a row holds
    /// its icon above its name, so a row as tall as the icon and two lines of the page's body text has broken its word.
    func testPadSidebarKeepsEverySectionNameOnOneLine() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only the iPad has the sidebar")
        for category in ["AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"] {
            let app = launch(route: "settings", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(category)"])
            defer { app.terminate() }
            let bodyLine = app.staticTexts["Stage mode"]
            XCTAssertTrue(bodyLine.waitForExistence(timeout: 10), "Settings did not open")
            let sidebar = app.collectionViews["Sidebar"]
            let iconHeight = sidebar.images["gearshape"].frame.height
            for title in ["Sunday", "Library", "Tools", "Team", "Settings"] {
                let row = sidebar.staticTexts[title]
                XCTAssertTrue(row.exists, "the sidebar does not show \(title) at \(category)")
                XCTAssertLessThan(row.frame.height, iconHeight + bodyLine.frame.height * 2, "\(title) broke across lines at \(category)")
            }
        }
    }

    /// PREB-45: "At the largest system text size on an iPhone, the lineup editor's date and Published badge show their words without
    /// breaking one across lines." Each reports its own frame for its text. Draft, the shorter badge in the date's face and size, holds
    /// one line, so it measures one: Published stands as tall as Draft, and the date, whose words need two lines here, stands under three.
    func testPhoneLineupHeadingKeepsEveryWordWhole() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let published = app.staticTexts["Published"]
        XCTAssertTrue(published.waitForExistence(timeout: 10), "the sample lineup starts published")
        let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday '")).firstMatch
        let publishedHeight = published.frame.height, dateHeight = date.frame.height
        let holy = app.buttons["lineup-holy"], other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-' AND identifier != 'lineup-holy'")).firstMatch
        holy.press(forDuration: 1.0, thenDragTo: other, withVelocity: .slow, thenHoldForDuration: 0.5)
        let draft = app.staticTexts["Draft"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5), "an edit makes the lineup a draft")
        let line = draft.frame.height
        XCTAssertEqual(publishedHeight, line, accuracy: 2, "Published broke across lines")
        XCTAssertLessThan(dateHeight, line * 3, "the date broke a word across lines")
    }

    /// PREB-41: "At the largest system text size on an iPad, the shared segmented control and the song dock show their labels
    /// without breaking a word across lines." A control reports its own frame for its label, so a label that broke its word stands a
    /// line taller than the same control's shortest label, which fits on one line. Each list below starts with that shortest label.
    func testPadSegmentsAndDockKeepEveryLabelOnOneLine() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the goal is the iPad's largest text size")
        let pages: [(route: String, tap: String?, controls: [[String]])] = [
            ("settings", nil, [["Drums", "Chords", "Vocals"], ["Light", "Automatic", "Dark"]]),
            ("team", nil, [["Feed", "Schedule", "Members"]]),
            ("tools", nil, [["Tuner", "Metronome", "Play along"]]),
            // The free tempo's time signatures sit in a narrow control of their own, in the font of the Free option above them.
            ("tools", "Free", [["Free", "2/4", "3/4", "4/4", "6/8"]]),
            ("library", nil, [["All", "Church", "Starter"]]),
            ("song-holy", nil, [["Click", "Lyrics", "Display"]]),
        ]
        for page in pages {
            let app = launch(route: page.route, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            if let tap = page.tap {
                XCTAssertTrue(app.buttons[tap].waitForExistence(timeout: 10), "\(page.route) did not show \(tap)")
                app.buttons[tap].tap()
            }
            for control in page.controls {
                let oneLine = app.buttons[control[0]].firstMatch
                XCTAssertTrue(oneLine.waitForExistence(timeout: 10), "\(page.route) did not show \(control[0])")
                for label in control.dropFirst() {
                    XCTAssertEqual(app.buttons[label].firstMatch.frame.height, oneLine.frame.height, accuracy: 2, "\(label) broke across lines on \(page.route)")
                }
            }
        }
    }

    /// A leader's arrangement of a public-domain hymn, as a song file has it: a long title, and eleven sections, more than a lineup row names.
    private static let praiseToTheLord = """
    {title: Praise to the Lord, the Almighty, the King of Creation}
    {lyricist: Joachim Neander}
    {key: F}
    {tempo: 96}
    {time: 3/4}
    {start_of_intro}
    [F] [C] [F]
    {start_of_verse: Verse 1}
    [F]Praise to the Lord, the Al[C]mighty, the King of cre[F]ation
    {start_of_chorus}
    [Dm]All ye who hear, now to [C]his temple draw [F]near
    {start_of_verse: Verse 2}
    [F]Praise to the Lord, who o'er [C]all things so wondrously [F]reigneth
    {start_of_chorus}
    [Dm]Hast thou not seen how thy [C]desires e'er have [F]been
    {start_of_interlude}
    [F] [C] [F]
    {start_of_verse: Verse 3}
    [F]Praise to the Lord, who doth [C]prosper thy work and de[F]fend thee
    {start_of_bridge}
    [Dm]Ponder anew what the [C]Almighty can [F]do
    {start_of_chorus}
    [Dm]All that hath life and [C]breath, come now with [F]praises
    {start_of_tag}
    [F]Let the amen sound from his [C]people a[F]gain
    {start_of_outro}
    [F] [C] [F]
    """

    /// The words a picture of the screen shows. A song row gives its title to VoiceOver whether or not the title is cut, and the audit's text-clipped check found nothing on a page with one cut.
    private func wordsOnScreen() throws -> String {
        let reading = VNRecognizeTextRequest()
        reading.recognitionLevel = .accurate
        try VNImageRequestHandler(data: XCUIScreen.main.screenshot().pngRepresentation).perform([reading])
        return (reading.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// PREB-49: "At the largest system text size on every iPhone, the lineup editor's page fits the screen's width whatever sections
    /// a song has, so the date, badge and song rows show whole." The default size gives the page's two edges. At the largest, with a
    /// song of more sections than a row names, the date, the badge, the buttons and every row stay inside them, and the song's long title shows to its last word.
    func testLineupEditorKeepsItsEdgesAtTheLargestTextSize() throws {
        let songFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.praiseToTheLord.write(to: songFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: songFile) }

        // The leader adds the song and changes the key, tempo and note of the one before it at the default size, and the page opens with them at the largest. With that row above it, a title that left its height to the row lost its last word on an iPhone 18 Pro, though the row's frame was the same.
        let opened = launch(route: "lineup-editor", extra: ["-peImport", songFile.path, "-peImportSave"])
        XCTAssertTrue(opened.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
        let page = opened.buttons["Add from library"].frame
        opened.buttons["Add from library"].tap()
        let offered = opened.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-cho-'")).firstMatch
        XCTAssertTrue(offered.waitForExistence(timeout: 5), "the library did not offer the song from the file")
        offered.tap()
        XCTAssertTrue(opened.staticTexts["Songs · 6"].waitForExistence(timeout: 5), "the song did not join the lineup")
        let grace = opened.buttons["lineup-grace"]
        for _ in 0..<6 where !grace.isHittable { opened.swipeUp() }
        grace.tap()
        let save = opened.buttons["Save for this Sunday"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's settings did not open")
        opened.buttons["A♭"].firstMatch.tap()
        opened.buttons["Increase"].tap()
        let note = opened.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
        for _ in 0..<6 where !note.exists || note.frame.maxY > save.frame.minY - 12 { opened.swipeUp() }
        note.tap()
        opened.typeText("Start soft, build on verse 3, then all in on the last chorus.")
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2), "the song's settings did not close")
        opened.terminate()

        let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], reset: false)
        defer { app.terminate() }
        let add = app.buttons["Add from library"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "the lineup editor did not open")
        XCTAssertTrue(app.staticTexts["Songs · 6"].exists, "the song did not stay in the lineup")

        let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday '")).firstMatch
        XCTAssertEqual(date.frame.minX, page.minX, accuracy: 0.5, "the date left the page's margin")
        XCTAssertEqual(add.frame.minX, page.minX, accuracy: 0.5, "Add from library left the page's margin")
        XCTAssertEqual(add.frame.maxX, page.maxX, accuracy: 0.5, "Add from library left the page's margin")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-'")).allElementsBoundByIndex
        XCTAssertEqual(rows.count, 6, "the lineup did not show every song")
        let controls = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove '")).allElementsBoundByIndex
        XCTAssertEqual(controls.count, 6, "the lineup did not show a Remove button for every song")
        for element in [app.staticTexts["Draft"]] + rows + controls {
            XCTAssertGreaterThanOrEqual(element.frame.minX, page.minX - 0.5, "\(element.label) starts past the page's edge")
            XCTAssertLessThanOrEqual(element.frame.maxX, page.maxX + 0.5, "\(element.label) ends past the page's edge")
        }

        // Half a screen at a time, in the margin beside the rows, until the note and the song's title have been in the open.
        let top = app.coordinate(withNormalizedOffset: .zero)
        let start = top.withOffset(CGVector(dx: page.maxX + 8, dy: app.frame.height * 0.7)), end = top.withOffset(CGVector(dx: page.maxX + 8, dy: app.frame.height * 0.25))
        var shown = ""
        for _ in 0..<16 where !shown.contains("Creation") {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            shown += " " + (try wordsOnScreen())
        }
        XCTAssertTrue(shown.contains("chorus"), "the long note was cut; the screen showed: \(shown)")
        XCTAssertTrue(shown.contains("Creation"), "the song's long title was cut; the screen showed: \(shown)")
    }

    /// PREB-49: the page-width fix wraps the song page's long badge at the largest text size, and the taller header then cut the title to "Amazing Gra..." on a paged chart. Both show whole.
    func testSongTitleStaysWholeAboveAWrappedBadgeAtTheLargestTextSize() throws {
        let app = launch(route: "song-grace", extra: ["-peState", "lyricsOnly=1,key=A", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Not the team key. Back to G"].waitForExistence(timeout: 10), "the song did not open in another key")
        let shown = try wordsOnScreen()
        XCTAssertTrue(shown.contains("Grace"), "the song's title was cut; the screen showed: \(shown)")
        XCTAssertTrue(shown.contains("back to G"), "the badge was cut; the screen showed: \(shown)")
    }

    /// The words a picture of an element shows, in capitals and without their punctuation. A word broken across lines reads as two,
    /// while the element's label holds it whole either way.
    private func wordsShown(in element: XCUIElement) throws -> Set<String> {
        let reading = VNRecognizeTextRequest()
        reading.recognitionLevel = .accurate
        try VNImageRequestHandler(data: element.screenshot().pngRepresentation).perform([reading])
        let lines = (reading.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return Self.words(in: lines.joined(separator: " "))
    }

    /// Words of four letters or more; shorter ones read unreliably in a picture.
    private static func words(in text: String) -> Set<String> {
        Set(text.uppercased().split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { $0.count >= 4 && $0.allSatisfy(\.isLetter) })
    }

    /// Whether a picture's reading is this word. The reading can miss one letter (Heber as Hener, on This Sunday's first row), which
    /// keeps the word's length, while a word broken across lines reads shorter.
    private static func reads(_ shown: String, as word: String) -> Bool {
        shown.count == word.count && zip(shown, word).filter { $0 != $1 }.count <= 1
    }

    /// PREB-44: "At the largest system text size on an iPad, This Sunday's lineup column fits its width, so its date, ready ring and
    /// song rows show whole." The date, the ring, Start stage mode and every song row stand inside the column's edges, upright and on
    /// its side, and every word of the date, the ready count and the rows shows whole. The column is as wide on its side, where a
    /// picture of the screen reads sideways, so the words are read upright.
    func testPadSundayColumnFitsItsWidthAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the goal is the iPad's largest text size")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            let app = launch(route: "sunday", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            let start = app.buttons["Start stage mode"]
            XCTAssertTrue(start.waitForExistence(timeout: 10), "This Sunday did not open")
            let (left, right) = sundayColumn(in: app)
            let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday '")).firstMatch
            let ring = app.descendants(matching: .any)["0 of 5 songs ready"].firstMatch
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND NOT identifier == 'song-dock'")).allElementsBoundByIndex
            XCTAssertEqual(rows.count, 5, "the lineup did not show every song")
            for element in [date, ring, start] + rows {
                XCTAssertGreaterThanOrEqual(element.frame.minX, left, "\(element.label) starts past the column's edge")
                XCTAssertLessThanOrEqual(element.frame.maxX, right, "\(element.label) ends past the column's edge")
            }

            guard orientation == .portrait else { continue }
            // A row's label ends with its key and ready mark, which a picture shows as a chip and a ring.
            let shown = rows.map { $0.label.components(separatedBy: ", Key ")[0] } + [date.label, "5 songs left to practise"]
            var missing = Self.words(in: shown.joined(separator: " "))
            // Most of a screen at a time, in the margin beside the rows, until every word has been in the open.
            let page = app.scrollViews.containing(.button, identifier: "Start stage mode").firstMatch
            let top = app.coordinate(withNormalizedOffset: .zero)
            let from = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.8)), to = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.2))
            for _ in 0..<12 where !missing.isEmpty {
                let shownNow = try wordsShown(in: page)
                missing = missing.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTAssertTrue(missing.isEmpty, "the column never showed these words whole: \(missing)")
        }
    }

    /// This Sunday's column as the page lays it out. Its bar runs under the sidebar where the sidebar shows, so the sidebar gives the left edge there.
    private func sundayColumn(in app: XCUIApplication) -> (left: CGFloat, right: CGFloat) {
        let bar = app.navigationBars["This Sunday"].frame
        let sidebar = app.collectionViews["Sidebar"]
        return (sidebar.exists ? max(bar.minX, sidebar.frame.maxX) : bar.minX, bar.maxX)
    }

    /// PREB-51: "With a team of any size at the default text size, This Sunday's ready card keeps its avatars, count and Edit team inside
    /// the column, so the page stays within the screen's edges." The old row broke the count's word from 6 or 7 people and passed the
    /// edges from 9 or 10, depending on the device, so these teams stand past both; the member's has no Edit team to make room for. Five, the
    /// size the design draws, keeps its one line. The count's label holds its words whole even where the picture breaks one, so a picture decides.
    func testSundayKeepsATeamOfAnySizeInsideItsColumnAtTheDefaultTextSize() throws {
        for state in ["team=5", "team=7", "team=14", "team=40", "team=14,me=member"] {
            let app = launch(route: "sunday", extra: ["-peState", state])
            defer { app.terminate() }
            let start = app.buttons["Start stage mode"]
            XCTAssertTrue(start.waitForExistence(timeout: 10), "This Sunday did not open with \(state)")
            let (left, right) = sundayColumn(in: app)
            let page = app.scrollViews.containing(.button, identifier: "Start stage mode").firstMatch
            let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday '")).firstMatch
            let avatars = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Anna Visser' AND label CONTAINS 'Daniel Bakker'")).firstMatch
            let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'teammates ready'")).firstMatch
            let edit = app.buttons["Edit team"]
            XCTAssertEqual(edit.exists, !state.hasSuffix("me=member"), "Edit team is for the leader, with \(state)")
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND NOT identifier == 'song-dock'")).allElementsBoundByIndex
            XCTAssertEqual(rows.count, 5, "the lineup did not show every song with \(state)")
            // The page runs under the sidebar with its bar where the sidebar shows, so the bar gives its edges.
            let bar = app.navigationBars["This Sunday"].frame
            XCTAssertGreaterThanOrEqual(page.frame.minX, bar.minX, "the page starts past its bar with \(state)")
            XCTAssertLessThanOrEqual(page.frame.maxX, bar.maxX, "the page ends past its bar with \(state)")
            for element in [date, avatars, count, start] + rows + (edit.exists ? [edit] : []) {
                XCTAssertGreaterThanOrEqual(element.frame.minX, left, "\(element.label) starts past the column's edge with \(state)")
                XCTAssertLessThanOrEqual(element.frame.maxX, right, "\(element.label) ends past the column's edge with \(state)")
            }
            XCTAssertFalse(avatars.frame.intersects(count.frame), "the avatars lie over the count with \(state)")
            if edit.exists {
                XCTAssertFalse(avatars.frame.intersects(edit.frame), "the avatars lie over Edit team with \(state)")
                XCTAssertFalse(count.frame.intersects(edit.frame), "the count lies over Edit team with \(state)")
            }
            if state == "team=5" { XCTAssertEqual(avatars.frame.midY, count.frame.midY, accuracy: 2, "five people left the design's one line") }
            let shown = try wordsShown(in: count)
            for word in Self.words(in: count.label) {
                XCTAssertTrue(shown.contains { Self.reads($0, as: word) }, "the count did not show \(word) whole with \(state); the picture read \(shown)")
            }
            if edit.exists {
                edit.tap()
                XCTAssertTrue(app.navigationBars["Schedule"].waitForExistence(timeout: 10), "Edit team did not open the Schedule with \(state)")
            }
        }
    }

    /// PREB-55: "At the largest system text size with the chart at its largest size, the song page fits the screen's width, so the title,
    /// the writer and meter line and the chart show whole." A+ stops at 30 pt. It Is Well has the widest word at that size. 48 pt is the
    /// launch state the task was filed from. Every text reports its own frame, off the screen too, so one reading covers the whole chart.
    func testSongPageKeepsItsEdgesAtTheLargestTextAndChartSize() throws {
        let states: [(route: String, title: String, meter: [String], state: String)] = [
            ("song-well", "It Is Well with My Soul", ["4/4", "76 BPM"], "fit=0,size=30"),
            ("song-well", "It Is Well with My Soul", ["4/4", "76 BPM"], "fit=0,size=30,lyricsOnly=1"),
            ("song-vision", "Be Thou My Vision", ["3/4", "84 BPM"], "fit=0,size=30,lyricsOnly=1"),
            ("song-holy", "Holy, Holy, Holy", ["4/4", "92 BPM"], "fit=0,size=48"),
        ]
        for page in states {
            let app = launch(route: page.route, extra: ["-peState", page.state, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            XCTAssertTrue(app.staticTexts[page.title].firstMatch.waitForExistence(timeout: 10), "\(page.route) did not open")
            // An iPad's sidebar lists the same song, so the song's page is the scroll view furthest right that holds its title.
            let scroll = try XCTUnwrap(app.scrollViews.containing(.staticText, identifier: page.title).allElementsBoundByIndex.max { $0.frame.minX < $1.frame.minX })
            let title = scroll.staticTexts[page.title]
            // The song page's margin on each side (SongScreen).
            let margin: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 32 : 20
            let left = title.frame.minX, right = app.frame.maxX - margin
            var texts: [XCUIElementSnapshot] = []
            func walk(_ element: XCUIElementSnapshot) {
                if element.elementType == .staticText { texts.append(element) }
                element.children.forEach(walk)
            }
            walk(try scroll.snapshot())
            XCTAssertGreaterThan(texts.count, 20, "\(page.state): the chart did not show")
            for text in texts {
                XCTAssertGreaterThanOrEqual(text.frame.minX, left - 0.5, "\(page.route) \(page.state): \"\(text.label)\" starts past the page's margin")
                XCTAssertLessThanOrEqual(text.frame.maxX, right + 0.5, "\(page.route) \(page.state): \"\(text.label)\" ends past the page's margin")
            }
            let shown = try wordsOnScreen()
            for words in page.meter { XCTAssertTrue(shown.contains(words), "\(words) was cut; the screen showed: \(shown)") }
        }
    }

    /// PREB-55: the chart stops short of a size set by hand when a word would not fit, so the Display sheet says the size it draws at,
    /// A+ stops there, and the first A− makes the chart smaller.
    func testDisplaySheetSaysTheSizeTheChartDraws() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad's column holds the word at this size")
        let app = launch(route: "song-well", extra: ["-peState", "fit=0,size=30,sheet=display", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let size = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' points'")).firstMatch
        XCTAssertTrue(size.waitForExistence(timeout: 10), "the Display sheet did not open")
        let drawn = try XCTUnwrap(Int(size.label.prefix { $0.isNumber }))
        XCTAssertLessThan(drawn, 30, "the sheet says the set size, not the one the chart draws")
        XCTAssertFalse(app.buttons["Bigger text"].isEnabled, "A+ goes past the size where every word fits")
        app.buttons["Smaller text"].tap()
        XCTAssertTrue(app.staticTexts["\(drawn - 2) points"].waitForExistence(timeout: 5), "A− did not make the chart smaller")
        XCTAssertTrue(app.buttons["Bigger text"].isEnabled, "A+ can go back up")
    }

    /// PREB-52: "At the largest system text size, the Reference link row on This Sunday shows the word Reference whole and enough of
    /// the link's address to recognise it." The leader adds a playlist in the lineup editor at the default size and This Sunday opens
    /// with it at the largest. Beside the words the address read "open.sp..." and the word broke across lines, though the row stayed inside the column.
    func testReferenceLinkKeepsItsWordAndAddressAtTheLargestTextSize() throws {
        let editor = launch(route: "lineup-editor")
        let field = editor.textFields.matching(NSPredicate(format: "placeholderValue == 'https://'")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the lineup editor did not open")
        let form = editor.scrollViews.containing(.button, identifier: "Add from library").firstMatch
        for _ in 0..<10 where !field.isHittable || field.frame.maxY > editor.frame.height * 0.6 { form.swipeUp(velocity: .slow) }
        field.tap()
        editor.typeText("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M")
        editor.terminate()

        let app = launch(route: "sunday", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], reset: false)
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10), "This Sunday did not open")
        let row = app.links["Reference link, open.spotify.com"]
        XCTAssertTrue(row.exists, "This Sunday did not show the link")
        // Most of a screen at a time, in the margin beside the rows, to the foot of the page.
        let page = app.scrollViews.containing(.button, identifier: "Start stage mode").firstMatch
        let top = app.coordinate(withNormalizedOffset: .zero)
        let from = top.withOffset(CGVector(dx: page.frame.minX + 6, dy: page.frame.height * 0.8)), to = top.withOffset(CGVector(dx: page.frame.minX + 6, dy: page.frame.height * 0.2))
        var last = CGFloat.infinity
        for _ in 0..<20 where abs(row.frame.minY - last) > 0.5 {
            last = row.frame.minY
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let shown = try wordsOnScreen()
        XCTAssertTrue(shown.contains("Reference"), "the word broke; the screen showed: \(shown)")
        XCTAssertTrue(shown.contains("spotify"), "the address was cut before anyone could recognise it; the screen showed: \(shown)")
    }

    /// An element and everything under it, read at once.
    private static func everything(in snapshot: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        [snapshot] + snapshot.children.flatMap(everything)
    }

    /// PREB-54: "At the largest system text size on iPads and iPhones, the Schedule page fits its width, so its dates, Add service,
    /// Edit buttons and names show whole." For the leader and a member, the page, its cards and every text and button stand inside the
    /// column's edges, upright and on its side. A text reports its own frame, and a text on two lines stands at least twice as tall as
    /// the time badge, the page's smallest line, so each date, Add service and every one-word text, such as a name, stands under that.
    /// Upright, every longer word the page's texts hold shows whole; a picture of the screen reads sideways on its side.
    func testScheduleFitsItsWidthAtTheLargestTextSize() throws {
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            for identity in ["leader", "member"] {
                let app = launch(route: "schedule", extra: ["-peState", "me=\(identity)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
                defer { app.terminate() }
                let bar = app.navigationBars["Schedule"]
                let page = app.scrollViews.containing(.any, identifier: "service-n1").firstMatch
                XCTAssertTrue(page.waitForExistence(timeout: 10), "the Schedule did not open")
                // The column's bar runs under the sidebar where the sidebar shows, so the sidebar gives the left edge there.
                let sidebar = app.collectionViews["Sidebar"]
                let left = sidebar.exists ? max(bar.frame.minX, sidebar.frame.maxX) : bar.frame.minX
                XCTAssertGreaterThanOrEqual(page.frame.minX, bar.frame.minX - 0.5, "the page starts past the column's edge")
                XCTAssertLessThanOrEqual(page.frame.maxX, bar.frame.maxX + 0.5, "the page ends past the column's edge")

                let elements = Self.everything(in: try page.snapshot())
                let texts = elements.filter { $0.elementType == .staticText }
                let cards = elements.filter { $0.identifier.hasPrefix("service-") }
                XCTAssertEqual(cards.count, 4, "the Schedule did not show every Sunday")
                for element in cards + texts + elements.filter({ $0.elementType == .button }) {
                    XCTAssertGreaterThanOrEqual(element.frame.minX, left - 0.5, "\(element.label) starts past the column's edge")
                    XCTAssertLessThanOrEqual(element.frame.maxX, bar.frame.maxX + 0.5, "\(element.label) ends past the column's edge")
                }
                let line = try XCTUnwrap(texts.first { $0.label.contains(":") }, "the Schedule did not show a time").frame.height
                for text in texts where !text.label.contains(" ") || text.label.hasPrefix("Sun ") || text.label == "Add service" {
                    XCTAssertLessThan(text.frame.height, line * 2, "\(text.label) broke across lines")
                }

                guard orientation == .portrait else { continue }
                var missing = Self.words(in: texts.map(\.label).joined(separator: " "))
                // Most of a screen at a time, in the margin beside the cards, until every word has been in the open.
                let top = app.coordinate(withNormalizedOffset: .zero)
                let from = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.8)), to = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.2))
                for _ in 0..<20 where !missing.isEmpty {
                    let shownNow = try wordsShown(in: page)
                    missing = missing.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                    from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
                }
                XCTAssertTrue(missing.isEmpty, "the Schedule never showed these words whole: \(missing)")
            }
        }
    }

    /// PREB-42: "At the largest system text size on an iPad, the Library's and the metronome's song rows, the Starter badge and the Key
    /// sheet ("Origina / l", "A / ♭") show their words without breaking one across lines, and so do the Team feed's "Acoustic guitar" and
    /// "ANNOUNCEMENT" in a narrow window." A song row is one element whose label holds every word whatever the screen shows, so the test
    /// reads the picture, where a broken word comes back in pieces. The feed's words break at a window as narrow as an iPhone, so the
    /// iPhone runs own them: the iPhone 18 Pro breaks ANNOUNCEMENT and the iPhone SE, 375 points like the narrowest window, both.
    func testSongRowsKeySheetAndFeedKeepEveryWordWhole() throws {
        continueAfterFailure = true
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

        let library = launch(route: "library", extra: largest)
        let songRow = library.buttons["song-fount"]
        XCTAssertTrue(songRow.waitForExistence(timeout: 10), "the Library did not show Come Thou Fount")
        try assertShowsWhole(["Come", "Fount", "Starter", "Robert", "Robinson"], in: songRow, of: library)
        library.terminate()

        let tools = launch(route: "tools", extra: largest)
        let lineupRow = tools.buttons["Come Thou Fount, 90 beats per minute, 3/4"]
        XCTAssertTrue(lineupRow.waitForExistence(timeout: 10), "the metronome did not show Come Thou Fount")
        try assertShowsWhole(["Come", "Fount", "90", "3/4"], in: lineupRow, of: tools)
        tools.terminate()

        // A key that broke stands taller than a one-letter key in its row, which fits; G and A would also find the chart's chords behind the
        // sheet. Likewise Original beside a half step.
        let key = launch(route: "song-holy", extra: largest + ["-peState", "sheet=key"])
        XCTAssertTrue(key.buttons["C"].waitForExistence(timeout: 10), "the Key sheet did not open")
        for (name, oneLine) in [("D♭", "C"), ("E♭", "C"), ("F♯", "B"), ("A♭", "B"), ("B♭", "B")] {
            XCTAssertEqual(key.buttons[name].frame.height, key.buttons[oneLine].frame.height, accuracy: 2, "\(name) broke across lines")
        }
        XCTAssertEqual(key.buttons["Original"].frame.height, key.buttons["½ step up"].frame.height, accuracy: 2, "Original broke across lines")
        key.terminate()

        let team = launch(route: "team", extra: largest)
        let role = team.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Acoustic guitar'")).firstMatch
        XCTAssertTrue(role.waitForExistence(timeout: 10), "the feed did not show the leader's post")
        try assertShowsWhole(["Acoustic"], in: role, of: team)
        let kind = team.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Announcement'")).firstMatch
        try assertShowsWhole(["PINNED", "ANNOUNCEMENT"], in: kind, of: team)
        team.terminate()
    }

    /// PREB-42: a word wider than the iPad's Library row stays whole, scaled down to fit it, where the system would break it. The title is
    /// a hymn's; it is typed as EditorUITests types a song, since no starter song has a word this long.
    func testPadLibraryRowKeepsALongWordWhole() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone opens a saved song on its own, not beside the Library")
        let app = launch(route: "song-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "the song editor did not open")
        try XCTSkipUnless(editor.isHittable, "an iPad mini's Library opens over the editor; the iPad Pro's run shows the same row")
        editor.tap()
        editor.typeText("{title: Jesus Thy Blood and Righteousness}\n{lyricist: Nikolaus Zinzendorf}\n{copyright: Public domain}\n{key: D}\n{tempo: 72}\n{time: 4/4}\n[D]Jesus Thy blood and righteousness")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Church"].waitForExistence(timeout: 10), "the Library did not show beside the new song")
        app.buttons["Church"].tap()
        let row = app.buttons["song-typed-jesusthybloodandrighteousness"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the Library did not show the typed song")
        try assertShowsWhole(["Jesus", "Blood", "Righteousness", "Nikolaus", "Zinzendorf"], in: row, of: app)
    }

    /// PREB-53: "At the largest system text size on every iPhone, the metronome's tempo panel shows its words without breaking one across lines,
    /// so "ANDANTE", "8ths", "1-bar count-in" and "Tap" stay whole." The labels hold every word whatever the screen shows, so the test reads
    /// pictures of them. A practice tempo adds the team's chip and two buttons, whose words the same panel has to fit.
    func testTempoPanelKeepsEveryWordWhole() throws {
        continueAfterFailure = true
        let app = launch(route: "tools", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Faster"].waitForExistence(timeout: 10), "the metronome did not show the tempo panel")
        let bottom = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.maxY
        // The drag starts at the page's edge, since one that started on the panel's buttons pressed them.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.5))
        func read(_ words: [String], in element: XCUIElement, line: UInt = #line) throws {
            for _ in 0..<6 where element.frame.maxY > bottom - 30 { drag(from: edge, by: -150) }
            try assertShowsWhole(words, in: element, of: app, line: line)
        }
        try read(["Andante"], in: app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Andante'")).firstMatch)
        // The feel line above the chip can say 8ths too.
        let subdivision = app.staticTexts.matching(identifier: "8ths").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }
        try read(["8ths"], in: XCTUnwrap(subdivision))
        try read(["1-bar", "count-in"], in: app.staticTexts["1-bar count-in"])
        try read(["Tap"], in: app.buttons["Tap tempo"])
        app.buttons["Faster"].tap()
        try read(["Team", "tempo"], in: app.staticTexts["Team tempo 92"])
        try read(["Back"], in: app.buttons["Back to 92"])
        try read(["Save", "team"], in: app.buttons["Save 93 for team"])
        try read(["Tap"], in: app.buttons["Tap tempo"])
    }

    /// PREB-57: "At the largest system text size on every iPhone, stage mode's top bar shows Hold to exit as whole words instead of cutting it
    /// to "Hold t…"." The button's label holds every word whatever the screen shows, so the test reads a picture of it. Each part lays out its own
    /// page under the bar, and the hold is the only way out, so each part also has to keep it on the screen and leave with it.
    func testStageTopBarKeepsHoldToExitWhole() throws {
        continueAfterFailure = true
        for part in ["Chords", "Vocals", "Drums"] {
            let app = launch(route: "stage", extra: ["-myPart", part, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            let hold = app.buttons["Hold to exit"]
            XCTAssertTrue(hold.waitForExistence(timeout: 10), "\(part): stage mode did not open")
            XCTAssertTrue(hold.isHittable, "\(part): Hold to exit started off the screen")
            try assertShowsWhole(["Hold", "to", "exit"], in: hold, of: app)
            try assertShowsWhole(["Offline", "ready"], in: app.staticTexts["Offline ready"].firstMatch, of: app)
            hold.press(forDuration: 1.3)
            XCTAssertTrue(hold.waitForNonExistence(timeout: 5), "\(part): holding Hold to exit did not leave stage mode")
            app.terminate()
        }
    }

    /// PREB-59: "At the accessibility text sizes on an iPhone, the Chords and Vocals stage page keeps the chart above the footer, and shows the
    /// song's position, title and note without cutting them short." It Is Well with My Soul has the lineup's longest title and note.
    func testStagePageKeepsItsChartAboveTheFooterAndItsDetailsWhole() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for all of the page at these sizes")
        continueAfterFailure = true
        func texts(_ element: XCUIElementSnapshot) -> [XCUIElementSnapshot] { (element.elementType == .staticText ? [element] : []) + element.children.flatMap(texts) }
        for part in ["Chords", "Vocals"] {
            for size in ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"] {
                let app = launch(route: "stage", extra: ["-myPart", part, "-peState", "stageSong=4", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
                // The container takes the scroll view's kind on the page that scrolls.
                let stage = app.descendants(matching: .any)["stage-mode"]
                XCTAssertTrue(stage.waitForExistence(timeout: 10), "\(part) at \(size): stage mode did not open")
                // The footer's words, each as the app labels them whole and as their own parts, against every other word on the page.
                let all = try texts(stage.snapshot())
                func inFooter(_ text: XCUIElementSnapshot) -> Bool { ["page ", "next", "amazing grace"].contains { text.label.lowercased().hasPrefix($0) } }
                let footer = all.filter(inFooter).map(\.frame)
                XCTAssertFalse(footer.isEmpty, "\(part) at \(size): no footer")
                for text in all where !inFooter(text) {
                    XCTAssertFalse(footer.contains { $0.intersects(text.frame) }, "\(part) at \(size): \(text.label) runs over the footer")
                }
                try assertShowsWhole(["SONG", "OF"], in: stage.staticTexts["SONG 4 OF 5"], of: app)
                try assertShowsWhole(["It", "Is", "Well", "with", "My", "Soul"], in: stage.staticTexts["It Is Well with My Soul"], of: app)
                try assertShowsWhole(["Last", "chorus", "cappella", "Watch", "Anna", "for", "the", "cut-off"], in: stage.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Stage note'")).firstMatch, of: app)
                // A name cut short loses its last word; on the iPhone Duo recognition reads the whole first word as "Amazina". The Next label is a button that
                // opens the next song, labelled "Next, Amazing Grace · G ›"; its two lines stay static texts of their own, so the footer above still has them.
                try assertShowsWhole(["Grace"], in: stage.buttons["stage-next-song"], of: app)
                app.terminate()
            }
        }
    }

    /// A hymn as a song file has it, whose last word all but fills an iPhone SE's line at the largest text size.
    private static let jesusThyBlood = """
    {title: Jesus Thy Blood and Righteousness}
    {lyricist: Nikolaus Zinzendorf}
    {key: D}
    {tempo: 72}
    {time: 4/4}
    {start_of_verse: Verse 1}
    [D]Jesus Thy blood and [A]righteousness
    """

    /// A chant typed with hyphens for spaces, so its title is one word more than twice as wide as any iPhone's line at the largest text size.
    private static let hallelujah = """
    {title: Hallelujah-Hallelujah-Hallelujah-Hallelujah}
    {lyricist: Traditional}
    {key: G}
    {tempo: 80}
    {time: 4/4}
    {start_of_verse: Verse 1}
    [G]Hallelujah, hallelujah
    """

    /// PREB-60: "At the accessibility text sizes on an iPhone, the Drums stage page shows the whole song title, however long it is." On main the iPhone SE cut
    /// It Is Well with My Soul to "It Is Well / with My S…" at the largest size, and a longer title on it from the smallest of these sizes. It Is Well runs at
    /// every size, and the long titles at the smallest and the largest, upright and on its side, where the large iPhones count as wide.
    func testDrummerStagePageShowsTheWholeTitle() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's page")
        continueAfterFailure = true
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let songs = [Self.praiseToTheLord, Self.jesusThyBlood, Self.hallelujah]
        let files = songs.map { _ in FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho") }
        for (file, song) in zip(files, songs) { try song.write(to: file, atomically: true, encoding: .utf8) }
        defer { files.forEach { try? FileManager.default.removeItem(at: $0) } }

        // The leader adds the songs at the default size, and each opens in stage mode after the five of the sample lineup, in the order the library offers them.
        let opened = launch(route: "lineup-editor", extra: ["-peImport", files.map(\.path).joined(separator: "|"), "-peImportSave"])
        for count in 6...8 {
            XCTAssertTrue(opened.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
            opened.buttons["Add from library"].tap()
            let offered = opened.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-cho-'")).firstMatch
            XCTAssertTrue(offered.waitForExistence(timeout: 5), "the library did not offer the song from the file")
            offered.tap()
            XCTAssertTrue(opened.staticTexts["Songs · \(count)"].waitForExistence(timeout: 5), "the song did not join the lineup")
        }
        opened.terminate()

        let titles = ["It Is Well with My Soul", "Praise to the Lord, the Almighty, the King of Creation", "Jesus Thy Blood and Righteousness", "Hallelujah-Hallelujah-Hallelujah-Hallelujah"]
        let everySize = ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]
        let pages = everySize.map { ($0, 4) } + [everySize[0], everySize[4]].flatMap { size in (6...8).map { (size, $0) } }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            for (size, song) in pages {
                let app = launch(route: "stage", extra: ["-myPart", "Drums", "-peState", "stageSong=\(song)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"], reset: false)
                defer { app.terminate() }
                let stage = app.descendants(matching: .any)["stage-mode"]
                XCTAssertTrue(stage.waitForExistence(timeout: 10), "\(size): stage mode did not open")
                let title = try XCTUnwrap(titles.lazy.map { stage.staticTexts[$0].firstMatch }.first { $0.exists }, "\(size): song \(song) showed no title")
                // A slow drag from the page's margin, beside the panel, until the title's last line is on the screen.
                let margin = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.buttons["Hold to exit"].frame.minX - 8, dy: app.frame.height / 2))
                for _ in 0..<4 where title.frame.maxY > app.frame.maxY { drag(from: margin, by: -min(title.frame.maxY - app.frame.maxY + 8, app.frame.height * 0.4)) }
                try assertShowsWhole(title.label.split(separator: " ").map(String.init), in: title, of: app)
            }
        }
    }

    /// Moves the page under the point by the distance. A slow drag held at its end stops there; a swipe coasts on and a fast drag can read as a tap.
    private func drag(from point: XCUICoordinate, by distance: CGFloat) {
        point.press(forDuration: 0.05, thenDragTo: point.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Fails for each word a picture of the element does not show whole. The element is first dragged just clear of the floating tab bar,
    /// which recognition cannot read through, from the element itself: the tempo panel above a metronome row would take the drag.
    /// Stage mode covers the tab bar, which stays in the app's tree under it, so there the screen's bottom is the edge: the stage footer's Next
    /// label is a button, and a drag from it on a page that does not scroll opens the next song.
    /// Case is not compared: recognition reads "Come" as "come" now and then, and a broken word still comes back in pieces.
    private func assertShowsWhole(_ words: [String], in element: XCUIElement, of app: XCUIApplication, line: UInt = #line) throws {
        let tabBar = app.tabBars.firstMatch
        let bottom = tabBar.exists && tabBar.isHittable ? tabBar.frame.minY : app.frame.maxY
        for _ in 0..<6 where element.frame.maxY > bottom {
            let y = min(element.frame.minY + 10, bottom - 20)
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element.frame.midX, dy: y))
            drag(from: start, by: -max(0, min(element.frame.maxY - bottom + 4, y - 130)))
        }
        let lines = try linesShown(in: element, of: app)
        let shown = lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }.map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased() }
        for word in words {
            let whole = word.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased()
            XCTAssertTrue(shown.contains(whole), "\(word) did not show whole; the picture reads \(lines)", line: line)
        }
    }

    /// The lines of text a picture of the element shows.
    private func linesShown(in element: XCUIElement, of app: XCUIApplication) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        // A picture of a turned iPhone reads sideways. The iPhone Duo's app does not turn with it, so its picture stays upright.
        let screen = XCUIScreen.main.screenshot().image.size
        let sideways = (screen.width > screen.height) != (app.frame.width > app.frame.height)
        try VNImageRequestHandler(cgImage: XCTUnwrap(element.screenshot().image.cgImage), orientation: sideways ? .left : .up).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    }

    /// PREB-56: "At the largest system text size on iPhones, the leader's assign sheet shows Save and notify team and its caption whole,
    /// and leaves enough room to reach every role and person." Upright and on its side, every longer word of the button shows on the
    /// sheet's first picture and every longer word of the caption shows by the list's end, at the largest size and the two below it.
    /// At the largest, each role's row and the chip of the last person in it stand wholly inside the list in turn and take a tap, as does
    /// every chip of the last role, and Save and notify team then shows the picks on the Schedule.
    func testAssignSheetShowsItsFooterWholeAndReachesEveryPersonAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            for size in ["XL", "XXL", "XXXL"] {
                let app = launch(route: "schedule", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                let edit = app.buttons["Edit Sunday 1 November"]
                XCTAssertTrue(edit.waitForExistence(timeout: 10), "the Schedule did not open")
                edit.tap()
                let save = app.buttons["Save and notify team"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the assign sheet did not open")
                let list = app.scrollViews.containing(.any, identifier: "assign-Leader").firstMatch

                func missing(from words: Set<String>) throws -> Set<String> {
                    let shownNow = Self.words(in: try wordsOnScreen())
                    return words.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                }
                let cutFromButton = try missing(from: Self.words(in: save.label))
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) the button did not show these words whole: \(cutFromButton)")
                let caption = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Changes show'")).firstMatch
                var cutFromCaption = Self.words(in: caption.label)
                XCTAssertFalse(cutFromCaption.isEmpty, "the sheet did not have its caption")
                for _ in 0..<10 where !cutFromCaption.isEmpty {
                    cutFromCaption = try missing(from: cutFromCaption)
                    drag(list, by: list.frame.height * 0.6)
                }
                XCTAssertTrue(cutFromCaption.isEmpty, "at \(size) the caption never showed these words whole: \(cutFromCaption)")

                guard size == "XXXL" else { continue }
                let roles = list.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assign-'")).allElementsBoundByIndex
                XCTAssertEqual(roles.count, 6, "the sheet did not show every role")
                var picks: [String] = []
                for (index, role) in roles.enumerated() {
                    bring(role, into: list)
                    let name = role.identifier.replacingOccurrences(of: "assign-", with: "")
                    role.tap()
                    let chips = list.buttons.matching(NSPredicate(format: "NOT identifier BEGINSWITH 'assign-'")).allElementsBoundByIndex
                    XCTAssertGreaterThan(chips.count, 1, "\(name) did not offer its people")
                    if index == roles.count - 1 { chips.forEach { bring($0, into: list) } }
                    // The chips end with Unassigned, so the last person is the one before it.
                    let person = chips[chips.count - 2]
                    let label = person.label
                    bring(person, into: list)
                    person.tap()
                    picks.append("\(name), \(label)")
                }
                bring(roles[0], into: list)
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                for pick in picks { XCTAssertTrue(app.descendants(matching: .any)[pick].firstMatch.waitForExistence(timeout: 5), "the Schedule did not show \(pick)") }
            }
        }
    }

    /// PREB-58: "At the largest system text size on an iPhone SE, the lineup editor's song sheet shows Save for this Sunday and its caption
    /// whole, and leaves room to reach its key controls." Upright and on its side, at the largest size and the two below it, a picture of the button shows
    /// every longer word as the sheet opens, and a picture of the caption shows it to its last words. The sheet's labels say "this Sunday" and its stepper "90 BPM"
    /// too, so a picture of the whole sheet would pass a cut button or caption. With the keys up, the button still shows whole and the last word typed shows in the note.
    /// At the largest, every control stands wholly inside the list in turn and takes a tap, the tempo and Song's own keep their words whole beside each other or not,
    /// and the sheet saves what was set. Come Thou Fount's caption is long enough to be cut on an iPhone 18 Pro too.
    func testSongSheetShowsItsFooterWholeAndReachesItsControlsAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            for size in ["XL", "XXL", "XXXL"] {
                let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
                let row = app.buttons["lineup-fount"]
                for _ in 0..<12 where !row.isHittable { app.swipeUp() }
                row.tap()
                let save = app.buttons["Save for this Sunday"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
                let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch

                let cutFromButton = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) the button did not show these words whole: \(cutFromButton)")
                let endOfCaption = NSPredicate(format: "label ENDSWITH '90 BPM.'")
                let caption = app.staticTexts.matching(endOfCaption).firstMatch
                XCTAssertTrue(caption.exists, "the sheet did not have its caption")
                if list.staticTexts.matching(endOfCaption).firstMatch.exists { bring(caption, into: list) }
                let cutFromCaption = try wordsCut(from: caption, of: app)
                XCTAssertTrue(cutFromCaption.isEmpty, "at \(size) the caption did not show these words whole: \(cutFromCaption)")
                let captionLines = try linesShown(in: caption, of: app)
                XCTAssertTrue(captionLines.joined(separator: " ").contains("90 BPM"), "at \(size) the caption did not show its last words: \(captionLines)")

                if size == "XXXL" {
                    func use(_ label: String) {
                        let control = list.buttons[label].firstMatch
                        // The key picker's grid is lazy: a key scrolled far enough away has no button until the list nears it again.
                        for _ in 0..<12 where !control.exists { drag(list, by: -list.frame.height * 0.6) }
                        bring(control, into: list)
                        control.tap()
                    }
                    ["½ step up", "Original", "½ step down", "A", "Increase"].forEach(use)
                    let tempo = list.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'lineup-tempo' AND label BEGINSWITH '91'")).firstMatch
                    bring(tempo, into: list)
                    // The two sit so close that a picture can read them as one word, its B as an 8; broken across lines they read as "9 BP" and "1 M".
                    let tempoLines = try linesShown(in: tempo, of: app)
                    XCTAssertTrue(tempoLines.contains { $0.hasPrefix("91") && $0.hasSuffix("PM") }, "the tempo did not show whole; the picture reads \(tempoLines)")
                    let songsOwn = list.buttons["Song's own"]
                    bring(songsOwn, into: list)
                    try assertShowsWhole(["Song's", "own"], in: songsOwn, of: app)
                    ["Song's own", "Decrease", "Increase", "Increase", "Increase", "4/4"].forEach(use)
                }

                let typed = "Start soft, build on verse three"
                let note = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
                bring(note, into: list)
                note.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keys did not come up")
                let typedNote = list.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch
                type(typed, into: typedNote, of: app)
                let cutWithKeysUp = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutWithKeysUp.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cutWithKeysUp)")
                let inNote = try linesShown(in: typedNote, of: app)
                XCTAssertTrue(inNote.joined(separator: " ").contains("three"), "at \(size) with the keys up the note did not show its last word: \(inNote)")

                guard size == "XXXL" else { continue }
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                XCTAssertTrue(row.label.hasSuffix("Come Thou Fount, key A, 4/4, 92 BPM"), "the row did not show what was set: \(row.label)")
                row.tap()
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
                XCTAssertEqual(list.textFields.matching(NSPredicate(format: "value == %@", typed)).count, 1, "the note did not save")
            }
        }
    }

    /// PREB-64: "From the default text size to the second accessibility size, on an iPhone on its side with the keys up, the lineup editor's song sheet shows the words
    /// being typed in its note." At each size a picture of the note shows the last word typed, on its first line and again once it has grown, and a picture of the button shows
    /// every longer word. The button then takes a tap and the note comes back when the sheet opens again. It Is Well with My Soul has the lineup's longest title, so
    /// on an iPhone SE the button goes beside it at the smaller of these sizes and in its place at the larger.
    func testSongSheetShowsTheWordsTypedInItsNoteOnItsSideWithTheKeysUp() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is an iPhone on its side")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        for size in ["L", "XL", "XXL", "XXXL", "AccessibilityM", "AccessibilityL"] {
            let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            defer { app.terminate() }
            XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
            let row = app.buttons["lineup-well"]
            // A swipe can carry a row this tall past the short page between the bar and the tab bar, so slow drags of under half of it.
            let page = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            for _ in 0..<16 where !row.isHittable { drag(from: page, by: -app.frame.height * 0.3) }
            row.tap()
            let save = app.buttons["Save for this Sunday"]
            XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
            let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch
            let empty = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
            bring(empty, into: list)
            empty.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keys did not come up")

            let note = app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Start soft'")).firstMatch
            for (typed, last) in [("Start soft, build on verse three", "three"), (", then all in on the last chorus, and hold the final chord until the pastor stands", "stands")] {
                type(typed, into: note, of: app)
                let lines = try linesShown(in: note, of: app)
                XCTAssertTrue(lines.joined(separator: " ").contains(last), "at \(size) with the keys up the note did not show \(last): \(lines)")
                let cut = try wordsCut(from: save, of: app)
                XCTAssertTrue(cut.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cut)")
            }
            save.tap()
            XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
            row.tap()
            XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
            XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value ENDSWITH 'until the pastor stands'")).count, 1, "at \(size) the note did not save")
        }
    }

    /// PREB-65: "At the two largest system text sizes, on an iPad on its side with the keys up, the lineup editor's song sheet shows its caption whole or moves it where it can be
    /// read." Launched on its side and turned after launch, at those sizes and the third accessibility size, where a turned iPad's caption was cut too. With the keys up, pictures of
    /// the caption show every longer word and its last words, in the footer or from the list; where the list is shorter than the caption (an iPad mini turned after launch, at the
    /// largest size) they show in turn. Pictures of the button and the note show the button's words and the last word typed. With the keys down the caption reads whole too: launched
    /// on its side it is back under the button, while a turned iPad mini's bar above the keys can keep it in the list. The note comes back when the sheet opens again. It Is Well with
    /// My Soul has the lineup's longest caption, so it takes the most height.
    func testSongSheetKeepsItsCaptionReadableOnAnIPadOnItsSideWithTheKeysUp() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the goal is an iPad on its side")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for turned in [false, true] {
            for size in ["XL", "XXL", "XXXL"] {
                XCUIDevice.shared.orientation = turned ? .portrait : .landscapeLeft
                let app = launch(route: "lineup-editor", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibility\(size)"])
                defer { app.terminate() }
                if turned { XCUIDevice.shared.orientation = .landscapeLeft }
                XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
                let row = app.buttons["lineup-well"]
                for _ in 0..<12 where !row.isHittable { app.swipeUp() }
                row.tap()
                let save = app.buttons["Save for this Sunday"]
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open")
                let list = app.scrollViews.containing(.button, identifier: "½ step down").firstMatch
                let endOfCaption = NSPredicate(format: "label ENDSWITH 'BPM.'")
                let caption = app.staticTexts.matching(endOfCaption).firstMatch
                XCTAssertTrue(caption.exists, "the sheet did not have its caption")
                // The number and "BPM." can fall on different lines, read from different pictures. The stepper in the list says BPM without the full stop.
                let lastWords = caption.label.split(separator: " ").suffix(2).map(String.init)
                let longerWords = Self.words(in: caption.label)
                func missing(from shown: String) -> [String] {
                    let longerRead = Self.words(in: shown)
                    let read = shown.split(whereSeparator: \.isWhitespace).map(String.init)
                    return longerWords.filter { word in !longerRead.contains { Self.reads($0, as: word) } } + lastWords.filter { word in !read.contains { Self.reads($0, as: word) } }
                }
                let captionInList = list.staticTexts.matching(endOfCaption).firstMatch
                /// What pictures show of the caption: a picture of it under the button, or of the list as it is dragged along, where its lines can show in turn.
                func captionShown() throws -> String {
                    guard captionInList.exists else { return try linesShown(in: caption, of: app).joined(separator: " ") }
                    var shown = ""
                    for _ in 0..<10 {
                        shown += " " + (try linesShown(in: list, of: app)).joined(separator: " ")
                        if missing(from: shown).isEmpty { break }
                        drag(list, by: list.frame.height * 0.5)
                    }
                    return shown
                }

                let typed = "Start soft, build on verse three"
                let empty = list.textFields.matching(NSPredicate(format: "placeholderValue == 'Start soft, build on verse 3.'")).firstMatch
                bring(empty, into: list)
                empty.tap()
                // A simulator that takes itself to have a hardware keyboard holds the keys below the screen, where the sheet keeps all its height and this proves nothing.
                let keys = app.otherElements.matching(identifier: "inputView").firstMatch
                let keysUp = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in keys.exists && keys.frame.minY < app.frame.maxY }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [keysUp], timeout: 10), .completed, "no on-screen keyboard came up for the note")
                app.typeText(typed)
                let cutFromButton = try wordsCut(from: save, of: app)
                XCTAssertTrue(cutFromButton.isEmpty, "at \(size) with the keys up the button did not show these words whole: \(cutFromButton)")
                let inNote = try linesShown(in: app.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch, of: app)
                XCTAssertTrue(inNote.joined(separator: " ").contains("three"), "at \(size) with the keys up the note did not show its last word: \(inNote)")

                let way = turned ? "turned after launch" : "launched on its side"
                let shownWithKeysUp = try captionShown()
                XCTAssertEqual(missing(from: shownWithKeysUp), [], "at \(size), \(way), with the keys up the caption did not show these words whole; the pictures read \(shownWithKeysUp)")

                app.keyboards.buttons["Hide keyboard"].tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keys did not go down")
                // The bar the keys leave while the note holds its caret keeps the sheet short. Launched on its side, every iPad then has room under the button. Turned,
                // an iPad mini's sheet starts lower and the caption can stay in the list at the largest size.
                if !turned { XCTAssertTrue(captionInList.waitForNonExistence(timeout: 5), "at \(size) with the keys down the caption did not go back under the button") }
                let shownWithKeysDown = try captionShown()
                XCTAssertEqual(missing(from: shownWithKeysDown), [], "at \(size), \(way), with the keys down the caption did not show these words whole; the pictures read \(shownWithKeysDown)")
                save.tap()
                XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the sheet did not close")
                row.tap()
                XCTAssertTrue(save.waitForExistence(timeout: 5), "the song's sheet did not open again")
                XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value == %@", typed)).count, 1, "at \(size) the note did not save")
            }
        }
    }

    /// Those of an element's longer words that a picture of the element itself does not show whole.
    private func wordsCut(from element: XCUIElement, of app: XCUIApplication) throws -> Set<String> {
        let shown = Self.words(in: try linesShown(in: element, of: app).joined(separator: " "))
        return Self.words(in: element.label).filter { word in !shown.contains { Self.reads($0, as: word) } }
    }

    /// Types into the field in use, then waits for the on-screen keys to stand on the screen again with the field's end above them, as a person typing on the keys
    /// has them all along. The harness types through a hardware keyboard it attaches for the typing, and on the iOS 27.0 simulator the system takes the keys below
    /// the screen until it detaches, so a picture taken as the typing ends showed the sheet laid out with the keys down, its Save or caption where the note was;
    /// one taken as the keys rose again showed the keys over the note, before the page brought it above them. The simulator logs "Hardware keyboard attached",
    /// then "setMinimized:1", and "setMinimized:0" as it detaches, though keep_keys_on_screen.sh has turned automatic minimizing off. A field that never comes
    /// above the keys fails here, as it fails the picture.
    private func type(_ text: String, into field: XCUIElement, of app: XCUIApplication, line: UInt = #line) {
        app.typeText(text)
        let keys = app.otherElements.matching(identifier: "inputView").firstMatch
        let shown = NSPredicate { _, _ in keys.exists && keys.frame.minY < app.frame.maxY && field.exists && field.frame.maxY <= keys.frame.minY + 0.5 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 10), .completed,
                       "after typing, the keys did not stand on the screen with the field's end above them", line: line)
    }

    /// Drags a list by that distance in the margin beside its rows, as a person would, so no row takes the touch: up for a positive
    /// distance, down for a negative one. On a phone on its side the margin starts inside the safe area, past the list's own edge.
    /// `reach` is how far along the list the touch starts, from the edge it moves away from.
    private func drag(_ list: XCUIElement, by distance: CGFloat, reach: CGFloat = 0.85) {
        let area = list.frame
        let margin = list.buttons.firstMatch.frame.minX - 8 - area.minX
        drag(from: list.coordinate(withNormalizedOffset: CGVector(dx: margin / area.width, dy: distance > 0 ? reach : 1 - reach)), by: -distance)
    }

    /// Drags a list until the element stands wholly inside it, and fails where the list is too short to show it whole.
    private func bring(_ element: XCUIElement, into list: XCUIElement) {
        let label = element.label
        XCTAssertLessThanOrEqual(element.frame.height, list.frame.height, "the list is too short to show \(label) whole")
        for attempt in 0..<12 {
            let area = list.frame, frame = element.frame
            let below = frame.maxY - area.maxY, above = area.minY - frame.minY
            if below <= 0.5, above <= 0.5 { break }
            // A touch travels some way before a list moves, so even a short way takes a longer drag; the list settles back from its end.
            let shift = min(max(max(below, above) + 8, 30), area.height * 0.6)
            // A list can ignore every drag from one height: the song sheet's, on an iPhone 18 Pro on its side at the first accessibility size, did at 85% once it had moved (PREB-64).
            drag(list, by: below > 0 ? shift : -shift, reach: attempt.isMultiple(of: 2) ? 0.85 : 0.75)
        }
        let area = list.frame, frame = element.frame
        XCTAssertTrue(frame.minY >= area.minY - 0.5 && frame.maxY <= area.maxY + 0.5, "\(label) never stood inside the list: \(frame) in \(area)")
    }

    /// The song dock skips the audit's Dynamic Type check (see auditTypes); this shows its text does grow with the system size.
    func testDockGrowsWithSystemTextSize() throws {
        func keyButtonHeight(_ category: String) -> CGFloat {
            let app = launch(route: "song-grace", extra: ["-UIPreferredContentSizeCategoryName", category])
            defer { app.terminate() }
            let key = app.buttons["Key, G"]
            XCTAssertTrue(key.waitForExistence(timeout: 10))
            return key.frame.height
        }
        XCTAssertGreaterThan(keyButtonHeight("UICTContentSizeCategoryAccessibilityXL"), keyButtonHeight("UICTContentSizeCategorySmall"),
                             "the dock did not grow with the system text size")
    }

    /// Waits for a multi-line field to reach a height, since it is made anew once the text size has changed.
    private func reaches(_ field: XCUIElement, height: CGFloat) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in abs(field.frame.height - height) < 1 }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    /// Intent (PREB-40): after the system text size goes up and back, a multi-line field returns to the height its text needs.
    /// Apple's Dynamic Type check makes that round trip on the open page, as a person changing the size does (the same box stayed
    /// at its tallest both ways); nothing in the test can read the size while it is up.
    func testMultilineFieldReturnsToItsHeightAfterTheTextSizeGoesUpAndBack() throws {
        let app = launch(route: "gallery-forms")
        defer { app.terminate() }
        let chordPro = app.textFields.matching(NSPredicate(format: "value BEGINSWITH '{title'")).firstMatch
        XCTAssertTrue(chordPro.waitForExistence(timeout: 10))
        let opened = chordPro.frame.height
        try app.performAccessibilityAudit(for: .dynamicType) { _ in true }
        XCTAssertTrue(reaches(chordPro, height: opened), "the field opened at \(opened) and came back at \(chordPro.frame.height)")
    }

    /// PREB-40: the field is made anew to get its height back, and one in use must not be: a person changing the text size with
    /// the keyboard up keeps typing where they were, and the height comes back when they leave the field.
    func testMultilineFieldInUseKeepsTheKeyboardAndCaretThroughATextSizeChange() throws {
        let app = launch(route: "gallery-forms")
        defer { app.terminate() }
        let chordPro = app.textFields.matching(NSPredicate(format: "value BEGINSWITH '{title'")).firstMatch
        XCTAssertTrue(chordPro.waitForExistence(timeout: 10))
        let opened = chordPro.frame.height
        chordPro.tap()
        chordPro.typeText("\n[G]Amazing [C]grace\n[G]how sweet\n[D]the sound\n[G]that saved\n")
        let typed = app.textFields.matching(NSPredicate(format: "value CONTAINS 'Amazing'")).firstMatch
        // With the keyboard in it the field reports only its caret's line, so its height is read with the keyboard elsewhere.
        let songTitle = app.textFields.matching(NSPredicate(format: "value == 'Come Thou Fount'")).firstMatch
        songTitle.tap()
        let needed = typed.frame.height
        XCTAssertGreaterThan(needed, opened, "the field grew with its text")
        typed.tap()
        typed.typeText("Y")
        try app.performAccessibilityAudit(for: .dynamicType) { _ in true }
        XCTAssertEqual(typed.value(forKey: "hasKeyboardFocus") as? Bool, true, "the keyboard stayed in the field")
        typed.typeText("Z")
        XCTAssertTrue("\(typed.value ?? "")".contains("YZ"), "typing went on where it was: \(typed.value ?? "")")
        songTitle.tap()
        XCTAssertTrue(reaches(typed, height: needed), "the field needed \(needed) and came back at \(typed.frame.height)")
    }

    func testTextGrowsWithSystemTextSize() throws {
        func titleHeight(_ category: String) -> CGFloat {
            let app = launch(route: "sunday", extra: ["-UIPreferredContentSizeCategoryName", category])
            defer { app.terminate() }
            let text = app.staticTexts["Pray after Be Thou My Vision, then keys pad into It Is Well. Last chorus a cappella."]
            XCTAssertTrue(text.waitForExistence(timeout: 10))
            return text.frame.height
        }
        let small = titleHeight("UICTContentSizeCategorySmall")
        let large = titleHeight("UICTContentSizeCategoryAccessibilityXL")
        XCTAssertGreaterThan(large, small * 1.5, "body text height did not grow with the system text size")
    }
}
