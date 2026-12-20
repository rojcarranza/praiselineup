import XCTest

/// Labels, rows and stage mode's pages that keep every word whole at the larger text sizes.
extension AccessibilityAuditTests {
    /// PREB-39: "At the largest system text size the iPad sidebar shows Sunday, Library, Tools, Team and Settings without breaking
    /// a word across lines." A sidebar row reports its own frame for its text. At these three sizes, where words broke, a row holds
    /// its icon above its name, so a row as tall as the icon and two lines of the page's body text has broken its word. At these sizes a name
    /// and Stage mode are whole-word text, an element holding one text for each word, so a one-word name matches twice: the first is the whole.
    func testPadSidebarKeepsEverySectionNameOnOneLine() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only the iPad has the sidebar")
        for category in ["AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"] {
            let app = launch(route: "settings", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(category)"])
            defer { app.terminate() }
            let bodyLine = app.staticTexts["Stage mode"].firstMatch
            XCTAssertTrue(bodyLine.waitForExistence(timeout: 10), "Settings did not open")
            let sidebar = app.collectionViews["Sidebar"]
            let iconHeight = sidebar.images["gearshape"].frame.height
            for title in ["Sunday", "Library", "Tools", "Team", "Settings"] {
                let row = sidebar.staticTexts[title].firstMatch
                XCTAssertTrue(row.exists, "the sidebar does not show \(title) at \(category)")
                XCTAssertLessThan(row.frame.height, iconHeight + bodyLine.frame.height * 2, "\(title) broke across lines at \(category)")
            }
        }
    }

    /// Issue #810: "At accessibility XL on an iPad, with two or more groups, the sidebar shows each group's name without breaking a word, and the
    /// profile card at its foot shows the person's name and role whole." Before, the band's row read "The / Wanderer / s", and the card stood
    /// below the screen: a drag that started on a row did not scroll the sidebar, and at this size the rows cover it. Ruth Jansen, a member of
    /// New Life Church and The Wanderers, is seeded by `-plState groups=2`. Each label holds its words whatever the screen shows, so the test
    /// reads pictures of them. Upright, whole names leave the card just room on the screen; on its side the card starts below it whatever the
    /// names, so a drag on a group's row has to bring it into view. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen
    /// is kept as the sidebar opens and with the card in view.
    func testPadSidebarShowsEachGroupNameAndTheNameCardWhole() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only the iPad has the sidebar")
        continueAfterFailure = true
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        for (orientation, name) in [(UIDeviceOrientation.portrait, "upright"), (.landscapeLeft, "on-its-side")] {
            XCUIDevice.shared.orientation = orientation
            let app = launch(route: "sunday", extra: ["-plState", "groups=2", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
            let sidebar = app.collectionViews["Sidebar"]
            XCTAssertTrue(sidebar.staticTexts["Lineup"].firstMatch.waitForExistence(timeout: 10), "Lineup did not open \(name)")
            func keep(_ step: String) throws {
                if let shots { try XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("sidebar-\(step)-\(name).png")) }
            }
            try keep("groups")
            for group in ["New Life Church", "The Wanderers"] {
                try assertShowsWhole(group.split(separator: " ").map(String.init), in: sidebar.staticTexts[group].firstMatch, of: app)
            }
            let card = sidebar.buttons["Settings, Ruth Jansen"]
            let band = sidebar.staticTexts["The Wanderers"].firstMatch
            // The list makes a row only as it nears the screen: on its side the card is not there until the sidebar scrolls.
            func cardEnd() -> CGFloat { card.exists ? card.frame.maxY : .infinity }
            for _ in 0..<4 where cardEnd() > app.frame.maxY {
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: band.frame.midX, dy: band.frame.midY))
                drag(from: start, by: -min(cardEnd() - app.frame.maxY + 20, band.frame.midY - 60))
            }
            XCTAssertLessThanOrEqual(cardEnd(), app.frame.maxY, "a drag on The Wanderers did not bring the name card into view \(name)")
            try keep("card")
            try assertShowsWhole(["Ruth", "Jansen", "New", "Life", "Church", "Member"], in: card, of: app)
            app.terminate()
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
        let publishedHeight = published.frame.height
        let dateHeight = date.frame.height
        let holy = app.buttons["lineup-holy"]
        let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-' AND identifier != 'lineup-holy'")).firstMatch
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
    /// A list given a control's identifier reads only that control's labels.
    func testPadSegmentsAndDockKeepEveryLabelOnOneLine() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the goal is the iPad's largest text size")
        let pages: [(route: String, tap: String?, controls: [(id: String?, labels: [String])])] = [
            // Settings has two segmented controls, Appearance and Stage mode, and both offer Dark and Light. My part is a grid of tiles,
            // not a segmented control; a song leader's tile adds one, which asks what the leader holds.
            ("settings", nil, [("appearance", ["Dark", "Light", "Automatic"]), ("stage-appearance", ["Dark", "Light", "Same as app"])]),
            ("settings", "my-part-song-leader", [("my-part-holds", ["Keys", "Voice", "Guitar", "Drums"])]),
            ("team", nil, [(nil, ["Feed", "Schedule", "Members"])]),
            ("tools", nil, [(nil, ["Tuner", "Metronome"])]),
            // The free tempo's time signatures sit in a narrow control of their own, in the font of the Free option above them.
            ("tools", "Free", [(nil, ["Free", "2/4", "3/4", "4/4", "6/8"])]),
            ("library", nil, [(nil, ["A to Z", "Recently added"])]),
            ("song-holy", nil, [(nil, ["Click", "Lyrics", "Display"])]),
        ]
        for page in pages {
            let app = launch(route: page.route, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            if let tap = page.tap {
                XCTAssertTrue(app.buttons[tap].waitForExistence(timeout: 10), "\(page.route) did not show \(tap)")
                app.buttons[tap].tap()
            }
            for control in page.controls {
                func button(_ label: String) -> XCUIElement {
                    guard let id = control.id else { return app.buttons[label].firstMatch }
                    return app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", id, label)).firstMatch
                }
                let oneLine = button(control.labels[0])
                XCTAssertTrue(oneLine.waitForExistence(timeout: 10), "\(page.route) did not show \(control.labels[0])")
                for label in control.labels.dropFirst() {
                    XCTAssertEqual(button(label).frame.height, oneLine.frame.height, accuracy: 2, "\(label) broke across lines on \(page.route)")
                }
            }
        }
    }

    /// Issue #943: "On an iPhone at the accessibility text sizes, the song page's dock shows Key, Capo, Click, Lyrics and Display with their
    /// labels on one line and their values or icons lined up, each whole." A value grows with the text size while an icon keeps its size, and
    /// the dock centres each button in its height, so a value that stands taller than an icon puts Key's and Capo's labels up to 19 points
    /// below the others. A button's label holds its name and value whatever the screen shows, so the test reads a picture of
    /// each button: the words, and where its name's letters start. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen
    /// is kept at each size.
    func testPhoneDockLinesUpItsLabelsAtTheAccessibilitySizes() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's dock")
        continueAfterFailure = true
        let names = ["Key", "Capo", "Click", "Lyrics", "Display"]
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        let sizes = ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]
        // Amazing Grace in G, as the issue saw it, and The Three Kings in F♯m, a key wider than its label, which shrinks first where
        // the dock is short of room.
        let songs = [("song-grace", [String]()), ("song-three-kings", ["-plState", "key=F#m"])]
        for (song, state, size) in songs.flatMap({ song in sizes.map { (song.0, song.1, $0) } }) {
            let app = launch(route: song, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + state)
            let place = "\(size) on \(song)"
            let buttons = names.map { app.buttons.matching(NSPredicate(format: "identifier == 'song-dock' AND label BEGINSWITH %@", $0)).firstMatch }
            // A cold launch on a busy Mac can take longer than 10 seconds to show the song page (testDockGrowsWithSystemTextSize).
            XCTAssertTrue(buttons[0].waitForExistence(timeout: 30), "the song page did not show its dock at \(place)")
            if let shots { try XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("\(song)-dock-\(size).png")) }
            let key = buttons[0].frame
            for (name, button) in zip(names, buttons) {
                XCTAssertTrue(app.frame.contains(button.frame), "\(name) runs off the screen at \(place): \(button.frame)")
                // The same top and bottom put each value or icon in the same place above its label.
                XCTAssertEqual(button.frame.minY, key.minY, accuracy: 1, "\(name) starts at a different height from Key at \(place)")
                XCTAssertEqual(button.frame.maxY, key.maxY, accuracy: 1, "\(name) ends at a different height from Key at \(place)")
                let lines = try linesShown(in: button, of: app)
                let word = name.lowercased()
                let read = lines.contains { line in
                    line.split(whereSeparator: \.isWhitespace).map { String($0.map { Self.latinLookAlikes[$0] ?? $0 }).lowercased() }
                        .contains { word.count >= 4 ? Self.reads($0, as: word) : $0 == word }
                }
                XCTAssertTrue(read, "\(name) did not show whole at \(place); its picture reads \(lines)")
            }
            let tops = try buttons.map { try XCTUnwrap(labelTop(in: $0), "a picture of \($0.label) shows no label at \(place)") }
            // Each name starts with a capital, so names on one line start within the height an ascender stands above a capital.
            for (name, top) in zip(names, tops) {
                XCTAssertEqual(top, tops[0], accuracy: 2, "\(name)'s label starts at \(top) and Key's at \(tops[0]) at \(place)")
            }
            app.terminate()
        }
    }

    /// Cyrillic letters drawn as Latin ones. Text recognition read the picture of Capo at the smallest accessibility size as "Саро", every
    /// letter Cyrillic, and did so too when told to read English alone.
    private static let latinLookAlikes: [Character: Character] = [
        "А": "A", "В": "B", "С": "C", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O",
        "Р": "P", "Т": "T", "Х": "X", "а": "a", "с": "c", "е": "e", "о": "o", "р": "p", "у": "y", "х": "x", "і": "i",
    ]

    /// Where the label's letters start in a picture of a dock button, in the screen's points: the top of the lowest band of rows with a dark
    /// pixel. The label is the button's last line, under its value or icon and the space between them, and its letters are darker than the dock.
    private func labelTop(in button: XCUIElement) throws -> CGFloat? {
        let image = try XCTUnwrap(button.screenshot().image.cgImage)
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            .map {
                $0.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            } ?? false
        }
        guard drawn else { return nil }
        // Row 0 of the bitmap is the picture's top. A pixel is dark below half the luminance of white.
        func dark(_ row: Int) -> Bool {
            (0..<width).contains { column in
                let i = (row * width + column) * 4
                return 0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2]) < 128
            }
        }
        guard var row = (0..<height).reversed().first(where: dark) else { return nil }
        while row > 0 && dark(row - 1) { row -= 1 }
        return button.frame.minY + CGFloat(row) * button.frame.height / CGFloat(height)
    }

    /// PREB-42: "At the largest system text size on an iPad, the Library's and the metronome's song rows, the Starter badge and the Key
    /// sheet ("Origina / l", "A / ♭") show their words without breaking one across lines, and so do the Team feed's "Acoustic guitar" and
    /// "ANNOUNCEMENT" in a narrow window." A song row is one element whose label holds every word whatever the screen shows, so the test
    /// reads the picture, where a broken word comes back in pieces. The feed's words break at a window as narrow as an iPhone, so the
    /// iPhone runs own them: the iPhone 18 Pro breaks ANNOUNCEMENT and the iPhone SE, 375 points like the narrowest window, both.
    func testSongRowsKeySheetAndFeedKeepEveryWordWhole() throws {
        continueAfterFailure = true
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

        // Two groups, so Library opens on its libraries; the Songbook's hymns are in the Starter library.
        let library = launch(route: "library", extra: largest + ["-showStarterSongs", "1", "-plState", "groups=2"])
        if UIDevice.current.userInterfaceIdiom == .pad {
            // Upright, an iPad's column is Library's home, whose search reaches every library; its sidebar is off the screen.
            let every = library.textFields["Search all libraries"]
            XCTAssertTrue(every.waitForExistence(timeout: 15), "Library's home has no search")
            every.tap()
            every.typeText("Mighty Fortress")
        } else {
            XCTAssertTrue(library.openLibrary("Starter"), "the Songbook did not open")
            library.searchLibrary("Mighty Fortress")
        }
        // The keys cover the lower rows of a row at this size, and the picture is of what shows.
        library.keyboards.buttons["return"].firstMatch.tap()
        let songRow = library.buttons["song-mighty-fortress"]
        XCTAssertTrue(songRow.waitForExistence(timeout: 10), "the Library did not show A Mighty Fortress Is Our God")
        try assertShowsWhole(["Mighty", "Fortress", "Martin", "Luther"], in: songRow, of: library)
        library.terminate()

        let tools = launch(route: "tools", extra: largest)
        let lineupRow = tools.buttons["Come Thou Fount, 90 beats per minute, 3/4"]
        XCTAssertTrue(lineupRow.waitForExistence(timeout: 10), "the metronome did not show Come Thou Fount")
        try assertShowsWhole(["Come", "Fount", "90", "3/4"], in: lineupRow, of: tools)
        tools.terminate()

        // A key that broke stands taller than a one-letter key in its row, which fits; G and A would also find the chart's chords behind the
        // sheet. Likewise Original beside a half step.
        let key = launch(route: "song-holy", extra: largest + ["-plState", "sheet=key"])
        XCTAssertTrue(key.buttons["C"].waitForExistence(timeout: 10), "the Key sheet did not open")
        for (name, oneLine) in [("D♭", "C"), ("E♭", "C"), ("F♯", "B"), ("A♭", "B"), ("B♭", "B")] {
            XCTAssertEqual(key.buttons[name].frame.height, key.buttons[oneLine].frame.height, accuracy: 2, "\(name) broke across lines")
        }
        XCTAssertEqual(key.buttons["Chart"].frame.height, key.buttons["½ step up"].frame.height, accuracy: 2, "Chart broke across lines")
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
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = launch(route: "song-editor", extra: ["-plState", "justMe=1"] + largest)
        defer { app.terminate() }
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "the song editor did not open")
        try XCTSkipUnless(editor.isHittable, "an iPad mini's Library opens over the editor; the iPad Pro's run shows the same row")
        editor.tap()
        editor.typeText(
            "{title: Jesus Thy Blood and Righteousness}\n{lyricist: Nikolaus Zinzendorf}\n{copyright: Public domain}\n{key: D}\n{tempo: 72}\n{time: 4/4}\n[D]Jesus Thy blood and righteousness"
        )
        app.buttons["Save"].tap()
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

    /// Issue #1102: "On an iPhone 18 Pro at Accessibility XXXL, the song page's click bar shows each pill and the count-in caption with whole
    /// words, never split inside a word." Before, the bar read "Tap / tem / po", "Aut / o- / scr / oll", "So / un / d", "Tea / m / tem / po",
    /// "Count / -in…" and "Practis / ing a…". Each label holds its words whatever the screen shows, so the test reads pictures of them: one
    /// in the count-in and one after it. The bar hides 3 s after the count-in or the last touch on it, and reading a picture takes longer,
    /// so both are taken before either is read. The click starts at the slowest practice tempo, 30, so Amazing Grace's one bar of 3/4 counts
    /// in for 6 s, and the practice tempo adds Team tempo. The test starts the click with the dock's Click once the page is up: started at
    /// launch, the count-in ended while one launch on the iPad Pro 11 waited 220 s for the app to settle. Tap, three letters, is left out:
    /// recognition read it as "Taр", its p Cyrillic.
    /// With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), both pictures are kept.
    func testClickBarKeepsEveryWordWhole() throws {
        continueAfterFailure = true
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = launch(route: "song-grace", extra: largest + ["-plState", "practice=30,autoScroll=1", "-plSilentAudio"])
        defer { app.terminate() }
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        typealias Label = (element: XCUIElement, words: [String], afterIcon: Bool)
        var taken: [(labels: [Label], frames: [CGRect], picture: XCUIScreenshot)] = []
        func take(_ labels: [Label], name: String, line: UInt = #line) throws {
            let frames = labels.map(\.element.frame)
            let picture = XCUIScreen.main.screenshot()
            XCTAssertTrue(app.buttons["Stop click"].exists, "the click's bar hid before \(name) was taken", line: line)
            if let shots { try picture.pngRepresentation.write(to: shots.appendingPathComponent("\(name).png")) }
            taken.append((labels, frames, picture))
        }
        XCTAssertTrue(app.buttons["Click"].waitForExistence(timeout: 30), "the song page did not show the dock's Click")
        app.buttons["Click"].tap()
        // Whole-word text holds a text for each word under its own, so a one-word caption matches twice: the first is the whole.
        let countIn = app.staticTexts["Count-in…"].firstMatch
        XCTAssertTrue(countIn.waitForExistence(timeout: 30), "the click's bar did not show the count-in")
        let pills: [Label] = [
            (app.buttons["Tap tempo"], ["tempo"], false), (app.buttons["Auto-scroll"], ["Auto-scroll"], true),
            (app.buttons["Sound"], ["Sound"], true), (app.buttons["Team tempo"], ["Team", "tempo"], false),
        ]
        try take([(countIn, ["Count-in"], false)] + pills, name: "click-bar-count-in")
        // The playing picture waits for the bar to hide after the count-in and brings it back with the dock's Click for 3 s. Caught in
        // the 3 s after the count-in, it failed when a loaded Mac held the test's wait for the caption past them.
        XCTAssertTrue(app.buttons["Stop click"].waitForNonExistence(timeout: 30), "the click's bar did not hide after the count-in")
        app.buttons["Click, 30"].tap()
        let caption = app.staticTexts["Practising at 30, team tempo 72"]
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "the Click button did not bring the click's bar back")
        try take([(caption, ["Practising", "team", "tempo"], false)], name: "click-bar-playing")
        for (labels, frames, picture) in taken {
            for (label, (frame, lines)) in zip(labels, zip(frames, try linesShown(in: frames, of: picture, app: app))) {
                XCTAssertTrue(app.frame.contains(frame), "\(label.words) run off the screen: \(frame)")
                assertWhole(label.words, in: lines, afterIcon: label.afterIcon)
            }
        }
    }

    /// PREB-57: "At the largest system text size on every iPhone, stage mode's top bar shows Hold to exit as whole words instead of cutting it
    /// to "Hold t…"." The button's label holds every word whatever the screen shows, so the test reads a picture of it. Each part lays out its own
    /// page under the bar, and the hold is the only way out, so each part also has to keep it on the screen and leave with it.
    func testStageTopBarKeepsHoldToExitWhole() throws {
        continueAfterFailure = true
        for part in ["Chords", "Vocals", "Drums"] {
            // Text recognition reads nothing from the Pad pill on the light iPad stage, though it is legible: this checks layout, so it keeps the dark stage it was written on.
            let app = launch(
                route: "stage",
                extra: ["-stageLook", "Dark", "-myPart", part, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            let hold = app.buttons["Hold to exit"]
            XCTAssertTrue(hold.waitForExistence(timeout: 10), "\(part): stage mode did not open")
            XCTAssertTrue(hold.isHittable, "\(part): Hold to exit started off the screen")
            try assertShowsWhole(["Hold", "to", "exit"], in: hold, of: app)
            try assertShowsWhole(["Offline", "ready"], in: app.staticTexts["Offline ready"].firstMatch, of: app)
            // PLS-329: the Pad button shares the bar, on a line of its own where the three do not fit on one.
            try assertShowsWhole(["Pad"], in: app.buttons["stage-pad"], of: app)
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
        func texts(_ element: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
            (element.elementType == .staticText ? [element] : []) + element.children.flatMap(texts)
        }
        for part in ["Chords", "Vocals"] {
            for size in ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"] {
                let app = launch(
                    route: "stage",
                    extra: ["-myPart", part, "-plState", "stageSong=4", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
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
                try assertShowsWhole(
                    ["Last", "chorus", "cappella", "Watch", "Anna", "for", "the", "cut-off"],
                    in: stage.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Stage note'")).firstMatch, of: app)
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
        defer { for file in files { try? FileManager.default.removeItem(at: file) } }

        // The leader adds the songs at the default size, and each opens in stage mode after the five of the sample lineup, in the order of the files.
        let opened = launch(route: "lineup-editor", extra: ["-plImport", files.map(\.path).joined(separator: "|"), "-plImportSave"])
        for (count, words) in zip(6...8, ["King of Creation", "Thy Blood and Righteousness", "Hallelujah-Hallelujah"]) {
            XCTAssertTrue(opened.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
            opened.buttons["Add from library"].tap()
            let offered = importedSongRow(in: opened, searching: words)
            XCTAssertTrue(offered.waitForExistence(timeout: 5), "the library did not offer the song from the file")
            offered.tap()
            XCTAssertTrue(opened.staticTexts["Songs · \(count)"].waitForExistence(timeout: 5), "the song did not join the lineup")
        }
        opened.terminate()

        let titles = [
            "It Is Well with My Soul", "Praise to the Lord, the Almighty, the King of Creation", "Jesus Thy Blood and Righteousness",
            "Hallelujah-Hallelujah-Hallelujah-Hallelujah",
        ]
        let everySize = ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]
        let pages = everySize.map { ($0, 4) } + [everySize[0], everySize[4]].flatMap { size in (6...8).map { (size, $0) } }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            for (size, song) in pages {
                let app = launch(
                    route: "stage",
                    extra: ["-myPart", "Drums", "-plState", "stageSong=\(song)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"],
                    reset: false)
                defer { app.terminate() }
                let stage = app.descendants(matching: .any)["stage-mode"]
                XCTAssertTrue(stage.waitForExistence(timeout: 10), "\(size): stage mode did not open")
                let title = try XCTUnwrap(titles.lazy.map { stage.staticTexts[$0].firstMatch }.first { $0.exists }, "\(size): song \(song) showed no title")
                // A slow drag from the page's margin, beside the panel, until the title's last line is on the screen.
                let margin = app.coordinate(withNormalizedOffset: .zero).withOffset(
                    CGVector(dx: app.buttons["Hold to exit"].frame.minX - 8, dy: app.frame.height / 2))
                for _ in 0..<4 where title.frame.maxY > app.frame.maxY {
                    drag(from: margin, by: -min(title.frame.maxY - app.frame.maxY + 8, app.frame.height * 0.4))
                }
                try assertShowsWhole(title.label.split(separator: " ").map(String.init), in: title, of: app)
            }
        }
    }

    /// Issue #256: "At the largest accessibility text size, Welcome shows its headline, description and all three buttons with every word whole,
    /// scrolling if needed." Before, the page did not scroll and cut them to fit the screen: "Your son…", "…stage view that works wit…",
    /// "I have an invite…" and "I already have…". Each holds every word whatever the screen shows, so the test reads pictures of them,
    /// each scrolled into view first, and the last button has to be within reach of a tap there. "Wi-Fi" is left out, since a line may end at its hyphen,
    /// and so is the word after a button's "I", which recognition can read as one word with it ("Ialready" on the iPad).
    func testWelcomeShowsEveryWordWhole() throws {
        continueAfterFailure = true
        let app = launch(route: "welcome", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let headline = app.staticTexts["Your songs, in your key, ready to play."]
        XCTAssertTrue(headline.waitForExistence(timeout: 10), "Welcome did not open")
        try assertShowsWhole(["Your", "songs", "your", "key", "ready", "play"], in: headline, of: app)
        let description = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Charts, a click'")).firstMatch
        try assertShowsWhole(["Charts", "click", "stage", "view", "works", "without", "your", "band", "church", "team"], in: description, of: app)
        try assertShowsWhole(["Get", "started"], in: app.buttons["Get started"], of: app)
        try assertShowsWhole(["invite", "code"], in: app.buttons["I have an invite code"], of: app)
        let signIn = app.buttons["welcome-sign-in"]
        try assertShowsWhole(["have", "account"], in: signIn, of: app)
        XCTAssertTrue(signIn.isHittable, "I already have an account is out of reach")
    }

    /// Issue #407: "At the largest accessibility text size on an iPhone 18 Pro, the Notifications page's "Turn on notifications" row wraps between
    /// words and never splits a word across lines." Before, the row read "Turn on / notification / s". The row is one element whose label holds
    /// every word whatever the screen shows, so the test reads a picture of it. Its words follow whether the simulator has answered the
    /// notifications question: a new one has not, and offers Turn on notifications; the other two rows start with "Notifications", as wide.
    func testNotificationsAccessRowKeepsEveryWordWhole() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        let app = launch(route: "notifications", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let row = app.descendants(matching: .any)["notifications-access"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Notifications did not open")
        let words = Self.words(in: row.label)
        XCTAssertTrue(words.contains("NOTIFICATIONS"), "the row reads \(row.label)")
        try assertShowsWhole(words.sorted(), in: row, of: app)
    }

    /// PLS-172: at the largest text size the sign-in sheet opens at full height and its words and both its buttons show whole, where the
    /// audit's text-clipped check, which the sheet skips, reads them as cut. Each holds every word whatever the screen shows, so the test
    /// reads pictures of them. The words show as the sheet opens and Sign in with Apple starts in reach under them; both buttons show whole
    /// at the scroll's end. "sign-in" is left out: a line may end at its hyphen.
    func testTheSignInSheetShowsEveryWordWhole() throws {
        continueAfterFailure = true
        let app = launch(
            route: "join", extra: ["-plTestSignIn", "ui-whole-words", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let open = app.buttons["Sign in"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "Join did not offer Sign in")
        open.tap()
        let apple = app.buttons["sign-in-apple"]
        let google = app.buttons["sign-in-google"]
        XCTAssertTrue(google.waitForExistence(timeout: 5), "the sign-in sheet did not open")
        // At its short height the words alone filled the sheet and hid both buttons below the screen.
        XCTAssertTrue(apple.isHittable, "Sign in with Apple is in reach as the sheet opens")
        let words = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Use the same sign-in'")).firstMatch
        try assertShowsWhole(["same", "each", "your", "devices", "Apple", "Google", "separate", "accounts"], in: words, of: app)
        // The scroll's end. The sheet's bottom edge sits above the screen's, which assertShowsWhole drags clear of, and on the iPhone 18 Pro
        // the words leave Sign in with Apple's second line under that edge as the sheet opens.
        words.swipeUp()
        try assertShowsWhole(["Sign", "with", "Apple"], in: apple, of: app)
        try assertShowsWhole(["Sign", "with", "Google"], in: google, of: app)
    }

    /// PLS-617: "At every text size, each light theme tile's name in Settings wraps only between words, and the three tiles line up at the top."
    /// Before, the largest text size on an iPad Pro 11-inch showed the middle tile's name as "Fresh evergree / n", and the tiles stood at different
    /// heights as their names took different numbers of lines. A tile's label holds its name whatever the screen shows, so the test reads a picture
    /// of each tile, at every text size and in Dutch at the largest, whose "immergroen" is the longest word a tile names. Tiles that share a row
    /// start at the same height. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen is kept at each size with the tiles in view.
    func testLightThemeTilesKeepTheirNamesWholeAndLineUp() throws {
        continueAfterFailure = true
        let sizes = ["XS", "S", "M", "L", "XL", "XXL", "XXXL", "AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]
        let looks =
            sizes.map { (size: $0, language: [String](), name: $0) }
            + [(size: "AccessibilityXXXL", language: ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL"], name: "AccessibilityXXXL-nl")]
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        for look in looks {
            let app = launch(route: "settings", extra: look.language + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(look.size)"])
            let tiles = ["volt", "evergreen", "sunrise"].map { app.buttons["light-theme-\($0)"] }
            XCTAssertTrue(tiles[0].waitForExistence(timeout: 10), "\(look.name): Settings shows no light theme tiles")
            let top = app.navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? app.frame.minY
            let tabBar = app.tabBars.firstMatch
            let bottom = tabBar.exists && tabBar.isHittable ? tabBar.frame.minY : app.frame.maxY
            // A slow drag from the page's edge brings a tile just under the top bar: a drag that starts on a tile could pick its theme.
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5))
            let reach = app.frame.height * 0.4
            func show(_ tile: XCUIElement) {
                for _ in 0..<8 where tile.frame.minY < top || tile.frame.maxY > bottom {
                    drag(from: edge, by: max(-reach, min(reach, top + 16 - tile.frame.minY)))
                }
            }
            show(tiles[0])
            if let shots { try XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("light-theme-tiles-\(look.name).png")) }
            for (i, a) in tiles.enumerated() {
                for b in tiles[(i + 1)...] where a.frame.minY < b.frame.maxY && b.frame.minY < a.frame.maxY {
                    XCTAssertEqual(
                        a.frame.minY, b.frame.minY, accuracy: 1, "\(look.name): \(a.label) and \(b.label) sit side by side but start at different heights")
                }
            }
            for tile in tiles {
                let words = Self.words(in: tile.label)
                XCTAssertFalse(words.isEmpty, "\(look.name): a tile is labelled \(tile.label)")
                show(tile)
                try assertShowsWhole(words.sorted(), in: tile, of: app)
            }
            app.terminate()
        }
    }

    /// Issue #705: at the largest accessibility text size in Dutch, the iPad sidebar's section names and Settings' Stage mode row title wrap only
    /// between words, on an iPhone 18 Pro and an iPad Pro 11-inch. Before, the iPad sidebar read "Biblioth / eek", "Gereeds / chap" and "Instellin / gen",
    /// and the iPhone's Stage mode row "Podiummodu / s": each is one word wider than its line. Each label holds its word whatever the screen shows,
    /// so the test reads pictures of them, each the first of its two matches, as in the test above. The system names the sidebar in the phone's
    /// language, so the sidebar is the list that holds Instellingen. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen is
    /// kept with each in view.
    func testDutchSidebarAndStageModeTitleKeepTheirWordsWhole() throws {
        continueAfterFailure = true
        let app = launch(
            route: "settings",
            extra: ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let stageMode = app.staticTexts["Podiummodus"].firstMatch
        XCTAssertTrue(stageMode.waitForExistence(timeout: 10), "Settings did not open in Dutch")
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        func keep(_ name: String) throws {
            if let shots { try XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("\(name)-AccessibilityXXXL-nl.png")) }
        }
        if UIDevice.current.userInterfaceIdiom == .pad {
            try keep("sidebar")
            let sidebar = app.collectionViews.containing(.staticText, identifier: "Instellingen").firstMatch
            for name in ["Zondag", "Bibliotheek", "Gereedschap", "Team", "Instellingen"] {
                try assertShowsWhole([name], in: sidebar.staticTexts[name].firstMatch, of: app)
            }
        }
        // A tap on the title, which does nothing, scrolls it into view; a drag from the page could land on a theme tile and pick it.
        stageMode.tap()
        try assertShowsWhole(["Podiummodus"], in: stageMode, of: app)
        try keep("stage-mode-row")
    }

    /// Issue #812: "At Accessibility XXXL on an iPhone, Edit chart's Versions title keeps whole words and Edit as text does not wrap onto three lines or
    /// cover the help text under For everyone." Before, the bar over the chart read "Versi / ons" and "Edit / as / text", over the help text, with the
    /// no recording picked and one picked; chord timing adds no button to them (PLS-767). Each label holds its words whatever the screen shows, so
    /// the test reads pictures of the buttons, each first moved clear of the bar, which would otherwise be in the picture.
    func testPhoneEditChartButtonsKeepTheirWordsWholeClearOfTheHelpText() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's largest text size")
        continueAfterFailure = true
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.praiseToTheLord.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        // An imported song's id is "cho-" and the first 40 letters and digits of its title.
        let songID = "cho-praisetothelordthealmightythekingofcreat"
        // With a recording picked in Listen the song is timed by itself, which adds no button: an Apple Music pick as Listen saves
        // it (a Spotify pick never times a song), given as a launch argument, whose <hex> value the app reads as a property list's data.
        let pick = Data(#"{"id":"placeholder","title":"Praise to the Lord, the Almighty","artist":"Choir","duration":200}"#.utf8)
            .map { String(format: "%02x", $0) }.joined()
        for timing in [false, true] {
            let state = timing ? "a recording picked" : "no recording picked"
            let app = launch(
                route: "song-" + songID,
                extra: [
                    "-plImport", file.path, "-plImportSave", "-plState", "edit=all",
                    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                ]
                    + (timing ? ["-appleMusicTrack." + songID, "<\(pick)>"] : []))
            let hint = app.staticTexts["edit-hint"]
            XCTAssertTrue(hint.waitForExistence(timeout: 15), "Edit chart did not open")
            XCTAssertTrue(hint.label.hasSuffix("Everyone sees it."), "Edit chart did not open for everyone: \(hint.label)")
            let buttons = [(app.buttons["Versions"], ["Versions"]), (app.buttons["Edit as text"], ["Edit", "text"])]
            for (button, words) in buttons {
                XCTAssertTrue(button.exists, "\(words.joined(separator: " ")) is missing with \(state)")
                XCTAssertFalse(button.frame.intersects(hint.frame), "\(button.label) covers the help text with \(state)")
                app.revealAboveTheBar(button)
                try assertShowsWhole(words, in: button, of: app)
                if words == ["Edit", "text"] {
                    let lines = try linesShown(in: button, of: app)
                    XCTAssertLessThan(lines.count, 3, "Edit as text took three lines with \(state): \(lines)")
                }
            }
            app.terminate()
        }
    }

    /// Issue #845: "at every accessibility text size on an iPhone, the row shows Undo, Redo, Revert, the unsaved status, Cancel move and Save whole,
    /// and the help text is in view above the row when Edit chart opens." A row that cuts its words reads "Rev…" and "N…" from Accessibility L
    /// up, and one that floats over the help text hides its last lines at Accessibility XXXL under this hymn's long title. At each accessibility size the test
    /// opens the hymn's Edit chart for everyone and reads pictures of the row's parts, as a label holds its words whatever the screen shows; at the
    /// largest it also starts a move, removes a chord and saves, for Cancel move and the longer status words. With PL_SHOTS_DIR set
    /// (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen is kept at each step.
    func testPhoneEditChartUndoRowKeepsItsWordsWholeClearOfTheHelpText() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is the iPhone's accessibility text sizes")
        continueAfterFailure = true
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.praiseToTheLord.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
        for size in ["AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"] {
            let app = launch(
                route: "song-cho-praisetothelordthealmightythekingofcreat",
                extra: [
                    "-plImport", file.path, "-plImportSave", "-plState", "edit=all", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
                ])
            func keep(_ step: String) throws {
                if let shots { try XCUIScreen.main.screenshot().pngRepresentation.write(to: shots.appendingPathComponent("undo-row-\(step)-\(size).png")) }
            }
            let hint = app.staticTexts["edit-hint"]
            XCTAssertTrue(hint.waitForExistence(timeout: 15), "Edit chart did not open at \(size)")
            XCTAssertTrue(hint.label.hasSuffix("Everyone sees it."), "Edit chart did not open for everyone at \(size): \(hint.label)")
            let (undo, redo, revert, save) = (app.buttons["Undo"], app.buttons["Redo"], app.buttons["Revert"], app.buttons["Save"].firstMatch)
            let status = app.staticTexts["edit-status"]
            // The row's glass reaches 5 points above its tallest part (`editBar`'s padding).
            let rowTop = { [undo, redo, revert, save, status].filter(\.exists).map(\.frame.minY).min().map { $0 - 5 } ?? app.frame.maxY }
            let clear = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in hint.frame.maxY <= rowTop() }, object: nil)
            // One reading asks the app for six frames, which took 4 seconds on a busy Mac: the wait gives it time to read the opened screen
            // more than once.
            XCTAssertEqual(
                XCTWaiter.wait(for: [clear], timeout: 15), .completed,
                "the row lies over the help text at \(size): the text ends at \(hint.frame.maxY), the row starts at \(rowTop())")
            try keep("opened")
            for (part, words) in [(undo, ["Undo"]), (redo, ["Redo"]), (revert, ["Revert"]), (status, ["No", "changes"]), (save, ["Save"])] {
                try assertShowsWhole(words, in: part, of: app)
            }
            guard size == "AccessibilityXXXL" else {
                app.terminate()
                continue
            }

            // Move the chorus's Dm: Cancel move takes the status's place. Then remove it: the status counts a change for everyone.
            let dm = app.staticTexts["chord Dm"].firstMatch
            app.revealAboveTheBar(dm)
            dm.tap()
            XCTAssertTrue(app.buttons["Move to another word"].waitForExistence(timeout: 5), "the chord's menu did not open")
            app.buttons["Move to another word"].tap()
            let cancel = app.buttons["Cancel move"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 5), "the move did not start")
            try keep("moving")
            try assertShowsWhole(["Cancel", "move"], in: cancel, of: app)
            try assertShowsWhole(["Save"], in: save, of: app)
            cancel.tap()
            XCTAssertTrue(status.waitForExistence(timeout: 5), "Cancel move did not end the move")

            dm.tap()
            XCTAssertTrue(app.buttons["Remove chord"].waitForExistence(timeout: 5), "the chord's menu did not open")
            app.buttons["Remove chord"].tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '1 change for everyone'"), object: status)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed, "the chord was not removed: \(status.label)")
            try keep("changed")
            // Not "for" or "as": recognition reads these short words through the bar's glass, with lyrics behind it, as "tor" now and then.
            // A cut status shows on its last word, and a word breaks across the two lines only when it is wider than one.
            try assertShowsWhole(["1", "change", "everyone"], in: status, of: app)
            try assertShowsWhole(["Revert"], in: revert, of: app)

            save.tap()
            XCTAssertEqual(status.label, "Saved as version 1")
            try keep("saved")
            try assertShowsWhole(["Saved", "version", "1"], in: status, of: app)
            app.terminate()
        }
    }

    /// Issue #845, below the accessibility sizes (the test above covers those). Cancel move takes the unsaved status's place in Edit chart's
    /// bottom row while a chord moves: held at its own width it pushes the row past the screen and the whole page gets wider, its margins
    /// narrower and its edges cut, at the default text size and more at XXXL. At XXXL the status, given half the row's free room, reads
    /// "1 change for every…". The test starts a move and checks that the page keeps its margin, Save stays on screen and Cancel move shows
    /// whole; then it cancels the move, removes the chord and reads the status.
    func testPhoneEditChartBottomRowStaysInsideTheScreenAndWholeAtStandardSizes() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPhone's width is the one the row did not fit")
        continueAfterFailure = true
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.praiseToTheLord.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        for size in ["L", "XXXL"] {
            let app = launch(
                route: "song-cho-praisetothelordthealmightythekingofcreat",
                extra: [
                    "-plImport", file.path, "-plImportSave", "-plState", "edit=all", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
                ])
            let hint = app.staticTexts["edit-hint"]
            XCTAssertTrue(hint.waitForExistence(timeout: 15), "Edit chart did not open at \(size)")
            let margin = hint.frame.minX
            let dm = app.staticTexts["chord Dm"].firstMatch
            app.revealAboveTheBar(dm)
            dm.tap()
            XCTAssertTrue(app.buttons["Move to another word"].waitForExistence(timeout: 5), "the chord's menu did not open")
            app.buttons["Move to another word"].tap()
            let cancel = app.buttons["Cancel move"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 5), "the move did not start")
            XCTAssertEqual(hint.frame.minX, margin, accuracy: 0.5, "the page's margin changed while the chord moves at \(size)")
            XCTAssertLessThanOrEqual(app.buttons["Save"].firstMatch.frame.maxX, app.frame.maxX, "Save runs off the screen at \(size)")
            try assertShowsWhole(["Cancel", "move"], in: cancel, of: app)
            cancel.tap()

            let status = app.staticTexts["edit-status"]
            XCTAssertTrue(status.waitForExistence(timeout: 5), "Cancel move did not end the move at \(size)")
            dm.tap()
            XCTAssertTrue(app.buttons["Remove chord"].waitForExistence(timeout: 5), "the chord's menu did not open")
            app.buttons["Remove chord"].tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '1 change for everyone'"), object: status)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed, "the chord was not removed: \(status.label)")
            // Not "for": recognition reads it through the bar's glass as "tor" now and then (the test above).
            try assertShowsWhole(["1", "change", "everyone"], in: status, of: app)
            app.terminate()
        }
    }
}
