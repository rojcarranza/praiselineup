import XCTest

/// Intent (PLS-21, the captain's words): "have a way to feature toggle the starter ... toggle off by default". A fresh app lists no
/// starter song and offers no Songbook filter; turning Songbook on in Settings lists all of them, and off hides them again.
/// PLS-445, the captain's words "lets remove the old starter song in our list": the list the switch shows is the starter library, without
/// the eight first starter songs (Holy, Holy, Holy, Come Thou Fount, Be Thou My Vision and the rest). The Library builds a row only near
<<<<<<< HEAD
/// the screen (PLS-567), so a missing row proves nothing: the header's song count, the 392 songs of StarterLibrary.json, shows the eight
/// are not listed (with them it would be 400).
=======
/// the screen (PLS-567), so a missing row proves nothing: the header's song count, the 388 songs of StarterLibrary.json, shows the eight
/// are not listed (with them it would be 396).
>>>>>>> 4b242a29 (fix(ios): correct batch 1 credits, test claims and docs after review)
final class StarterSongsUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testTheSettingsSwitchShowsAndHidesTheStarterSongsInTheLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the iPhone reaches Settings behind the avatar and the tabs")
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "settings", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-plServer", "http://127.0.0.1:9"]
        app.launch()
        let toggle = app.switches["Songbook"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "Settings has a Songbook switch")
        XCTAssertEqual(toggle.value as? String, "0", "it starts off")

        func openLibrary() {
            app.buttons["BackButton"].tap()
            app.tabBars.buttons["Library"].tap()
            XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        }
        func openSettings() {
            app.tabBars.buttons["Sunday"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
            XCTAssertTrue(app.switches["Songbook"].waitForExistence(timeout: 10))
        }

        openLibrary()
        XCTAssertFalse(app.buttons["song-mighty-fortress"].exists, "a fresh app lists no starter song")
        XCTAssertFalse(app.buttons["Songbook"].exists, "and offers no Songbook filter")
        XCTAssertTrue(app.staticTexts["0 songs"].exists)

        openSettings()
        app.switches["Songbook"].tap()
        openLibrary()
        XCTAssertTrue(app.buttons["song-mighty-fortress"].waitForExistence(timeout: 10), "the starter library's first song is listed")
        XCTAssertTrue(app.staticTexts["392 songs"].exists, "the Library lists the starter library and not the eight old starter songs")
        // The list builds a row as it scrolls near the screen (PLS-567), so the last song is found by scrolling to it.
<<<<<<< HEAD
<<<<<<< HEAD
        for _ in 0..<60 where !app.buttons["song-when-i-can-read-my-title-clear"].exists { app.swipeUp() }
=======
        for _ in 0..<12 where !app.buttons["song-when-i-can-read-my-title-clear"].exists { app.swipeUp() }
>>>>>>> 4b242a29 (fix(ios): correct batch 1 credits, test claims and docs after review)
=======
        for _ in 0..<60 where !app.buttons["song-when-i-can-read-my-title-clear"].exists { app.swipeUp() }
>>>>>>> ed9f6528 (fix(ios): reach the last Songbook song, drop impossible words years, say six passes)
        XCTAssertTrue(app.buttons["song-when-i-can-read-my-title-clear"].exists, "and so is its last")
        XCTAssertTrue(app.buttons["Songbook"].exists, "the Songbook filter is back")

        openSettings()
        app.switches["Songbook"].tap()
        openLibrary()
        XCTAssertTrue(app.staticTexts["0 songs"].waitForExistence(timeout: 10), "turning it off hides them again")
    }
}
