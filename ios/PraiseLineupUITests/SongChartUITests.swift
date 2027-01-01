// the click's bar hiding into the Click button and coming back, a drummer's tempo panel folding into its strip, chart
// lines breaking between words (Holy, Holy, Holy at the default size in lyrics-only mode and at the accessibility
// text sizes), a leader's own song opening Listen and Edit chart from its bar, and the menu that holds what the bar has no room for
//
// key change and click through the dock

import XCTest

/// Intent (captain's plan PRE-9, piece 2 done-when): "key change in two taps" and "the click starts in one tap at the
/// song's tempo". Drives the real song screen of Amazing Grace (team key G, 72 bpm) through the dock.
final class SongChartUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchGrace(extra: [String] = []) -> XCUIApplication {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "song-grace", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"] + extra, freshRoot: true))
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 10), "the dock did not show the song's key")
        return app
    }

    func testKeyChangesInTwoTaps() {
        let app = launchGrace()
        app.buttons["Key, G"].tap()  // tap 1: the Key sheet
        XCTAssertTrue(app.buttons["A"].appears(within: 5))
        app.buttons["A"].tap()  // tap 2: the new key
        XCTAssertTrue(
            app.buttons["Not the team key. Back to G"].appears(within: 5),
            "the chart did not say it left the team key")
        XCTAssertTrue(app.buttons["Key, A"].appears(within: 5), "the dock did not show the new key")
        // The chart itself transposed: G7 over "grace" became A7 (each segment reads "chord <name> <lyric>").
        let segments = app.descendants(matching: .any)
        XCTAssertTrue(
            segments.matching(NSPredicate(format: "label BEGINSWITH 'chord A7 '")).firstMatch.appears(within: 5),
            "no chord A7 in the chart after choosing A")
        XCTAssertFalse(segments.matching(NSPredicate(format: "label BEGINSWITH 'chord G7 '")).firstMatch.exists, "a G7 is still on the chart")

        // Close the sheet, then the badge takes the chart back to the team key in one tap.
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        app.buttons["Not the team key. Back to G"].tap()
        XCTAssertTrue(app.buttons["Key, G"].appears(within: 5))
        app.terminate()
    }

    /// Intent (issue #766, the bug this fixes): We Three Kings is written in E minor, and its chart showed every chord moved to C minor while the Key button read Em.
    /// The chart, the Key button and the Key sheet name the same minor key, as written and after a half step up.
    func testASongInEMinorShowsItsChordsAsWrittenAndItsKeyInMinor() {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "song-three-kings", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"], freshRoot: true))
        XCTAssertTrue(app.buttons["Key, Em"].appears(within: 10), "the dock did not show the song's key")
        let segments = app.descendants(matching: .any)
        func chord(_ name: String) -> XCUIElement { segments.matching(NSPredicate(format: "label BEGINSWITH %@", "chord \(name) ")).firstMatch }
        XCTAssertTrue(chord("B7").appears(within: 5), "the chart does not show its written B7")
        XCTAssertFalse(chord("G7").exists, "the chart moved B7 to G7")

        app.buttons["Key, Em"].tap()
        let chartKey = app.buttons["Em, chart key"]
        XCTAssertTrue(chartKey.appears(within: 5), "the Key sheet does not offer Em as the chart's key")
        XCTAssertTrue(chartKey.isSelected, "the Key sheet does not show Em chosen")
        app.buttons["½ step up"].tap()
        XCTAssertTrue(app.buttons["Key, Fm"].appears(within: 5), "the half step did not reach the dock as Fm")
        // The chart's chords are buttons named for their chord too; of the Fm buttons only the sheet's key can be chosen.
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label == 'Fm' AND selected == true")).firstMatch.exists, "the Key sheet does not show Fm chosen")
        XCTAssertTrue(chord("C7").appears(within: 5), "the chart did not move B7 to C7")
        app.terminate()
    }

    /// Intent (issue #782, the bug this fixes): a key chosen for We Three Kings (in E minor) before the Key sheet offered minor keys was saved as "G".
    /// The chart played it in G minor while the Key button read G; the Key button, the chart and the Key sheet now name the same key, Gm.
    func testAKeySavedAsAMajorNameOnASongInEMinorReadsAsTheMinorKeyItPlays() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "song-three-kings", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "key=G",
                ], freshRoot: true))
        XCTAssertTrue(app.buttons["Key, Gm"].appears(within: 10), "the dock does not name the key the chart plays")
        let segments = app.descendants(matching: .any)
        XCTAssertTrue(
            segments.matching(NSPredicate(format: "label BEGINSWITH %@", "chord D7 ")).firstMatch.appears(within: 5), "the chart is not in G minor")

        app.buttons["Key, Gm"].tap()
        XCTAssertTrue(app.buttons["Em, chart key"].appears(within: 5), "the Key sheet does not offer the minor keys")
        // The chart's chords are buttons named for their chord too; of the Gm buttons only the sheet's key can be chosen.
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label == 'Gm' AND selected == true")).firstMatch.exists, "the Key sheet does not show Gm chosen")
        app.terminate()
    }

    /// Intent (issue #1001, the bug this fixes): players write the minor keys on C sharp and G sharp as C♯m and G♯m. A key saved for We Three Kings
    /// (in E minor) as D♭m read D♭m on the Key button and Key sheet and spelled the chart's B7 as A♭7; they now read C♯m, G♯7, and G♯m five half steps down.
    func testAKeyOnCSharpOrGSharpOnASongInEMinorIsNamedAndSpelledWithSharps() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "song-three-kings", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "key=Dbm",
                ], freshRoot: true))
        XCTAssertTrue(app.buttons["Key, C♯m"].appears(within: 10), "the dock does not name the key as C♯m")
        let segments = app.descendants(matching: .any)
        func chord(_ name: String) -> XCUIElement { segments.matching(NSPredicate(format: "label BEGINSWITH %@", "chord \(name) ")).firstMatch }
        XCTAssertTrue(chord("G♯7").appears(within: 5), "the chart's B7 is not spelled from C sharp")
        XCTAssertFalse(chord("A♭7").exists, "the chart is spelled from D flat")

        app.buttons["Key, C♯m"].tap()
        // The chart's chords are buttons named for their chord too; of those only the sheet's key can be chosen.
        func chosen(_ key: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", key)).firstMatch }
        XCTAssertTrue(chosen("C♯m").appears(within: 5), "the Key sheet does not show C♯m chosen")
        XCTAssertFalse(app.buttons["D♭m"].exists, "the Key sheet offers D♭m")
        for _ in 0..<5 { app.buttons["½ step down"].tap() }
        XCTAssertTrue(app.buttons["Key, G♯m"].appears(within: 5), "five half steps down from C♯m did not reach the dock as G♯m")
        XCTAssertTrue(chosen("G♯m").exists, "the Key sheet does not show G♯m chosen")
        XCTAssertFalse(app.buttons["A♭m"].exists, "the Key sheet offers A♭m")
        XCTAssertTrue(chord("D♯7").appears(within: 5), "the chart's B7 is not spelled from G sharp")
        app.terminate()
    }

    /// PLS-64 piece one, the captain's ask: a Listen button on the song page that opens the song in their own Spotify. The sheet offers
    /// Open in Spotify and keeps a pasted Spotify link for the song on the device. The Spotify app itself is not driven.
    func testListenSheetKeepsAPastedLink() throws {
        let app = launchGrace()
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"]
        func shot(_ name: String) {
            guard let shots else { return }
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
        }
        shot("song-after")
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].appears(within: 5), "Listen did not open its sheet")
        shot("listen-sheet")
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("not a link")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["listen-save"], within: 5), "Listen did not come to rest above the keyboard")
        app.buttons["listen-save"].tap()
        XCTAssertTrue(app.staticTexts["That is not a Spotify link."].appears(within: 5))
        // Close asks about words that are not saved; once they are discarded a fresh sheet has an empty field.
        app.buttons["Close"].tap()
        let asks = app.alerts["Discard your changes?"]
        XCTAssertTrue(asks.appears(within: 5), "Close did not ask about the words that are not saved")
        asks.buttons["Discard changes"].tap()
        XCTAssertTrue(asks.waitForNonExistence(timeout: 5))
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].appears(within: 5))
        XCTAssertEqual(field.value as? String, field.placeholderValue, "the discarded words came back")
        field.tap()
        field.typeText("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=abc")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["listen-save"], within: 5), "Listen did not come to rest above the keyboard")
        app.buttons["listen-save"].tap()
        XCTAssertTrue(app.buttons["listen-forget"].appears(within: 5), "the pasted link was not kept")
        shot("listen-saved")
        app.buttons["Close"].tap()
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-forget"].appears(within: 5), "the link was not remembered when the sheet reopened")
        app.buttons["listen-forget"].tap()
        XCTAssertTrue(app.buttons["listen-save"].appears(within: 5))
        app.terminate()
    }

    /// A launch with a data root of its own (as every UI test launches) starts with no pasted Spotify link, so a run that ended
    /// before its Forget leaves the next launch's Listen sheet with its empty field (a leftover link failed the test above).
    func testALaunchFromAnEmptyStoreForgetsAPastedLink() {
        var app = launchGrace()
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].appears(within: 5), "Listen did not open its sheet")
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC")
        XCTAssertTrue(app.standsAboveKeys(app.buttons["listen-save"], within: 5), "Listen did not come to rest above the keyboard")
        app.buttons["listen-save"].tap()
        XCTAssertTrue(app.buttons["listen-forget"].appears(within: 5), "the pasted link was not kept")
        app.terminate()
        app = launchGrace()
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].appears(within: 5), "Listen did not open its sheet after the second launch")
        XCTAssertTrue(app.textFields.firstMatch.exists, "the pasted link outlived a launch from an empty store")
        XCTAssertFalse(app.buttons["listen-forget"].exists, "the sheet still offers to forget a link")
        app.terminate()
    }

    /// Intent (PLS-585 part 2): with Columns on Auto and Fit to screen on, a song page takes two columns on a phone; a song set to 1 keeps one,
    /// one set to 2 keeps two, and with Fit to screen off the chart is one scrolling column. Holy, Holy, Holy's section names stand at the head
    /// of their columns, so the places they start at count the columns the page draws.
    func testSongPageDrawsTwoColumnsOnAutoAndOneWithFitOff() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad's Auto takes up to three columns")
        for (state, columns) in [("", 2), ("columns=2", 2), ("columns=1", 1), ("fit=0,size=24", 1)] {
            var arguments: [String] = ["-plRoute", "song-holy", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"]
            if !state.isEmpty { arguments += ["-plState", state] }
            let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
            XCTAssertTrue(app.buttons["Key, D"].appears(within: 10), "the song did not open for \(state)")
            XCTAssertTrue(app.staticTexts.matching(identifier: "chart-section-name").firstMatch.appears(within: 5))
            let starts = Set(app.staticTexts.matching(identifier: "chart-section-name").allElementsBoundByIndex.map { Int($0.frame.minX.rounded()) })
            XCTAssertEqual(starts.count, columns, "the song page drew \(starts.count) columns for \"\(state)\", at \(starts.sorted())")
            app.terminate()
        }
    }

    /// PREB-43: "On an iPad, a chart line that needs a second row breaks between words at any text size and in lyrics-only mode, so
    /// "Lord God Almighty!" never shows as "Lord God Al / mighty!" and "adore Thee" never as "a / dore Thee"". Holy, Holy, Holy has four
    /// words with a chord inside them, and each side of such a word reports its own frame, so the two must end on the same row. A line
    /// on one row reads as whole segments and a wrapped line word by word, so each side is matched by how its text ends or starts.
    func testChartLinesBreakBetweenWords() throws {
        let words = [("Al", "mighty!"), ("Trini", "ty!"), ("a", "dore"), ("a", "round")]
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        // Lyrics only at the default size, where the iPad Pro 11 broke words, then the text sizes where they broke with chords; both orientations on an iPad.
        let states: [(category: String, lyricsOnly: Bool, landscape: Bool)] =
            [
                ("Large", true, false), ("AccessibilityL", false, false), ("AccessibilityXXXL", false, false), ("AccessibilityXXXL", true, false),
            ] + (isPad ? [("Large", true, true), ("AccessibilityXXXL", false, true)] : [])
        defer { XCUIDevice.shared.orientation = .portrait }
        var wrapped = false
        for state in states {
            XCUIDevice.shared.orientation = state.landscape ? .landscapeLeft : .portrait
            var found: Set<String> = []
            // At the larger sizes the chart is paged, and a launch shows one page.
            for page in 0...5 where found.count < words.count {
                let app = launch(
                    LaunchScenario(
                        arguments: [
                            "-plRoute", "song-holy", "-myPart", "Chords", "-smallestTextSize", "14",
                            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(state.category)",
                            "-plState", "page=\(page)" + (state.lyricsOnly ? ",lyricsOnly=1" : ""),
                        ], freshRoot: true))
                XCTAssertTrue(app.buttons["Key, D"].appears(within: 30), "the song did not open")
                let texts = try chartTexts(app)
                // A line on one row keeps the head of such a word inside a longer text, so a text that is only the head comes from a wrapped line.
                wrapped = wrapped || texts.contains { text in words.contains { $0.0 == text.lyric } }
                for (text, next) in zip(texts, texts.dropFirst()) {
                    for (head, tail) in words where (text.lyric == head || text.lyric.hasSuffix(" \(head)")) && next.lyric.hasPrefix(tail) {
                        found.insert(head + tail)
                        XCTAssertEqual(text.bottom, next.bottom, accuracy: 1, "\(head) / \(tail) broke across rows at \(state)")
                    }
                }
                app.terminate()
            }
            XCTAssertEqual(found, Set(words.map { $0.0 + $0.1 }), "the chart did not show all four words at \(state)")
        }
        XCTAssertTrue(wrapped, "no line with a chord inside a word needed a second row, so this run proved nothing")
    }

    /// Intent (#1047, the owner's goal): on an iPhone at Accessibility XXXL every line of a paged song chart stands clear of the page dots, as it
    /// does at Accessibility XXL. At XXXL four of Amazing Grace's 13 pages held a verse's name and one line wrapped into three rows, and the
    /// lowest row stood behind the dots; at XXL and XXXL Come Thou Fount's credits ran on under them from its last line. On an iPad Pro 11 at XXL
    /// with the Song order line shown (the owner's goal once the line showed for everyone), page 1 of Amazing Grace ran 27 pt behind the dots:
    /// the chart wrapped a line the fit had counted on one row. On every page shown, each text of the chart must end above the dots; a chart
    /// that scrolls has none.
    func testEveryLineOfAPagedChartStandsClearOfThePageDots() throws {
        var pagedSomewhere: Set<String> = []
        let songs = [("grace", "Amazing Grace", "Words: John Newton (1779)"), ("fount", "Come Thou Fount", "Words: Robert Robinson (1758)")]
        for (song, title, credit) in songs {
            for size in ["AccessibilityM", "AccessibilityXXL", "AccessibilityXXXL"] {
                let app = launch(
                    LaunchScenario(
                        arguments: [
                            "-plRoute", "song-\(song)", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14",
                            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
                            // With the Songbook switch off, an Add to my songs button stands above a Songbook song's chart (PLS-923). Its height leaves
                            // these two charts' pages too short for their lines at XXL and XXXL, so they scroll and no page dots show to stand clear of.
                            // The Song order line stands above the pages, as a person sees it by default; the simulator keeps its switch between runs.
                            "-showStarterSongs", "1", "-songOrder", "YES",
                        ], freshRoot: true))
                let markers = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'chart-section-name', 'chart-continued'}"))
                XCTAssertTrue(markers.firstMatch.appears(within: 10), "\(title)'s chart did not show at \(size)")
                let pager = app.collectionViews.matching(NSPredicate(format: "label BEGINSWITH 'Chart page '")).firstMatch
                guard pager.exists, let count = Int(pager.label.split(separator: " ").last ?? "") else {
                    XCTAssertFalse(app.pageIndicators.firstMatch.exists, "\(title)'s chart scrolls at \(size), yet page dots show")
                    app.terminate()
                    continue
                }
                pagedSomewhere.insert(song)
                let margin = app.staticTexts[title].frame.minX
                for page in 1...count {
                    if page > 1 { pager.swipeLeft() }
                    // A page has come to rest once its label names it and a section's name, the name carried on from the page before, or
                    // the credits, which can stand on a page of their own, stand at its left margin. Each check reads the chart in one
                    // snapshot: on a busy Mac a query takes a second or two, and a query per text outlasted the wait.
                    let screenWidth = app.windows.firstMatch.frame.maxX
                    let resting = NSPredicate { _, _ in
                        guard let chart = try? pager.snapshot(), chart.label.hasPrefix("Chart page \(page) of ") else { return false }
                        return Self.contains(chart) { text in
                            // The credits stand in the last page's narrow column beside Your progress, not at the margin, so they have come to
                            // rest once the whole of them is on the screen.
                            (["chart-section-name", "chart-continued"].contains(text.identifier) && abs(text.frame.minX - margin) < 1)
                                || (text.label == credit && text.frame.minX >= margin - 1 && text.frame.maxX <= screenWidth)
                        }
                    }
                    XCTAssertEqual(
                        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: resting, object: nil)], timeout: 20), .completed,
                        "page \(page) of \(count) of \(title) did not come to rest at \(size)")
                    let dots = app.pageIndicators.firstMatch.frame
                    let lowest = try lowestChartText(app)
                    XCTAssertGreaterThan(lowest.bottom, 0, "no text of \(title)'s chart shows on page \(page) of \(count) at \(size)")
                    XCTAssertLessThanOrEqual(
                        lowest.bottom, dots.minY,
                        "\(title) at \(size), page \(page) of \(count): \"\(lowest.label)\" ends at \(lowest.bottom), behind the page dots from \(dots.minY)")
                }
                app.terminate()
            }
        }
        XCTAssertEqual(pagedSomewhere, ["grace", "fount"], "a chart never paged, so this run proved less than it should")
    }

    private static func contains(_ element: XCUIElementSnapshot, where match: (XCUIElementSnapshot) -> Bool) -> Bool {
        match(element) || element.children.contains { contains($0, where: match) }
    }

    /// The text of the chart's page on the screen that ends lowest, the credits included: the paged chart holds its texts, and the pages beside
    /// the one shown stand off the screen.
    private func lowestChartText(_ app: XCUIApplication) throws -> (label: String, bottom: CGFloat) {
        let screen = app.windows.firstMatch.frame
        var lowest: (label: String, bottom: CGFloat) = ("", 0)
        func walk(_ element: XCUIElementSnapshot, inChart: Bool) {
            let chart = inChart || element.elementType == .collectionView && element.label.hasPrefix("Chart page ")
            let f = element.frame
            if chart, element.elementType == .staticText, f.minX >= screen.minX, f.maxX <= screen.maxX, f.maxY > lowest.bottom {
                lowest = (element.label, f.maxY)
            }
            for child in element.children { walk(child, inChart: chart) }
        }
        walk(try app.snapshot(), inChart: false)
        return lowest
    }

    /// Every chart text on the page in reading order: its lyric, without the chord it reads first, and where its text ends. A wrapped line's
    /// chord is a button hidden from VoiceOver, as its word speaks it; the test's tree still holds it, on some launches with its name as a
    /// text inside. When the chord's frame starts a fraction of a point above its word's, that text comes between the two sides of the word
    /// ("a", "D", "round"), so no button is read.
    private func chartTexts(_ app: XCUIApplication) throws -> [(lyric: String, bottom: CGFloat)] {
        var texts: [(lyric: String, bottom: CGFloat)] = []
        func walk(_ element: XCUIElementSnapshot) {
            if element.elementType == .button { return }
            if element.elementType == .staticText {
                let lyric = element.label.replacingOccurrences(of: "^chord \\S+ ", with: "", options: .regularExpression)
                texts.append((lyric.trimmingCharacters(in: .whitespaces), element.frame.maxY))
            }
            element.children.forEach(walk)
        }
        walk(try app.snapshot())
        return texts
    }

    /// PRE-9 piece 2: "the click starts in one tap at the song's tempo". PLS-31 (captain): "I want a way to autohide the panel of metronome
    /// where you configure the tempo / bpm. My goal is to not occupied much the song and lyrics", built as the approved plan A: the bar floats
    /// over the chart, hides into the Click button 3 seconds after the count-in or the last touch on it, and a tap on that button brings it back.
    func testClickStartsInOneTapAndItsBarHidesIntoTheClickButton() {
        let app = launchGrace()
        let pages = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page '")).firstMatch
        // The chart's first section name stands for its fit: its place and size follow the chart's text size. A chord would not do:
        // once the count-in ends the chord playing is lit on a pill that grows outward, and its frame takes in the pill.
        let heading = app.staticTexts.matching(identifier: "chart-section-name").firstMatch
        XCTAssertTrue(heading.appears(within: 5), "the chart did not show")
        let fit = (pages: pages.exists ? pages.label : nil, heading: heading.frame)

        app.buttons["Click"].tap()
        let stop = app.buttons["Stop click"]
        XCTAssertTrue(stop.appears(within: 5), "the metronome bar did not appear")
        XCTAssertTrue(
            app.otherElements["72 beats per minute"].exists || app.staticTexts["72 beats per minute"].exists,
            "the click did not start at the song's 72 bpm")
        XCTAssertTrue(app.buttons["Tap tempo"].exists)
        XCTAssertTrue(app.buttons["Auto-scroll"].exists)
        // The bar floats over the chart: the chart keeps its pages and its text size.
        XCTAssertEqual(pages.exists ? pages.label : nil, fit.pages, "the chart's pages changed when the click started")
        XCTAssertEqual(heading.frame, fit.heading, "the chart moved or changed size when the click started")

        // After the count-in and 3 seconds the bar hides by itself, and the Click button shows the tempo.
        XCTAssertTrue(stop.waitForNonExistence(timeout: 12), "the bar did not hide by itself")
        XCTAssertTrue(app.buttons["Click, 72"].exists, "the Click button did not show the tempo while the bar was hidden")
        XCTAssertEqual(heading.frame, fit.heading, "the chart moved when the bar hid")

        // A tap on the Click button brings the bar back, and each touch on the bar starts its 3 seconds again: touches over 5
        // seconds keep it up. Nothing waits between two touches: with a second's wait there, a busy Mac put 3.4 seconds between
        // them, and the bar rightly hid.
        app.buttons["Click, 72"].tap()
        XCTAssertTrue(stop.appears(within: 5), "a tap on the Click button did not bring the bar back")
        let back = Date()
        var tempo = 72
        while Date().timeIntervalSince(back) < 5 {
            app.buttons["Faster"].tap()
            tempo += 1
        }
        XCTAssertTrue(stop.exists, "the bar hid within 3 seconds of a touch")
        // It hides again, and the Click button shows the tempo you now hear.
        XCTAssertTrue(stop.waitForNonExistence(timeout: 6), "the bar did not hide after the last touch")
        XCTAssertTrue(app.buttons["Click, \(tempo)"].exists, "the Click button did not show the new tempo")

        // With the bar back, its pause stops the click and the bar goes.
        app.buttons["Click, \(tempo)"].tap()
        XCTAssertTrue(stop.appears(within: 5))
        stop.tap()
        XCTAssertTrue(app.buttons["Click"].appears(within: 5), "the Click button did not go back to its icon")
        XCTAssertTrue(app.buttons["Tap tempo"].waitForNonExistence(timeout: 5), "the metronome bar stayed after stopping the click")
        app.terminate()
    }

    /// Intent (issue #1022): a drummer's tempo panel on the song page shows the song's feel at its top left, beside Show chords, Sound
    /// and Display, as the design's tempo panel draws it. The panel has no title, and the feel showed only under a title.
    func testTheDrummersPanelShowsTheSongsFeelBesideItsButtons() throws {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "song-grace", "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14",
                    "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
                ], freshRoot: true))
        let panel = app.descendants(matching: .any)["tempo-panel"]
        XCTAssertTrue(panel.appears(within: 10), "the drummer's tempo panel did not show")
        // Amazing Grace's feel in the sample church.
        let feel = panel.staticTexts["Cross-stick waltz · drums out verse 3"]
        XCTAssertTrue(feel.exists, "the drummer's tempo panel shows no feel line")
        let showChords = panel.buttons["Show chords"]
        XCTAssertTrue(showChords.exists, "the drummer's tempo panel has no Show chords")
        XCTAssertLessThanOrEqual(feel.frame.maxX, showChords.frame.minX, "the feel at \(feel.frame) is not left of Show chords at \(showChords.frame)")
        XCTAssertTrue(
            feel.frame.minY < showChords.frame.maxY && feel.frame.maxY > showChords.frame.minY,
            "the feel at \(feel.frame) is not on the row of Show chords at \(showChords.frame)")
        app.terminate()
    }

    /// PLS-31 (captain), the drummer's half of the approved plan: while the click plays, the drummer's tempo panel folds into a strip of
    /// the beat blocks, the tempo and stop by the same rule as the click's bar; a tap on the strip opens the full panel, and the full
    /// panel shows when the click is stopped.
    func testDrummerPanelFoldsIntoAStripWhileTheClickPlays() {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "song-grace", "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14"], freshRoot: true))
        let start = app.buttons["Start click"]
        let stop = app.buttons["Stop click"]
        let tap = app.buttons["Tap tempo"]
        XCTAssertTrue(start.appears(within: 10), "the drummer's tempo panel did not show")

        start.tap()
        XCTAssertTrue(stop.appears(within: 5), "the click did not start")
        XCTAssertTrue(tap.exists, "the full panel did not stay while the click counted in")
        XCTAssertTrue(tap.waitForNonExistence(timeout: 12), "the panel did not fold by itself")
        let strip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tempo panel, '")).firstMatch
        XCTAssertTrue(strip.exists, "no strip while the click plays")
        XCTAssertEqual(strip.label, "Tempo panel, 72 beats per minute")
        XCTAssertTrue(stop.isHittable, "the strip has no stop")
        XCTAssertLessThanOrEqual(app.otherElements["drum-strip"].frame.height, 64, "the strip is taller than the plan's 64 points")

        // A tap on the strip opens the full panel over the chart, whose buttons work, and it folds again 3 seconds later.
        // Faster is pressed as soon as it shows, which proves the panel opened: a separate wait for the panel first took
        // the test's own steps past the 3 seconds, and the tap landed on a folding panel.
        strip.tap()
        app.buttons["Faster"].tap()
        XCTAssertTrue(tap.exists, "a tap on the strip did not open the full panel")
        XCTAssertTrue(tap.waitForNonExistence(timeout: 6), "the full panel did not fold again")
        XCTAssertEqual(strip.label, "Tempo panel, 73 beats per minute", "the full panel's Faster did not change the tempo")

        // Stopping from the strip brings back the full panel, so the tempo can be set before playing.
        stop.tap()
        XCTAssertTrue(start.appears(within: 5), "the click did not stop")
        XCTAssertTrue(tap.exists, "the full panel did not come back when the click stopped")
        XCTAssertTrue(strip.waitForNonExistence(timeout: 5), "the strip stayed after the click stopped")
        app.terminate()
    }

    /// Intent (PLS-485): a member's Save for team on a chart opened from the Library changed the song's own tempo, which the server takes
    /// from a leader only, so it reached no one and the next copy of the song from the server took the member's tempo back. There a member's
    /// drum panel offers only the way back to the team's tempo and keeps theirs as a practice tempo; from This Sunday it still saves the date's.
    func testAMembersDrumPanelOffersSaveForTeamOnlyFromThisSunday() {
        for (route, offered) in [("song-grace", false), ("lineup-song-grace", true)] {
            let app = launch(
                LaunchScenario(
                    arguments: [
                        "-plRoute", route, "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "me=Ruth Jansen",
                    ], freshRoot: true))
            let faster = app.buttons["Faster"]
            XCTAssertTrue(faster.appears(within: 10), "\(route): the drummer's tempo panel did not show")
            faster.tap()
            let back = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to '")).firstMatch
            XCTAssertTrue(back.appears(within: 5), "\(route): a changed tempo offers no way back to the team's")
            let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save ' AND label ENDSWITH ' for team'")).firstMatch
            XCTAssertEqual(save.exists, offered, "\(route): Save for team \(offered ? "is missing" : "is offered to a member")")
            app.terminate()
        }
    }

    /// Intent (issue #1688, the bug this fixes): a leader's own song has five buttons in its bar. On an iPhone held upright iOS moved Listen and
    /// Edit chart into a menu of its own, which did not open, so neither could be reached.
    func testALeadersOwnSongOpensListenAndEditChart() {
        let app = launchOwnSong(seed: "leads")
        picture("own-song-bar", app)
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].appears(within: 5), "Listen did not open its sheet")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["listen-open"].waitForNonExistence(timeout: 5))
        app.buttons["song-add-to-group"].tap()
        XCTAssertTrue(app.buttons["The Wanderers"].appears(within: 5), "Add to a group did not offer the groups")
        app.buttons["The Wanderers"].tap()
        app.buttons["song-edit"].tap()
        XCTAssertTrue(app.buttons["edit-done"].appears(within: 5), "Edit chart did not open")
        picture("own-song-edit-chart", app)
        app.terminate()
    }

    /// Intent (issue #1688): an open licence gives that song a sixth button. What the bar has no room for stands by name in a menu that opens,
    /// and Draw, Listen and Edit chart stay in the bar.
    func testTheSongsBarKeepsEveryButtonInReachWhenTheyDoNotAllFit() {
        let app = launchOwnSong(seed: "leads-licence")
        for id in ["song-draw", "song-listen", "song-edit"] { XCTAssertTrue(app.buttons[id].isHittable, "\(id) is not in the bar") }
        picture("own-licensed-song-bar", app)
        // iOS's own menu, there only where the bar has no room; its identifier is iOS's.
        let folded = app.navigationBars.buttons["TopOverflowBarButtonItem"]
        if folded.exists { folded.tap() }
        XCTAssertTrue(app.buttons["Share chart as text"].appears(within: 5), "Share chart as text is out of reach")
        picture("own-licensed-song-menu", app)
        app.buttons["More"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Delete song"].appears(within: 5), "More did not open")
        app.terminate()
    }

    /// Intent (issue #1703): Delete song asks from the button it was chosen from, More, also where the bar has no room for More and iOS
    /// moves it into a menu of its own.
    func testDeleteSongAsksFromTheButtonItWasChosenFrom() {
        for seed in ["leads", "leads-licence"] {
            let app = launchOwnSong(seed: seed)
            let folded = app.navigationBars.buttons["TopOverflowBarButtonItem"]
            let button = (folded.exists ? folded : app.buttons["song-more"]).frame
            if folded.exists { folded.tap() }
            app.buttons["More"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Delete song"].appears(within: 5), "\(seed): More did not open")
            app.buttons["Delete song"].tap()
            XCTAssertTrue(app.buttons["remove-song-confirm"].appears(within: 5), "\(seed): Delete song did not ask first")
            app.assertQuestion(opensOver: button, "the song page, \(seed)")
            app.terminate()
        }
    }

    /// The own song of a person who leads both their groups, opened from Mine.
    private func launchOwnSong(seed: String) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "song-own-wayfaring", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "groups=2,repro=\(seed)",
                ], freshRoot: true))
        XCTAssertTrue(app.buttons["Key, Em"].appears(within: 10), "the song did not open")
        return app
    }

    private func picture(_ name: String, _ app: XCUIApplication) {
        guard let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
    }
}
