import XCTest

/// Intent (PLS-649, "Import a chord page shared from Safari or Chrome"): a chord page shared from Safari to PraiseLineup shows the song the
/// page holds, and after Save the song is in the Library the next time the app opens. The page is the saved hymn the unit tests read
/// (`PraiseLineupTests/Fixtures`), served by `ios/Tools/with_share_page.sh`; without it this test skips, which is not a pass.
final class ShareFromSafariUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testAChordPageSharedFromSafariIsInTheLibraryAfterSave() throws {
        guard let page = ProcessInfo.processInfo.environment["PL_SHARE_PAGE_URL"] else {
            throw XCTSkip("Run through ios/Tools/with_share_page.sh, which serves the saved chord page.")
        }
        // The app writes the list the panel offers (here only the person's own songs) the first time it opens.
        let app = XCUIApplication()
        app.launchArguments = ["-plResetStore", "-plServer", "http://127.0.0.1:9", "-showStarterSongs", "0", "-plState", "justMe=1", "-appearance", "Light"]
        app.launch()
        XCTAssertTrue(app.section("Library").waitForExistence(timeout: 15), "the app shows its sections")
        app.terminate()

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        // The page opens as a link opens it, with nothing typed into Safari: on an iPhone, once the harness types there, the keys'
        // animation never ends and XCTest waits 60 seconds before and after each later step (ios/README.md), 10 minutes in all.
        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: page)))
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "the page opens in Safari")
        XCTAssertTrue(safari.staticTexts["Amazing Grace"].firstMatch.waitForExistence(timeout: 20), "Safari shows the chord page")

        shoot("safari-page")
        // Safari on iOS 27 keeps Share in the page menu beside the address on an iPhone, and in the bar on an iPad.
        if UIDevice.current.userInterfaceIdiom != .pad {
            // Once a page Reader can show has loaded, Safari can write "Reader Available" in its address bar for about two seconds.
            // Meanwhile the page menu button reads "Page Menu, Reader Available" and a tap on it turns Reader on instead of opening the
            // menu, so the nightly runs of 29 and 30 November 2026 found no Share. It reads "Page Menu" again once the notice ends.
            let menu = safari.buttons.matching(NSPredicate(format: "identifier == 'MoreMenuButton' AND label == 'Page Menu'")).firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 15), "Safari shows its page menu once the page is open")
            menu.tap()
        }
        let share = safari.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Safari offers Share")
        share.tap()
        shoot("share-sheet")
        let entry = safari.cells["PraiseLineup"].firstMatch
        if !entry.waitForExistence(timeout: 10) {
            // A new share extension waits at the end of the row of apps until it is used.
            safari.collectionViews.cells.element(boundBy: 0).swipeLeft()
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "PraiseLineup is offered in the share sheet")
        entry.tap()

        let title = safari.staticTexts["share-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30), "the panel shows the song it read")
        XCTAssertEqual(title.label, "Amazing Grace")
        XCTAssertEqual(safari.staticTexts["share-artist"].label, "John Newton")
        XCTAssertEqual(safari.staticTexts["share-key"].label, "Key G")
        shoot("share-panel")
        safari.buttons["Save"].tap()

        app.launchArguments = ["-plServer", "http://127.0.0.1:9", "-showStarterSongs", "0", "-appearance", "Light"]
        app.launch()
        app.section("Library").tap()
        XCTAssertTrue(app.staticTexts["Amazing Grace"].firstMatch.waitForExistence(timeout: 15), "the shared song is in the Library")
    }
}
