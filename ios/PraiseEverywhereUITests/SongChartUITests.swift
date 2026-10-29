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
