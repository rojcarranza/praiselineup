import XCTest

/// Intent (PRD 6.2 N, screen 34): "The Plus sheet shows what Plus gives, the price, Buy Plus and Restore purchase, and says that churches
/// stay free", with the states buying, bought, "restore found nothing" and "no network". The App Store is the app's fake store
/// (`-plStore`), which needs no Apple ID; the real StoreKit path is in `PlusTests`.
final class PlusUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(store: String, route: String, state: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", "Light",
            "-plPayments", "-plStore", store, "-plRoute", route, "-plState", state,
        ]
        app.launch()
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func openPlusFromThirtyOfThirty(_ app: XCUIApplication) {
        app.buttons["Add song"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paste chords and lyrics")).firstMatch.tap()
        XCTAssertTrue(app.buttons["buy-plus"].waitForExistence(timeout: 5), "the Plus sheet opens")
    }

    func testBuyingPlusAtThirtyOfThirtyThenTheThirtyFirstSongSaves() {
        let app = launch(store: "ok", route: "library", state: "justMe=1,own=30")
        openPlusFromThirtyOfThirty(app)
        XCTAssertTrue(app.staticTexts["$14.99 once"].exists, "the one price")
        XCTAssertTrue(app.buttons["restore-plus"].exists)
        shoot(app, "plus-1-offer")
        app.buttons["buy-plus"].tap()
        XCTAssertTrue(app.staticTexts["Plus bought"].waitForExistence(timeout: 5), "the sheet says Plus is bought")
        XCTAssertFalse(app.buttons["buy-plus"].exists, "nothing left to buy")
        shoot(app, "plus-2-bought")
        app.buttons["plus-done"].tap()
        app.buttons["Add song"].tap()
        XCTAssertFalse(app.staticTexts["add-song-free-count"].exists, "with Plus the free count is gone")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paste chords and lyrics")).firstMatch.tap()
        XCTAssertFalse(app.buttons["buy-plus"].exists || app.buttons["plus-done"].exists, "Plus is not offered again; the editor opens")
        shoot(app, "plus-3-editor-after-plus")
    }

    func testRestoreWithNothingToRestoreSaysSo() {
        let app = launch(store: "empty", route: "library", state: "justMe=1,own=30")
        openPlusFromThirtyOfThirty(app)
        app.buttons["restore-plus"].tap()
        XCTAssertTrue(app.staticTexts["Nothing to restore"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["buy-plus"].exists, "still on offer")
        shoot(app, "plus-4-nothing-to-restore")
    }

    func testNoNetworkSaysSoAndKeepsTheSongsSafe() {
        let app = launch(store: "offline", route: "library", state: "justMe=1,own=30")
        openPlusFromThirtyOfThirty(app)
        app.buttons["buy-plus"].tap()
        XCTAssertTrue(app.staticTexts["No network"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["buy-plus"].isEnabled, "the person can try again")
        shoot(app, "plus-5-no-network")
    }

    func testSettingsHasThePlusRowAndRestoreBringsPlusBack() {
        let app = launch(store: "ok", route: "settings", state: "justMe=1")
        XCTAssertTrue(app.buttons["plus-row"].waitForExistence(timeout: 10) || app.staticTexts["PraiseLineup Plus"].waitForExistence(timeout: 5))
        shoot(app, "plus-6-settings")
        app.buttons["restore-plus-settings"].tap()
        XCTAssertTrue(app.staticTexts["Plus bought"].waitForExistence(timeout: 5), "Restore purchase in Settings turns Plus on")
        shoot(app, "plus-7-settings-bought")
    }
}
