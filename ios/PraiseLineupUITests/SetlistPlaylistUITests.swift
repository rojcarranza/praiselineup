// Moved from ios/README.md, where this suite was described (README line 142):
//
// Also described together with `SetlistPlaylistTests`: see the comment at the top of `SetlistPlaylistTests.swift`.

import XCTest

/// PLS-333: "One tap makes an Apple Music playlist of a date's songs in the person's own account." A launch with `-plState appleMusic=demo`
/// stands in for MusicKit (nothing reaches Apple Music): Allowed, subscribed, and a recording found for every title but Come Thou Fount.
/// `appleLink=well` gives It Is Well the leader's Apple Music link. With PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR) it photographs each step.
final class SetlistPlaylistUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private var shots: URL? { ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) } }
    private func shoot(_ name: String) {
        guard let dir = shots else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suffix = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name)-\(suffix).png"))
    }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func labelled(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func launch(route: String, state: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", "Light",
                               "-plState", (["appleMusic=demo", "announce=0", "appleLink=well"] + state).joined(separator: ",")]
        app.launch()
        return app
    }

    /// Scrolls to the end of the page, where the setlist ends and the playlist button sits.
    private func scrollToEnd(_ app: XCUIApplication) {
        for _ in 0..<4 { app.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1)
    }

    // Intent: on This Sunday one tap makes the playlist of its five songs: It Is Well from the leader's link, three found by title,
    // Come Thou Fount named as not found. A second visit offers Update instead of making another playlist.
    func testOneTapMakesThisSundaysPlaylist() {
        let app = launch(route: "sunday")
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10))
        scrollToEnd(app)
        shoot("sunday-setlist-end")
        let make = element(app, "setlist-playlist")
        XCTAssertTrue(make.waitForExistence(timeout: 5), "no playlist button under the setlist")
        XCTAssertEqual(make.label, "Make Apple Music playlist")
        make.tap()
        XCTAssertTrue(element(app, "playlist-open").waitForExistence(timeout: 10), "the playlist was not made")
        XCTAssertTrue(labelled(app, "Songs in the playlist: 4 of 5").exists, "the playlist does not say how many songs it holds")
        XCTAssertTrue(element(app, "playlist-song-well").label.contains("From the leader's link"), "It Is Well did not use the leader's link")
        XCTAssertTrue(element(app, "playlist-song-holy").label.contains("Found by title"))
        XCTAssertTrue(element(app, "playlist-song-fount").label.contains("Not found in Apple Music"), "Come Thou Fount was not named as missing")
        Thread.sleep(forTimeInterval: 1); shoot("playlist-made")
        element(app, "playlist-done").tap()
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        XCTAssertEqual(make.label, "Update Apple Music playlist", "a second tap would make a second playlist")
        Thread.sleep(forTimeInterval: 1); shoot("sunday-setlist-update")
    }

    // Intent: a band's date page makes the same playlist, its songs set by set.
    func testTheGigPageMakesItsPlaylist() {
        let app = launch(route: "schedule", state: ["band=1"])
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        XCTAssertTrue(app.staticTexts["The Pavilion, Utrecht"].waitForExistence(timeout: 10))
        // One swipe brings the setlist's end into view; the parts below it would take the rest of a scroll to the end.
        app.swipeUp(); Thread.sleep(forTimeInterval: 1)
        shoot("date-page-end")
        let make = element(app, "setlist-playlist")
        XCTAssertTrue(make.waitForExistence(timeout: 5), "no playlist button on the date page")
        make.tap()
        XCTAssertTrue(element(app, "playlist-open").waitForExistence(timeout: 10), "the playlist was not made")
        Thread.sleep(forTimeInterval: 1); shoot("date-page-playlist")
    }
}
