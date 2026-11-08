import XCTest

/// Intent (PLS-21, the captain's words): "have a way to feature toggle the starter ... toggle off by default". A fresh app lists no
/// starter song and offers no Starter filter; turning Starter songs on in Settings lists all of them, and off hides them again.
final class StarterSongsUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testTheSettingsSwitchShowsAndHidesTheStarterSongsInTheLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the iPhone reaches Settings behind the avatar and the tabs")
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "settings", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-peServer", "http://127.0.0.1:9"]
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
        XCTAssertFalse(app.buttons["song-holy"].exists, "a fresh app lists no starter song")
        XCTAssertFalse(app.buttons["Starter"].exists, "and offers no Starter filter")
        XCTAssertTrue(app.staticTexts["0 songs"].exists)

        openSettings()
        app.switches["Starter songs"].tap()
        openLibrary()
        for id in ["holy", "fount", "vision", "well", "grace", "wayfaring", "scarborough", "river-pray", "rising-sun", "saints"] {
            let row = app.buttons["song-\(id)"]
            if !row.exists { app.swipeUp() }
            XCTAssertTrue(row.exists, "\(id) is listed")
        }
        XCTAssertTrue(app.buttons["Starter"].exists, "the Starter filter is back")

        openSettings()
        app.switches["Starter songs"].tap()
        openLibrary()
        XCTAssertFalse(app.buttons["song-holy"].exists, "turning it off hides them again")
    }
}
