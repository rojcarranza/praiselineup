import XCTest

/// Intent (PLS-21, the captain's words): "have a way to feature toggle the starter ... toggle off by default". A fresh app lists no
/// starter song and offers no Songbook filter; turning Songbook on in Settings lists all of them, and off hides them again.
/// PLS-445, the captain's words "lets remove the old starter song in our list": the list the switch shows is the starter library, without
/// the eight first starter songs (Holy, Holy, Holy, Come Thou Fount, Be Thou My Vision and the rest). The Library builds a row only near
/// the screen (PLS-567), so a missing row proves nothing: the header's song count, the number of songs in StarterLibrary.json, shows the
/// eight are not listed (with them it would be eight more). The count is read from that file because each Songbook batch grows it.
/// The app groups the count's digits in the region's style, and a simulator takes its Mac's region (1.013 in the Netherlands, 1,013 in
/// the US), so the test launches the app in a US region and expects the US style.
final class StarterSongsUITests: UITestCase {
    private static let songbook = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("PraiseLineup/Domain/StarterLibrary.json")
    private static let region = Locale(identifier: "en_US")

    override func setUpWithError() throws { continueAfterFailure = false }

    func testTheSettingsSwitchShowsAndHidesTheStarterSongsInTheLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the iPhone reaches Settings behind the avatar and the tabs")
        let songbook = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.songbook)) as? [Any], "StarterLibrary.json lists songs")
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", "settings", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
            "-plServer", "http://127.0.0.1:9", "-AppleLanguages", "(en)", "-AppleLocale", Self.region.identifier,
        ]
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
        let count = app.staticTexts["\(songbook.count.formatted(.number.locale(Self.region))) songs"]
        XCTAssertTrue(count.waitForExistence(timeout: 10), "the Library lists the starter library and not the eight old starter songs")
        // The list builds a row as it scrolls near the screen (PLS-567), so the last song is found by scrolling to it.
        for _ in 0..<150 where !app.buttons["song-jesus-my-lord-my-god-my-all-hear-me-bles"].exists { app.swipeUp(velocity: .fast) }
        XCTAssertTrue(app.buttons["song-jesus-my-lord-my-god-my-all-hear-me-bles"].exists, "and so is its last")
        XCTAssertTrue(app.buttons["Songbook"].exists, "the Songbook filter is back")

        openSettings()
        app.switches["Songbook"].tap()
        openLibrary()
        XCTAssertTrue(app.staticTexts["0 songs"].waitForExistence(timeout: 10), "turning it off hides them again")
    }
}
