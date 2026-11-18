import XCTest

/// Intent (PLS-21, the captain's words): "have a way to feature toggle the starter ... toggle off by default". A fresh app lists no
/// starter song and offers no Starter filter; turning Starter songs on in Settings lists all of them, and off hides them again.
/// PLS-445, the captain's words "lets remove the old starter song in our list": the list the switch shows is the starter library, without
/// the eight first starter songs (Holy, Holy, Holy, Come Thou Fount, Be Thou My Vision and the rest). The Library builds every row, so a
/// row that is not listed does not exist, wherever it would sit.
final class StarterSongsUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testTheSettingsSwitchShowsAndHidesTheStarterSongsInTheLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the iPhone reaches Settings behind the avatar and the tabs")
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "settings", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-plServer", "http://127.0.0.1:9"]
        app.launch()
        let toggle = app.switches["Starter songs"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "Settings has a Starter songs switch")
        XCTAssertEqual(toggle.value as? String, "0", "it starts off")

        func openLibrary() {
            app.buttons["BackButton"].tap()
            app.tabBars.buttons["Library"].tap()
            XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        }
        func openSettings() {
            app.tabBars.buttons["Sunday"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
            XCTAssertTrue(app.switches["Starter songs"].waitForExistence(timeout: 10))
        }

        openLibrary()
        XCTAssertFalse(app.buttons["song-mighty-fortress"].exists, "a fresh app lists no starter song")
        XCTAssertFalse(app.buttons["Starter"].exists, "and offers no Starter filter")
        XCTAssertTrue(app.staticTexts["0 songs"].exists)

        openSettings()
        app.switches["Starter songs"].tap()
        openLibrary()
        XCTAssertTrue(app.buttons["song-mighty-fortress"].waitForExistence(timeout: 10), "the starter library's first song is listed")
        // The list builds a row as it scrolls near the screen (PLS-567), so the last song is found by scrolling to it.
        for _ in 0..<12 where !app.buttons["song-pilato-feet"].exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["song-pilato-feet"].exists, "and so is its last")
        for id in ["holy", "fount", "vision", "well", "grace", "wayfaring", "scarborough", "river-pray"] {
            XCTAssertFalse(app.buttons["song-\(id)"].exists, "the old starter song \(id) is listed")
        }
        XCTAssertTrue(app.buttons["Starter"].exists, "the Starter filter is back")

        openSettings()
        app.switches["Starter songs"].tap()
        openLibrary()
        XCTAssertFalse(app.buttons["song-mighty-fortress"].exists, "turning it off hides them again")
    }
}
