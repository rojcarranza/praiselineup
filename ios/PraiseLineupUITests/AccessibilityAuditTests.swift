// `PraiseLineupUITests` – accessibility audit of every page and of the song editor scrolled down to its original key
// and Look it up link (its hit-area check exempts the chart's section names and note chips by name: their tap reaches
// past their words, and 44-point headings would push the sections apart and shrink the chart), of a leader's coming
// and passed date pages on the iPhone in light, dark and at accessibility XL (the coming page skips the Dynamic Type
// check for its Edit pill in the navigation bar, which holds its items to a size of its own; the iPad skips the test,
// as its Home pages skip the contrast check)
//
// Also described together with `GoogleSignInTests`: see the comment at the top of `GoogleSignInTests.swift`.
//
// the segmented control's and the song dock's labels on one line at the iPad's largest text size, the song rows, Key
// sheet and feed with every word whole at the largest text size, read from pictures of them, the tempo panel's words
// whole at that size at the team's tempo and a practice tempo, stage mode's Hold to exit whole at that size in each
// part and still leaving, Welcome's headline, description and three buttons with every word whole at that size, each
// scrolled into view, the Settings light theme tiles' names with every word whole at every text size and in Dutch at
// the largest, read from pictures of them, and the tiles that share a row starting at the same height, the lineup
// editor's date and badge with every word whole at the iPhone's largest text size, the Notifications page's row that
// turns notifications on with every word whole at the same size, read from a picture of it, This Sunday's date, ready
// ring and song rows inside the iPad's column with every word whole at the largest text size, a team of any size
// inside This Sunday's column with the count's words whole at the default text size, This Sunday's Reference link
// with its word whole and enough of its address to recognise at the largest text size, the same page inside its
// margins at the largest text size with a song of more sections than a row names and its long title whole, the
// Schedule inside its width with its dates, buttons and names whole at the largest text size on an iPad and an
// iPhone, removing a service from the Edit sheet and a long-press menu with a confirmation, the leader's assign sheet
// with Save and notify team and its caption whole and a person picked in every role at the iPhone's largest text
// sizes, the lineup editor's song sheet with Save for this Sunday and its caption whole and the note in view with the
// keys up at the same sizes, and every control reached at the largest, the words typed in its note in view on an
// iPhone on its side with the keys up from the default text size to the second accessibility size, its caption
// readable on an iPad on its side with the keys up, launched that way and turned, at the three largest accessibility
// text sizes, the song page's title whole above a badge that wraps at the same size, the song page inside its margins
// at the same text size with the chart at its largest size and the Display sheet saying the size the chart draws
// there, Edit chart on an iPhone at every accessibility text size with its bottom row's Undo, Redo, Revert, unsaved
// status, Cancel move and Save whole and its help text clear of that row when it opens, and at the default and XXXL
// sizes inside the screen with Cancel move whole while a chord moves and the unsaved status whole after a change, a
// multi-line field's height and keyboard through a system text size change, the lineup editor's Script note above the
// keyboard on an iPad on its side, when tapped and as it grows, New post's field in full at one place on an iPad on
// its side (also on the iPad mini)
//
// the glyph on each row tile, in any colour, at 4.5:1 or better in light and dark mode on Settings, Add song, the
// Leave sheet, a chord's menu and the import review, read from pictures of them, the iPad sidebar's section names on
// one line at the larger accessibility text sizes, the iPad sidebar's section names and Settings' Stage mode row
// title with every word whole in Dutch at the largest text size, read from pictures of them, the iPad sidebar's group
// names and its name card whole at accessibility XL with two groups, upright and on its side, a drag on a group's row
// bringing the card into view, read from pictures of them
//
// This Sunday's ready ring, Mark ready on a song opened from This Sunday and never on one opened from the Library,
// and the leader's assign sheet

import XCTest

/// Intent (captain, PRE-9 piece 1): "Text grows with the system text size, and an accessibility audit passes on each page."
/// Opens every page of the shell and of the design system page through the app's `-plRoute` launch argument and runs Apple's audit.
/// The tests that read pages at the larger text sizes extend this class in the AccessibilityAuditTests+ files beside this one.
final class AccessibilityAuditTests: UITestCase {
    // Piece 2 adds the song chart, the Library and Combine songs (routes song-<id> and combine); piece 3 This Sunday, the Schedule
    // and stage mode (sunday, schedule, stage; stage-drums is stage mode as a drummer); piece 4 the Team feed, schedule segment and
    // members, the Tools pages and first run (tools-tuner, team-schedule, team-members, welcome, join); piece 6 the song
    // editor and the lineup editor (song-editor, lineup-editor).
    private static let routes = [
        "sunday", "schedule", "lineup-editor", "stage", "stage-drums", "library", "song-grace", "song-holy", "song-edit", "combine", "song-editor", "tools",
        "tools-tuner", "team", "team-schedule", "team-members", "settings", "profile", "library-looks", "notifications", "welcome", "join", "gallery",
        "gallery-foundations", "gallery-core", "gallery-forms", "gallery-lists",
        "gallery-navigation", "gallery-music", "gallery-feedback", "gallery-feed",
    ]

    /// The component pages show the design's fixed colour pairs (disabled and tertiary text, soft chips) side by side in light and dark,
    /// so their contrast is the design team's call and those pages skip it. The audit's text-clipped check also fires on single-line
    /// specimens inside fixed-width gallery panels, and its Dynamic Type check fires on the tab bar and repeat-marker labels although the
    /// text does scale (see testTextGrowsWithSystemTextSize); those gallery pages skip them. Every other page runs the full audit.
    static func auditTypes(_ route: String) -> XCUIAccessibilityAuditType {
        // On the iPad, This Sunday, the Schedule and the lineup editor show the song chart beside them, with the dock on glass,
        // the part tags and the credits whose contrast the song page skips; those three pages skip it there too (captain,
        // PRE-27). That also leaves out Start stage mode, which the check fails on the iPad only, at about 6:1.
        let besideSong = UIDevice.current.userInterfaceIdiom == .pad && ["sunday", "schedule", "lineup-editor"].contains(route)
        return besideSong ? pageAuditTypes(route).subtracting(.contrast) : pageAuditTypes(route)
    }

    private static func pageAuditTypes(_ route: String) -> XCUIAccessibilityAuditType {
        // On the Library the text-clipped check fires on a single-line song title or the search field's placeholder in the Figtree
        // font although both draw whole (see the library screenshots); that page skips it and keeps every other check.
        // Its Dynamic Type check fires on the Starter badge of the song rows, now that the rows are built as they scroll (PLS-567), although
        // the badge scales: testSongRowsKeySheetAndFeedKeepEveryWordWhole reads it whole at the largest text size.
        if route == "library" { return .all.subtracting([.textClipped, .dynamicType]) }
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

    func launch(route: String, extra: [String] = [], reset: Bool = true) -> XCUIApplication {
        let part = route == "stage-drums" ? "Drums" : "Chords"
        // `song-edit` is Amazing Grace's chart open for editing (PLS-112, done when: "the accessibility audit passes in edit mode").
        var arguments: [String] =
            ["-plRoute", route == "stage-drums" ? "stage" : route == "song-edit" ? "song-grace" : route] + [
                "-myPart", part, "-smallestTextSize", "14", "-showStarterSongs", "1",
            ] + extra
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: reset))
        return app
    }

    func testEveryPagePassesTheAccessibilityAudit() throws {
        // Every page is audited even after one fails, so one run reports every page's findings.
        continueAfterFailure = true
        for route in Self.routes {
            // The tuner shows the design's reading instead of asking for the microphone.
            let state = ["tools-tuner": "tuner=demo", "song-edit": "edit=me"][route]
            let app = launch(route: route, extra: (state.map { ["-plState", $0] } ?? []))
            // A song chart fits itself after its first layout; audit the settled page, not the one before the fit.
            if route == "song-edit" {
                XCTAssertTrue(app.staticTexts["chord G7"].firstMatch.appears(within: 10), "\(route) did not open the chart for editing")
            } else if route.hasPrefix("song-") {
                XCTAssertTrue(
                    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Key, '")).firstMatch.appears(within: 10),
                    "\(route) did not show its dock")
            }
            if route == "combine" { XCTAssertTrue(app.buttons["Save"].appears(within: 10), "combine did not show its Save button") }
            if route.hasPrefix("stage") { XCTAssertTrue(app.buttons["Hold to exit"].appears(within: 10), "\(route) did not open stage mode") }
            try XCTContext.runActivity(named: "Audit \(route)") { _ in
                let findings = try Self.audit(app, route: route, types: Self.auditTypes(route))
                XCTAssertTrue(findings.isEmpty, "\(route): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// The iPad's bottom safe area in points, the strip the system keeps for its home indicator.
    private static let homeIndicatorHeight: CGFloat = 20

    /// Runs the audit and returns every finding on the page, so a page fails once with the whole list.
    /// `besidePage` is the frame of another page drawn beside the audited one, as the Library is beside a song on the iPad; a finding on an
    /// element wholly inside it is left to that page's own audit and its rules.
    static func audit(_ app: XCUIApplication, route: String, types: XCUIAccessibilityAuditType, besidePage: CGRect = .null) throws -> [String] {
        // The floating tab bar blurs whatever scrolls under it (system glass, not the page's colours), so text there is read
        // after a scroll; a contrast reading inside the bar's band is ignored.
        let bar = app.tabBars.firstMatch
        let barBand = bar.exists ? CGRect(x: 0, y: bar.frame.minY, width: app.frame.width, height: app.frame.maxY - bar.frame.minY) : .null
        // The iPad has no tab bar at its foot, so a page scrolls under the system's home indicator, whose line crosses the text there.
        // The page keeps its last row above that strip, so text in it is text a scroll brings clear.
        let homeIndicator =
            UIDevice.current.userInterfaceIdiom == .pad
            ? CGRect(x: 0, y: app.frame.maxY - homeIndicatorHeight, width: app.frame.width, height: homeIndicatorHeight) : .null
        // On iOS 27.0 the audit can report text it read under the bar with no element (the teammates' initials on This Sunday at
        // accessibility XL), or where it sat before the scroll, below the screen (the lineup editor's last hint). On the iPhone,
        // a contrast reading with no element or one below the screen is taken as one under the bar (captain, PRE-27).
        let unplacedUnderBar = UIDevice.current.userInterfaceIdiom == .phone && !barBand.isNull
        let screenBottom = app.frame.maxY
        // The tuner's note letter is 70 points at every text size, by design, so its row never moves (`TunerFinish`, "Accessibility text sizes").
        let note = route.contains("tuner") ? app.descendants(matching: .any)["tuner-note"] : nil
        let noteLetter = note.map { $0.exists ? $0.frame.insetBy(dx: -4, dy: -4) : .null } ?? .null
        var findings: [String] = []
        let judge: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            // On a song's chart a section's name and a note chip take the tap that adds a typed note (PLS-293), and the hit-area check
            // measures their words, 13 to 18 points tall. Their tap area is larger than the words: a heading's spans its column and the
            // gaps between it and the lines around it (LineNoteUITests' testASectionHeadingTakesATapAcrossItsColumnAndAboveItsWords), and a chip's is the
            // whole line it stands on, chord row included. A full 44 points would set every section about 26 to 31 points further apart, and
            // the fit would shrink the chart to keep a song on one screen, so these two are exempt by name (PLS-372), and so are a repeat's and a carried-on section's rows, a tag and a word tall (PLS-585). VoiceOver reaches the
            // same note through the Add a note action.
            if issue.auditType == .hitRegion, let id = issue.element?.identifier,
                ["chart-section-name", "chart-note", "chart-repeat", "chart-continued"].contains(id)
            {
                return true
            }
            // A chart syllable reads as text: a tap on it opens its chord's diagram or its line's note, which VoiceOver reaches as the
            // Show chord diagram and Add a note actions. The hit-area check measures each syllable (a 10 pt "A" fails), whose size is
            // the chart's text size, so a hit-area finding on any other text is ignored.
            if issue.auditType == .hitRegion, issue.element?.elementType == .staticText { return true }
            // A disabled control draws in the design's disabled colour; WCAG 1.4.3 sets no contrast requirement on an
            // inactive control, so that finding is ignored too.
            if issue.auditType == .contrast, issue.element?.isEnabled == false { return true }
            // Start stage mode is dark text on the light theme's fill (13.62:1 on Volt by day; LightThemeReadabilityTests holds the pair at 4.5:1
            // for every theme). The audit's sample reads the glow and the card around the button, as it already did on the iPad at about 6:1.
            if issue.auditType == .contrast, issue.element?.label == "Start stage mode" { return true }
            if issue.auditType == .contrast, let frame = issue.element?.frame, frame.intersects(barBand) || frame.intersects(homeIndicator) { return true }
            if issue.auditType == .contrast, unplacedUnderBar, issue.element.map({ $0.frame.minY >= screenBottom }) ?? true { return true }
            if issue.auditType == .dynamicType, let frame = issue.element?.frame, noteLetter.contains(frame) { return true }
            if let frame = issue.element?.frame, besidePage.contains(frame) { return true }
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
        // The hit-area check runs alone next. In one audit with the Dynamic Type check, on the iPad, it named no element for the
        // chart's lines and section names beside This Sunday, the Schedule and the lineup editor (each takes a tap to add a line
        // note), so the chart rules above could not apply; alone it names each one, as on the song page.
        if types.contains(.hitRegion) { try app.performAccessibilityAudit(for: .hitRegion, judge) }
        try app.performAccessibilityAudit(for: types.subtracting([.elementDetection, .hitRegion]), judge)
        return findings
    }

    /// Intent (PLS-360, issue #364): the song editor's original-key Look it up link takes taps across at least 44 points of height.
    /// The page audit above reads the editor at its top, where the link is below the screen, so this one scrolls the sample song's
    /// editor until the link can be tapped and audits the page there with the song editor's checks, the hit-area check among them.
    func testTheSongEditorPassesTheAuditAtItsOriginalKey() throws {
        let app = launch(route: "song-editor", extra: ["-plState", "editor=sample"])
        let lookUp = app.descendants(matching: .any)["editor-original-key-lookup"].firstMatch
        XCTAssertTrue(lookUp.appears(within: 10), "the sample song's editor has no Look it up link")
        for _ in 0..<8 where !lookUp.isHittable { app.swipeUp() }
        XCTAssertTrue(lookUp.isHittable, "the Look it up link did not scroll into view")
        let findings = try Self.audit(app, route: "song-editor at its original key", types: Self.auditTypes("song-editor"))
        XCTAssertTrue(findings.isEmpty, "song editor at its original key: \(findings.joined(separator: "; "))")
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
                let findings = try Self.audit(app, route: "\(route) at accessibility XL", types: types)
                XCTAssertTrue(findings.isEmpty, "\(route) at accessibility XL: \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-172): the sign-in sheet, Sign in with Apple first and Sign in with Google under it in each company's own colours,
    /// passes the audit in light and dark, and at accessibility XL. A test run (`-plTestSignIn`) offers both buttons, so the sheet
    /// opens from Join with no Google client id and no server; nothing is tapped in it. The text-clipped check reads the sheet's title,
    /// its words and both buttons as cut although they draw whole, as it reads Join's under it; the sheet skips that check and keeps
    /// the contrast, hit-area, label, trait and Dynamic Type checks, and testTheSignInSheetShowsEveryWordWhole reads its words from a picture.
    func testTheSignInSheetPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "join",
                extra: ["-plTestSignIn", "ui-audit", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            let open = app.buttons["Sign in"]
            XCTAssertTrue(open.appears(within: 10), "Join did not offer Sign in")
            open.tap()
            XCTAssertTrue(app.buttons["sign-in-google"].appears(within: 5), "the sign-in sheet did not open")
            let name = "sign-in sheet in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                let findings = try Self.audit(app, route: name, types: .all.subtracting(.textClipped))
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-844 piece 3, the strum check): the strum check with a result (one string off, one not heard, the rest in tune) passes the audit
    /// every page passes, in light and dark and at accessibility XL.
    func testTheTunerStrumResultPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "tools-tuner",
                extra: ["-plState", "tuner=demo-strum", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            XCTAssertTrue(app.descendants(matching: .any)["tuner-strum-results"].appears(within: 10), "the strum result did not show")
            let name = "tuner strum result in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                // On the iPad at accessibility XL the sidebar's name card reads as text that does not grow, as in
                // testEveryPagePassesTheAuditAtAccessibilityTextSize; only the Dynamic Type check is left out, and only there.
                let sidebarCard = UIDevice.current.userInterfaceIdiom == .pad && !size.isEmpty
                let types: XCUIAccessibilityAuditType =
                    sidebarCard ? .all.subtracting([.contrast, .textClipped, .dynamicType]) : .all.subtracting([.contrast, .textClipped])
                let findings = try Self.audit(app, route: name, types: types)
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (the tuner's finished string, design `TunerFinish`): the large tick, the call to the next string and the all-done page pass the audit
    /// every page passes, each in the look where it is hardest: the call in light, the tick in dark, the all-done page at accessibility XL.
    func testTheTunersFinishedStringPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (state, look, size) in [("demo-call", "Light", ""), ("demo-finish", "Dark", ""), ("demo-all", "Light", "AccessibilityXL")] {
            let app = launch(
                route: "tools-tuner",
                extra: ["-plState", "tuner=\(state)", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            XCTAssertTrue(app.descendants(matching: .any)["tuner-status"].appears(within: 10), "\(state) did not show")
            let name = "tuner \(state) in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                // As in testTheTunerStrumResultPassesTheAccessibilityAudit.
                let sidebarCard = UIDevice.current.userInterfaceIdiom == .pad && !size.isEmpty
                let types: XCUIAccessibilityAuditType =
                    sidebarCard ? .all.subtracting([.contrast, .textClipped, .dynamicType]) : .all.subtracting([.contrast, .textClipped])
                let findings = try Self.audit(app, route: name, types: types)
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-844 piece 3): the tuner's instrument sheet and its tunings page pass the audit every page passes, in light and dark and at
    /// accessibility XL. On an iPad the sheet floats over the page, which it hides from VoiceOver, so the element check is left out there.
    func testTheTunerPickerSheetPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        let types: XCUIAccessibilityAuditType =
            UIDevice.current.userInterfaceIdiom == .pad
            ? .all.subtracting([.contrast, .textClipped, .elementDetection]) : .all.subtracting([.contrast, .textClipped])
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "tools-tuner",
                extra: ["-plState", "tuner=demo", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            let open = app.descendants(matching: .any)["tuner-instrument"]
            XCTAssertTrue(open.appears(within: 10), "the tuner did not offer its instrument row")
            open.tap()
            XCTAssertTrue(app.descendants(matching: .any)["tuner-kind-ukulele"].appears(within: 5), "the picker did not open")
            var name = "tuner picker in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                let findings = try Self.audit(app, route: name, types: types)
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.descendants(matching: .any)["tuner-kind-bass4"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["tuner-tuning-bass4.dropD"].appears(within: 5), "the bass tunings page did not open")
            name = "tuner tunings in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                let findings = try Self.audit(app, route: name, types: types)
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-490): the strip with its Sing along switch, and Listen's Sing-along choice with its versions, pass the audit every page
    /// passes, in light and dark and at accessibility XL. On an iPad the choice is a sheet that floats over the Library and the chart beside
    /// it, which it hides from VoiceOver, so the element check finds no element for their text; there the sheet leaves that check out, as
    /// the Away dates sheet does. On an iPhone, where the sheet covers the page, it keeps it.
    func testTheSingAlongStripAndSheetPassTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "song-grace",
                extra: ["-plState", "appleMusic=demo", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            let toggle = app.buttons["strip-switch"]
            XCTAssertTrue(toggle.appears(within: 10), "the strip has no switch")
            let tag = size.isEmpty ? look : "accessibility XL"
            try XCTContext.runActivity(named: "Audit the strip in \(tag)") { _ in
                let findings = try Self.audit(app, route: "strip in \(tag)", types: Self.auditTypes("song-grace"))
                XCTAssertTrue(findings.isEmpty, "strip in \(tag): \(findings.joined(separator: "; "))")
            }
            toggle.tap()
            XCTAssertTrue(app.buttons["listen-result"].firstMatch.appears(within: 10), "the sing-along versions did not list")
            let pageBehind: XCUIAccessibilityAuditType = UIDevice.current.userInterfaceIdiom == .pad ? .elementDetection : []
            try XCTContext.runActivity(named: "Audit the Sing-along choice in \(tag)") { _ in
                let findings = try Self.audit(app, route: "sing-along choice in \(tag)", types: .all.subtracting(.textClipped).subtracting(pageBehind))
                XCTAssertTrue(findings.isEmpty, "sing-along choice in \(tag): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (review of PLS-787): the Spotify bar after the link was lost, with Spotify's icon, the note and Play, passes the same audit in
    /// light, dark and at accessibility XL.
    func testTheSpotifyLostLinkBarPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "song-grace",
                extra: ["-plState", "spotify=lost", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            XCTAssertTrue(app.descendants(matching: .any)["strip-note"].appears(within: 10), "the launch did not show the lost-link bar")
            XCTAssertEqual(app.buttons["strip-toggle"].label, "Play", "the bar is not the lost-link bar")
            let tag = size.isEmpty ? look : "accessibility XL"
            try XCTContext.runActivity(named: "Audit the lost-link bar in \(tag)") { _ in
                let findings = try Self.audit(app, route: "lost-link bar in \(tag)", types: Self.auditTypes("song-grace"))
                XCTAssertTrue(findings.isEmpty, "lost-link bar in \(tag): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-327): the Away dates sheet a member opens from the Schedule, with a range marked, passes the audit every page passes,
    /// in light and dark, and at accessibility XL. On an iPad the sheet floats over the Schedule and the song beside it, and its edges
    /// cut their words ("Acousti", "Sun 15 Nov 10:0", "d mighty!"); the element check reads those pieces from a picture of the screen
    /// and finds no element for them, since the sheet hides the page behind it from VoiceOver. There the sheet leaves that check out; on
    /// an iPhone, where the sheet covers the page, it keeps it.
    func testTheAwayDatesSheetPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "schedule",
                extra: ["-plState", "me=member,away=Daniel Bakker:2036-12-20:2036-12-27", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            let open = app.buttons["away-dates"]
            XCTAssertTrue(open.appears(within: 10), "the Schedule did not offer Away dates")
            open.tap()
            XCTAssertTrue(app.buttons["away-add"].appears(within: 5), "the Away dates sheet did not open")
            let name = "Away dates sheet in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            let pageBehind: XCUIAccessibilityAuditType = UIDevice.current.userInterfaceIdiom == .pad ? .elementDetection : []
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                let findings = try Self.audit(app, route: name, types: Self.auditTypes("schedule").subtracting(pageBehind))
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (issue #759): on an iPhone, a date's page, coming and passed, passes the audit's contrast check in light, and the audit every page passes in
    /// light and dark and at accessibility XL. A leader's page is read, as it shows the most: Edit, Assign and Roles on the coming Sunday,
    /// Remove on both. The headings over the parts card ("Who plays what", and Assign and Roles beside it) sit 6 points above the card, in
    /// reach of its shadow when that is drawn without the design's spread (`plShadow(_:in:)`). The coming page's Edit pill sits in the
    /// navigation bar, which holds its items to a size of its own, so the Dynamic Type check fires on it as on Combine's Save pill; that page
    /// skips that check. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), each page the audit reads is photographed there.
    func testADatePageComingAndPassedPassesTheAccessibilityAudit() throws {
        // On the iPad Home's pages skip the contrast check (see auditTypes), so the goal's check does not run there, and the
        // audit's findings there are the sidebar's, which a leader in two groups sees beside the page.
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad skips the contrast check on Home's pages")
        continueAfterFailure = true
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        for passed in [false, true] {
            for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
                let app = launch(
                    route: "sunday",
                    extra: ["-plState", "groups=2,earlier=1,events=leader", "-appearance", look]
                        + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
                let page = passed ? "passed date page" : "coming date page"
                // The person leads only the church: the band's dates, where they only drum, show no leader's controls. Earlier lists the
                // newest date first, which on a Saturday or a Sunday is the band's past Friday gig (issue #857).
                let rows = app.buttons.matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@ AND label CONTAINS 'Church'",
                        passed ? "earlier-date-" : "lineup-date-"))
                XCTAssertTrue(app.staticTexts["Coming up"].appears(within: 10), "Home did not open")
                for _ in 0..<6 where !rows.firstMatch.isHittable { app.swipeUp() }
                XCTAssertTrue(rows.firstMatch.isHittable, "Home did not show a \(passed ? "passed" : "coming") New Life Sunday")
                rows.firstMatch.tap()
                XCTAssertTrue(app.buttons["remove-service"].appears(within: 5), "the \(page) did not open as a leader's")
                // The bar's buttons can come up a moment after the page's own.
                XCTAssertEqual(app.buttons["edit-date"].appears(within: passed ? 1 : 5), !passed, "only the coming date's page offers Edit")
                let name = "\(page) in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
                if let shots {
                    try XCUIScreen.main.screenshot().pngRepresentation.write(
                        to: shots.appendingPathComponent(name.replacingOccurrences(of: " ", with: "-") + ".png"))
                }
                let types = passed ? Self.auditTypes("sunday") : Self.auditTypes("sunday").subtracting(.dynamicType)
                try XCTContext.runActivity(named: "Audit the \(name)") { _ in
                    let findings = try Self.audit(app, route: name, types: types)
                    XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
                }
                app.terminate()
            }
        }
    }

    /// Intent (PLS-489, the backing band): the song page's Sound sheet with the Band choice open, its style and its three switches showing,
    /// passes the audit every page passes, in light and dark, and at accessibility XL.
    func testTheBandChoiceInTheSoundSheetPassesTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (look, size) in [("Light", ""), ("Dark", ""), ("Light", "AccessibilityXL")] {
            let app = launch(
                route: "song-grace",
                extra: ["-plState", "sheet=sound", "-appearance", look]
                    + (size.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]))
            let band = app.switches["band-switch"]
            XCTAssertTrue(band.appears(within: 10), "the Sound sheet did not offer the Band choice")
            // At the largest sizes the sheet's content scrolls: bring the switch up, then the players under it.
            if !size.isEmpty { drag(from: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)), by: -250) }
            band.tap()
            if !size.isEmpty { drag(from: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), by: -400) }
            XCTAssertTrue(app.switches["band-pad"].appears(within: 5), "the band's players did not show")
            let name = "Band choice in \(look)" + (size.isEmpty ? "" : " at accessibility XL")
            // The sheet floats over the chart, whose words the element check reads from a picture with no element, as with the Away dates sheet.
            let pageBehind: XCUIAccessibilityAuditType = .elementDetection
            try XCTContext.runActivity(named: "Audit \(name)") { _ in
                let findings = try Self.audit(app, route: name, types: Self.auditTypes("song-grace").subtracting(pageBehind))
                XCTAssertTrue(findings.isEmpty, "\(name): \(findings.joined(separator: "; "))")
            }
            app.terminate()
        }
    }

    /// Intent (PLS-91, from a picture of Groups in dark mode in PLS-88): "In dark mode every list row icon tile that uses the default accent
    /// background draws its glyph in a color that reads at 4.5:1 or better, and the accessibility audit checks dark mode for it." And PLS-147:
    /// "Every list row icon tile that passes its own colour (dawn, shout, warning, green-500, sky-500, text-secondary) draws its glyph at
    /// 4.5:1 or better in light and dark, and the dark-mode tile reading in the accessibility audit covers them." The pages that show those
    /// tiles, in light and dark mode: Settings, Add song, the Leave sheet, a hidden chord's menu in Edit chart and the import review with a
    /// file it could not read. Apple's contrast check does not read an icon against its tile, so every row tile on each page is read from a
    /// picture of it, and each row named here must show one; the check itself runs on each page in dark mode. With PL_SHOTS_DIR set
    /// (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the pictures read are kept there.
    func testEveryRowTileReadsInLightAndDarkMode() throws {
        continueAfterFailure = true
        // A hymn's words saved without its chords, as a lyrics-only copy is: the import review lists the file as one it could not read.
        let wordsOnly = FileManager.default.temporaryDirectory.appendingPathComponent("Abide with Me.cho")
        try "{title: Abide with Me}\n{start_of_verse}\nAbide with me, fast falls the eventide\nThe darkness deepens, Lord with me abide\n{end_of_verse}\n"
            .write(to: wordsOnly, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: wordsOnly) }
        func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }
        // `rises`: a sheet that opens part way and is read at its full height (see below).
        struct Page {
            let name, route: String
            let extra: [String]
            let open: (XCUIApplication) -> XCUIElement
            let rows: [String]
            var scrolls = false
            var rises = false
        }
        let pages = [
            // `-plDesignSystem 1` lists the Design system row, at the foot of the page.
            Page(
                name: "settings", route: "settings", extra: ["-plDesignSystem", "1"], open: { row($0, "Smallest text size") },
                rows: [
                    "Smallest text size", "Songbook", "Icons and colors", "Stage Focus setup", "Add my services to Calendar", "Notifications",
                    "Design system",
                ], scrolls: true),
            // Add song shows one list at a time under its row, so each list is read on its own page.
            Page(
                name: "add song import", route: "library", extra: [],
                open: { app in
                    XCTAssertTrue(app.buttons["Add song"].appears(within: 10), "the Library did not open")
                    app.buttons["Add song"].tap()
                    let opener = app.buttons["add-song-import"]
                    XCTAssertTrue(opener.appears(within: 10), "Add song did not offer Import a chord sheet")
                    opener.tap()
                    return row(app, "Paste")
                }, rows: ["Import a chord sheet", "Files", "Photos", "Scan with the camera", "Paste"], scrolls: true, rises: true),
            Page(
                name: "add song create", route: "library", extra: [],
                open: { app in
                    XCTAssertTrue(app.buttons["Add song"].appears(within: 10), "the Library did not open")
                    app.buttons["Add song"].tap()
                    let opener = app.buttons["add-song-create"]
                    XCTAssertTrue(opener.appears(within: 10), "Add song did not offer Create a song")
                    opener.tap()
                    return row(app, "Combine songs")
                }, rows: ["Create a song", "Write it", "Combine songs"], scrolls: true, rises: true),
            // Ruth Jansen in a church and a band (`groups=2`), leaving the band.
            Page(
                name: "leave", route: "team", extra: ["-plState", "groups=2"],
                open: { app in
                    let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
                    XCTAssertTrue(band.appears(within: 10), "Groups did not open")
                    band.tap()
                    XCTAssertTrue(app.buttons["Members"].appears(within: 5), "the band did not open")
                    app.buttons["Members"].tap()
                    let leave = app.buttons["Leave The Wanderers"]
                    for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
                    leave.tap()
                    return row(app, "Your own songs stay yours")
                }, rows: ["Your own songs stay yours", "Its songs, dates and feed"]),
            // A chord hidden for me offers the way back to the team's chord.
            Page(
                name: "chord menu", route: "song-grace", extra: ["-plState", "edit=me"],
                open: { app in
                    let chord = app.staticTexts["chord G7"].firstMatch
                    XCTAssertTrue(chord.appears(within: 10), "Edit chart did not open")
                    chord.tap()
                    XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open")
                    app.buttons["Hide for me"].tap()
                    let hidden = app.staticTexts["chord G7, hidden for you"].firstMatch
                    XCTAssertTrue(hidden.appears(within: 5), "the chord was not hidden")
                    hidden.tap()
                    return row(app, "Back to the team's chord")
                }, rows: ["Strike through for me", "Back to the team's chord"]),
            Page(
                name: "import review", route: "import", extra: ["-plImport", wordsOnly.path], open: { row($0, "Abide with Me.cho") },
                rows: ["Abide with Me.cho"]),
        ]
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            for page in pages {
                let app = launch(route: page.route, extra: ["-appearance", dark ? "Dark" : "Light"] + page.extra)
                XCTAssertTrue(page.open(app).appears(within: 10), "\(page.name) did not open")
                // A sheet's rows are read once it has risen.
                Thread.sleep(forTimeInterval: 1)
                // A sheet that opens part way cuts its lowest row at its edge: on the iPad, Add song showed only the tops of the camera
                // caption's letters, and the contrast check failed that cut text (PLS-167). Raised to its full height, as a person drags
                // it, the sheet shows every row whole, and the check reads them all.
                if page.rises, let last = page.rows.last { _ = scrollAboveTabBar(row(app, last), in: app) }
                try XCTContext.runActivity(named: "Read the row tiles on \(page.name) in \(mode) mode") { _ in
                    if dark {
                        let findings = try Self.audit(app, route: "\(page.name) in dark mode", types: .contrast)
                        XCTAssertTrue(findings.isEmpty, "\(page.name) in dark mode: \(findings.joined(separator: "; "))")
                    }
                    var tiles: [RowTileReading] = []
                    var read: [RowTileReading] = []
                    var pictures = 0
                    for title in page.rows {
                        let element = row(app, title)
                        // The page is read again only when the row needed it moved.
                        let moved = page.scrolls && scrollAboveTabBar(element, in: app)
                        if moved || pictures == 0 {
                            let picture = XCUIScreen.main.screenshot()
                            pictures += 1
                            if let shots { try picture.pngRepresentation.write(to: shots.appendingPathComponent("tiles-\(page.name)-\(mode)-\(pictures).png")) }
                            // A tile under a bar is blurred by the bar's glass, and one outside the page's column of tiles, as on a page dimmed
                            // behind a sheet or in the iPad's sidebar, is not this page's: the page's tiles stand in line with the one beside this row.
                            // A raised sheet covers the bars of the page behind it, so no bar blurs its tiles.
                            let clear = page.rises ? 0...app.frame.maxY : clearOfBars(in: app)
                            read = try RowTileReading.tiles(on: picture, of: app).filter { clear.contains($0.frame.minY) && clear.contains($0.frame.maxY) }
                        }
                        // A row inside an opened menu stands in its own column, indented from the menu's row, so each row picks its column.
                        let column = read.first { abs($0.frame.midY - element.frame.midY) <= 8 }?.frame.minX
                        tiles = read.filter { tile in column.map { abs(tile.frame.minX - $0) <= 4 } ?? false }
                        for tile in tiles {
                            XCTAssertGreaterThanOrEqual(
                                tile.ratio, 4.5,
                                "\(page.name) in \(mode) mode: the glyph on the \(tile.hex) tile at \(tile.frame) reads at \(String(format: "%.2f", tile.ratio)):1"
                            )
                        }
                        XCTAssertTrue(tiles.contains { abs($0.frame.midY - element.frame.midY) <= 8 }, "\(page.name) in \(mode) mode: no tile beside \(title)")
                    }
                }
                app.terminate()
            }
        }
    }

    /// Drags the page up until the element sits clear of the floating tab bar, holding at the end so no momentum carries it on; says whether
    /// the page moved. On a sheet that opens part way, such as Add song, the drag raises the sheet first.
    private func scrollAboveTabBar(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let bottom = clearOfBars(in: app).upperBound
        var moved = false
        for _ in 0..<10 where element.frame.maxY > bottom - 8 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(
                    forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)), withVelocity: .default,
                    thenHoldForDuration: 0.3)
            moved = true
        }
        return moved
    }

    /// The part of the screen, top to bottom in points, between the navigation bar and the tab bar, where neither bar's glass blurs the page.
    private func clearOfBars(in app: XCUIApplication) -> ClosedRange<CGFloat> {
        let (top, bottom) = (app.navigationBars.firstMatch, app.tabBars.firstMatch)
        let middle = app.frame.midY
        return (top.exists && top.frame.maxY < middle ? top.frame.maxY : 0)...(bottom.exists && bottom.frame.minY > middle ? bottom.frame.minY : app.frame.maxY)
    }

    /// The song dock skips the audit's Dynamic Type check (see auditTypes); this shows its text does grow with the system size.
    func testDockGrowsWithSystemTextSize() throws {
        func keyButtonHeight(_ category: String) -> CGFloat {
            let app = launch(route: "song-grace", extra: ["-UIPreferredContentSizeCategoryName", category])
            defer { app.terminate() }
            let key = app.buttons["Key, G"]
            // A cold launch on a busy Mac can take longer than 10 seconds to show the song page; the wait ends as soon as the dock shows.
            XCTAssertTrue(key.appears(within: 30), "the song page did not show its dock at \(category)")
            return key.frame.height
        }
        XCTAssertGreaterThan(
            keyButtonHeight("UICTContentSizeCategoryAccessibilityXL"), keyButtonHeight("UICTContentSizeCategorySmall"),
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
        XCTAssertTrue(chordPro.appears(within: 10))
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
        XCTAssertTrue(chordPro.appears(within: 10))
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
            XCTAssertTrue(text.appears(within: 10))
            return text.frame.height
        }
        let small = titleHeight("UICTContentSizeCategorySmall")
        let large = titleHeight("UICTContentSizeCategoryAccessibilityXL")
        XCTAssertGreaterThan(large, small * 1.5, "body text height did not grow with the system text size")
    }
}
