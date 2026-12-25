import XCTest

/// Intent (PLS-21, the captain's words): "have a way to feature toggle the starter ... toggle off by default". A fresh app lists no
/// starter song and offers the Songbook filter only to browse; turning Songbook on in Settings lists all of them, and off hides them again.
/// PLS-445, the captain's words "lets remove the old starter song in our list": the list the switch shows is the starter library, without
/// the eight first starter songs (Holy, Holy, Holy, Come Thou Fount, Be Thou My Vision and the rest). The Library builds a row only near
/// the screen (PLS-567), so a missing row proves nothing: the header's song count, the number of songs in StarterLibrary.json, shows the
/// eight are not listed (with them it would be eight more). The count is read from that file because each Songbook batch grows it.
/// The app groups the count's digits in the region's style, and a simulator takes its Mac's region (1.013 in the Netherlands, 1,013 in
/// the US), so the test launches the app in a US region and expects the US style.
final class StarterSongsUITests: UITestCase {
    private static let songbook = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Packages/Domain/Sources/StarterSongs/StarterLibrary.json")
    private static let region = Locale(identifier: "en_US")

    override func setUpWithError() throws { continueAfterFailure = false }

    func testTheSettingsSwitchShowsAndHidesTheStarterSongsInTheLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the iPhone reaches Settings behind the avatar and the tabs")
        let songbook = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.songbook)) as? [Any], "StarterLibrary.json lists songs")
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "settings", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                    "-AppleLanguages", "(en)", "-AppleLocale", Self.region.identifier,
                ], freshRoot: true))
        let toggle = app.switches["Songbook"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), "Settings has a Songbook switch")
        XCTAssertEqual(toggle.value as? String, "0", "it starts off")

        func showHome() {
            app.buttons["BackButton"].tap()
            app.tabBars.buttons["Library"].tap()
            if app.buttons["library-back"].waitForExistence(timeout: 5) { app.buttons["library-back"].tap() }
        }
        func openSettings() {
            app.tabBars.buttons["Sunday"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
            XCTAssertTrue(app.switches["Songbook"].waitForExistence(timeout: 10))
        }
        let pick = app.buttons["library-pick-songbook"]

        showHome()
        let row = app.descendants(matching: .any)["library-Starter"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the Library lists the Songbook as a library")
        row.tap()
        XCTAssertTrue(pick.waitForExistence(timeout: 10), "a fresh app offers to pick songs from the Songbook (PLS-923)")

        openSettings()
        app.switches["Songbook"].tap()
        showHome()
        let count = "\(songbook.count.formatted(.number.locale(Self.region))) songs"
        let listed = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'library-Starter' AND label CONTAINS %@", count)).firstMatch
        XCTAssertTrue(listed.waitForExistence(timeout: 10), "the Songbook counts the starter library and not the eight old starter songs")
        listed.tap()
        XCTAssertTrue(app.buttons["song-mighty-fortress"].waitForExistence(timeout: 10), "the starter library's first song is listed")
        XCTAssertFalse(pick.exists, "with the switch on, every Songbook song is already in the lists")
        // The list builds a row as it scrolls near the screen (PLS-567), so the last song is found by scrolling to it.
        for _ in 0..<150 where !app.buttons["song-hopefulness"].exists { app.swipeUp(velocity: .fast) }
        XCTAssertTrue(app.buttons["song-hopefulness"].exists, "and so is its last")

        app.buttons["library-back"].tap()
        openSettings()
        app.switches["Songbook"].tap()
        showHome()
        app.descendants(matching: .any)["library-Starter"].firstMatch.tap()
        XCTAssertTrue(pick.waitForExistence(timeout: 10), "turning it off offers the picks again")
    }
}
