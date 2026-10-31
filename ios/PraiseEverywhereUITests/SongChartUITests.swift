import XCTest

/// Intent (captain's plan PRE-9, piece 2 done-when): "key change in two taps" and "the click starts in one tap at the
/// song's tempo". Drives the real song screen of Amazing Grace (team key G, 72 bpm) through the dock.
final class SongChartUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchGrace(extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "song-grace", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 10), "the dock did not show the song's key")
        return app
    }

    func testKeyChangesInTwoTaps() {
        let app = launchGrace()
        app.buttons["Key, G"].tap()                       // tap 1: the Key sheet
        XCTAssertTrue(app.buttons["A"].waitForExistence(timeout: 5))
        app.buttons["A"].tap()                            // tap 2: the new key
        XCTAssertTrue(app.buttons["Not the team key. Back to G"].waitForExistence(timeout: 5),
                      "the chart did not say it left the team key")
        XCTAssertTrue(app.buttons["Key, A"].waitForExistence(timeout: 5), "the dock did not show the new key")
        // The chart itself transposed: G7 over "grace" became A7 (each segment reads "chord <name> <lyric>").
        let segments = app.descendants(matching: .any)
        XCTAssertTrue(segments.matching(NSPredicate(format: "label BEGINSWITH 'chord A7 '")).firstMatch.waitForExistence(timeout: 5),
                      "no chord A7 in the chart after choosing A")
        XCTAssertFalse(segments.matching(NSPredicate(format: "label BEGINSWITH 'chord G7 '")).firstMatch.exists, "a G7 is still on the chart")

        // Close the sheet, then the badge takes the chart back to the team key in one tap.
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        app.buttons["Not the team key. Back to G"].tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 5))
        app.terminate()
    }

    /// PREB-43: "On an iPad, a chart line that needs a second row breaks between words at any text size and in lyrics-only mode, so
    /// "Lord God Almighty!" never shows as "Lord God Al / mighty!" and "adore Thee" never as "a / dore Thee"". Holy, Holy, Holy has four
    /// words with a chord inside them, and each side of such a word reports its own frame, so the two must end on the same row. A line
    /// on one row reads as whole segments and a wrapped line word by word, so each side is matched by how its text ends or starts.
    func testChartLinesBreakBetweenWords() throws {
        let words = [("Al", "mighty!"), ("Trini", "ty!"), ("a", "dore"), ("a", "round")]
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        // Lyrics only at the default size, where the iPad Pro 11 broke words, then the text sizes where they broke with chords; both orientations on an iPad.
        let states: [(category: String, lyricsOnly: Bool, landscape: Bool)] = [
            ("Large", true, false), ("AccessibilityL", false, false), ("AccessibilityXXXL", false, false), ("AccessibilityXXXL", true, false),
        ] + (isPad ? [("Large", true, true), ("AccessibilityXXXL", false, true)] : [])
        defer { XCUIDevice.shared.orientation = .portrait }
        var wrapped = false
        for state in states {
            XCUIDevice.shared.orientation = state.landscape ? .landscapeLeft : .portrait
            var found: Set<String> = []
            // At the larger sizes the chart is paged, and a launch shows one page.
            for page in 0...5 where found.count < words.count {
                let app = XCUIApplication()
                app.launchArguments = ["-peRoute", "song-holy", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14",
                                       "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(state.category)",
                                       "-peState", "page=\(page)" + (state.lyricsOnly ? ",lyricsOnly=1" : "")]
                app.launch()
                XCTAssertTrue(app.buttons["Key, D"].waitForExistence(timeout: 30), "the song did not open")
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

    /// Every chart text on the page in reading order: its lyric, without the chord it reads first, and where its text ends.
    private func chartTexts(_ app: XCUIApplication) throws -> [(lyric: String, bottom: CGFloat)] {
        var texts: [(lyric: String, bottom: CGFloat)] = []
        func walk(_ element: XCUIElementSnapshot) {
            if element.elementType == .staticText {
                let lyric = element.label.replacingOccurrences(of: "^chord \\S+ ", with: "", options: .regularExpression)
                texts.append((lyric.trimmingCharacters(in: .whitespaces), element.frame.maxY))
            }
            element.children.forEach(walk)
        }
        walk(try app.snapshot())
        return texts
    }

    func testClickStartsInOneTapAtTheSongTempo() {
        let app = launchGrace()
        app.buttons["Click"].tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5), "the metronome bar did not appear")
        XCTAssertTrue(app.otherElements["72 beats per minute"].exists || app.staticTexts["72 beats per minute"].exists,
                      "the click did not start at the song's 72 bpm")
        XCTAssertTrue(app.buttons["Tap tempo"].exists)
        XCTAssertTrue(app.buttons["Auto-scroll"].exists)

        app.buttons["Stop click"].tap()
        XCTAssertTrue(app.buttons["Start click"].waitForNonExistence(timeout: 5) || !app.buttons["Stop click"].exists)
        XCTAssertFalse(app.buttons["Tap tempo"].exists, "the metronome bar stayed after stopping the click")
        app.terminate()
    }
}
