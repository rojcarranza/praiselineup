import Vision
import XCTest

/// Pages that stay inside the screen's or their column's edges at the largest text size, with every word whole.
extension AccessibilityAuditTests {
    /// PREB-49: "At the largest system text size on every iPhone, the lineup editor's page fits the screen's width whatever sections
    /// a song has, so the date, badge and song rows show whole." The default size gives the page's two edges. At the largest, with a
    /// song of more sections than a row names, the date, the badge, the buttons and every row stay inside them, and the song's long title shows to its last word.
    func testLineupEditorKeepsItsEdgesAtTheLargestTextSize() throws {
        let songFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try Self.praiseToTheLord.write(to: songFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: songFile) }

        // The leader adds the song and changes the key, tempo and note of the one before it at the default size, and the page opens with them at the largest. With that row above it, a title that left its height to the row lost its last word on an iPhone 18 Pro, though the row's frame was the same.
        let opened = launch(route: "lineup-editor", extra: ["-plImport", songFile.path, "-plImportSave"])
        XCTAssertTrue(opened.buttons["Add from library"].waitForExistence(timeout: 10), "the lineup editor did not open")
        let page = opened.buttons["Add from library"].frame
        opened.buttons["Add from library"].tap()
        let offered = importedSongRow(in: opened, searching: "King of Creation")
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
        // The left margin: on an iPad the right one lies beside the split view's divider, which on iOS 27.3 takes a drag that starts within 9 points of it, so the page stays where it is.
        let top = app.coordinate(withNormalizedOffset: .zero)
        let start = top.withOffset(CGVector(dx: page.minX - 8, dy: app.frame.height * 0.7))
        let end = top.withOffset(CGVector(dx: page.minX - 8, dy: app.frame.height * 0.25))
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
        let app = launch(
            route: "song-grace", extra: ["-plState", "lyricsOnly=1,key=A", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Not the team key. Back to G"].waitForExistence(timeout: 10), "the song did not open in another key")
        let shown = try wordsOnScreen()
        XCTAssertTrue(shown.contains("Grace"), "the song's title was cut; the screen showed: \(shown)")
        // The picture can join the badge's last words ("backto G" on an iPad Pro 11), so the spaces between them are not compared; a cut badge still lacks the key.
        XCTAssertTrue(shown.filter { !$0.isWhitespace }.contains("backtoG"), "the badge was cut; the screen showed: \(shown)")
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
            let page = app.scrollViews.containing(.button, identifier: "Start stage mode").firstMatch
            let date = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday '")).firstMatch
            let ring = app.descendants(matching: .any)["0 of 5 songs ready"].firstMatch
            let rows = songRows(on: page)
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
            let top = app.coordinate(withNormalizedOffset: .zero)
            let from = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.8))
            let to = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.2))
            for _ in 0..<12 where !missing.isEmpty {
                let shownNow = try wordsShown(in: page)
                missing = missing.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTAssertTrue(missing.isEmpty, "the column never showed these words whole: \(missing)")
        }
    }

    /// This Sunday's song rows, read inside its page: on an iPad the song open beside it has its own "song-" buttons (its dock, and
    /// Draw, Listen and Edit chart in its bar), which a count across the whole screen took for rows.
    private func songRows(on page: XCUIElement) -> [XCUIElement] {
        page.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).allElementsBoundByIndex
    }

    /// This Sunday's column as the page lays it out. Its bar runs under the sidebar where the sidebar shows, so the sidebar gives the left edge there.
    private func sundayColumn(in app: XCUIApplication) -> (left: CGFloat, right: CGFloat) {
        let bar = app.navigationBars["This Sunday"].frame
        let sidebar = app.collectionViews["Sidebar"]
        return (sidebar.exists ? max(bar.minX, sidebar.frame.maxX) : bar.minX, bar.maxX)
    }

    /// Issue #1119: "On an iPad Pro 11 at Accessibility XXXL with a song open, the Library's All / Church / Songbook control shows
    /// Songbook whole, not cut at the column's edge." The chips are now libraries, and a library's own control is A to Z / Recently added,
    /// so the test keeps the intent there: upright, the Library stays beside the song in a narrow column, and each button of that control
    /// stands inside the screen and the search field's end, as tall as A to Z, which holds one line.
    /// With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild), the screen is kept.
    func testLibraryFiltersStayWholeInTheirColumnAtTheLargestTextSize() throws {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation = .portrait
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = launch(route: pad ? "song-grace" : "library", extra: pad ? largest : largest + ["-plState", "groups=2"])
        defer { app.terminate() }
        if !pad {
            let mine = app.descendants(matching: .any)["library-Mine"].firstMatch
            XCTAssertTrue(mine.waitForExistence(timeout: 15), "the Library did not list its libraries")
            mine.tap()
        }
        let ownSearch = NSPredicate(format: "placeholderValue BEGINSWITH 'Search ' AND placeholderValue != 'Search all libraries'")
        let search = app.textFields.matching(ownSearch).firstMatch
        // A cold launch on a busy Mac can take longer than 10 seconds to show the song page (testDockGrowsWithSystemTextSize).
        XCTAssertTrue(search.waitForExistence(timeout: 30), pad ? "the Library did not stay beside the song" : "the library did not open")
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            let name = pad ? "library-filters-beside-a-song.png" : "library-filters.png"
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent(name))
        }
        let all = app.buttons["A to Z"].firstMatch
        for name in ["A to Z", "Recently added"] {
            let filter = app.buttons[name].firstMatch
            XCTAssertTrue(filter.waitForExistence(timeout: 5), "the library did not show \(name)")
            XCTAssertGreaterThanOrEqual(filter.frame.minX, app.frame.minX, "\(name) starts past the screen's edge: \(filter.frame)")
            XCTAssertLessThanOrEqual(filter.frame.maxX, search.frame.maxX + 1, "\(name) runs past the column's edge at \(search.frame.maxX): \(filter.frame)")
            XCTAssertEqual(filter.frame.height, all.frame.height, accuracy: 2, "\(name) broke across lines")
        }
    }

    /// PREB-51: "With a team of any size at the default text size, This Sunday's ready card keeps its avatars, count and Edit team inside
    /// the column, so the page stays within the screen's edges." The old row broke the count's word from 6 or 7 people and passed the
    /// edges from 9 or 10, depending on the device, so these teams stand past both; the member's has no Edit team to make room for. Five, the
    /// size the design draws, keeps its one line. The count's label holds its words whole even where the picture breaks one, so a picture decides.
    func testSundayKeepsATeamOfAnySizeInsideItsColumnAtTheDefaultTextSize() throws {
        for state in ["team=5", "team=7", "team=14", "team=40", "team=14,me=member"] {
            let app = launch(route: "sunday", extra: ["-plState", state])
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
            let rows = songRows(on: page)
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
            let app = launch(
                route: page.route, extra: ["-plState", page.state, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            XCTAssertTrue(app.staticTexts[page.title].firstMatch.waitForExistence(timeout: 10), "\(page.route) did not open")
            // An iPad's sidebar lists the same song, so the song's page is the scroll view furthest right that holds its title.
            let scroll = try XCTUnwrap(
                app.scrollViews.containing(.staticText, identifier: page.title).allElementsBoundByIndex.max { $0.frame.minX < $1.frame.minX })
            let title = scroll.staticTexts[page.title]
            // The song page's margin on each side (SongChartPane).
            let margin: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 32 : 20
            let left = title.frame.minX
            let right = app.frame.maxX - margin
            var texts: [XCUIElementSnapshot] = []
            func walk(_ element: XCUIElementSnapshot) {
                if element.elementType == .staticText { texts.append(element) }
                element.children.forEach(walk)
            }
            walk(try scroll.snapshot())
            XCTAssertGreaterThan(texts.count, 20, "\(page.state): the chart did not show")
            for text in texts {
                // A repeat's or carried-on row is one element over a tag, a sign and a word, and its frame is rounded out to whole points.
                let slack: CGFloat = ["chart-repeat", "chart-continued"].contains(text.identifier) ? 1.5 : 0.5
                XCTAssertGreaterThanOrEqual(text.frame.minX, left - slack, "\(page.route) \(page.state): \"\(text.label)\" starts past the page's margin")
                XCTAssertLessThanOrEqual(text.frame.maxX, right + slack, "\(page.route) \(page.state): \"\(text.label)\" ends past the page's margin")
            }
            let shown = try wordsOnScreen()
            for words in page.meter { XCTAssertTrue(shown.contains(words), "\(words) was cut; the screen showed: \(shown)") }
        }
    }

    /// PREB-55: the chart stops short of a size set by hand when a word would not fit, so the Display sheet says the size it draws at,
    /// A+ stops there, and the first A− makes the chart smaller.
    func testDisplaySheetSaysTheSizeTheChartDraws() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad's column holds the word at this size")
        let app = launch(
            route: "song-well",
            extra: ["-plState", "fit=0,size=30,sheet=display", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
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
        let from = top.withOffset(CGVector(dx: page.frame.minX + 6, dy: page.frame.height * 0.8))
        let to = top.withOffset(CGVector(dx: page.frame.minX + 6, dy: page.frame.height * 0.2))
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
                let app = launch(
                    route: "schedule", extra: ["-plState", "me=\(identity)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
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
                let from = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.8))
                let to = top.withOffset(CGVector(dx: left + 6, dy: page.frame.height * 0.2))
                for _ in 0..<20 where !missing.isEmpty {
                    let shownNow = try wordsShown(in: page)
                    missing = missing.filter { word in !shownNow.contains { Self.reads($0, as: word) } }
                    from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
                }
                XCTAssertTrue(missing.isEmpty, "the Schedule never showed these words whole: \(missing)")
            }
        }
    }
}
