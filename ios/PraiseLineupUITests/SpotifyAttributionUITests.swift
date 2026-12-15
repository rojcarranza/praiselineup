// Moved from ios/README.md, where this suite was described (README line 139):
//
// Also described together with `ListenFixesTests`: see the comment at the top of `ListenFixesTests.swift`.

import XCTest

/// Spotify's Developer Policy (II.4 and II.5, binding existing apps from January 7, 2027): wherever the app shows Spotify's tracks or plays
/// one, it shows the track's cover, name and artist with Spotify's mark, and links back to the track in Spotify. Stage mode covers the
/// song page's player bar, and Listen listed Spotify's results as bare text. `-plState spotify=demo` connects a demo account whose search
/// answers three fixed recordings and whose recording plays with no Spotify involved.
final class SpotifyAttributionUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + arguments
        app.launch()
        return app
    }

    private func shot(_ name: String, of app: XCUIApplication) {
        guard let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
    }

    /// Policy II.5: while a Spotify recording plays in stage mode, the stage shows its cover, name, artist and Spotify's mark, with Open in
    /// Spotify, on the stage itself and not only on the song page under it. Amazing Grace is the sample lineup's fifth song.
    func testStageShowsTheSpotifyRecordingWithItsCoverNameArtistAndALinkToSpotify() throws {
        let app = launch(["-plRoute", "stage", "-plState", "stageSong=5,spotify=demo"])
        defer { app.terminate() }
        let stage = app.descendants(matching: .any)["stage-mode"]
        XCTAssertTrue(stage.buttons["stage-play"].waitForExistence(timeout: 10), "stage mode has no recording control")
        shot("stage-spotify", of: app)
        let playing = stage.descendants(matching: .any)["stage-now-playing"]
        XCTAssertTrue(playing.waitForExistence(timeout: 5), "stage mode does not show what Spotify plays")
        XCTAssertTrue(playing.staticTexts["Who You Say I Am"].exists, "the stage does not name the track")
        XCTAssertTrue(playing.staticTexts["Hillsong Worship"].exists, "the stage does not name the artist")
        XCTAssertTrue(playing.images["stage-now-playing-cover"].exists, "the stage shows no cover")
        let open = playing.buttons["stage-spotify-open"]
        XCTAssertTrue(open.exists, "the stage has no Open in Spotify")
        XCTAssertEqual(open.label, "Open in Spotify")
        // Layout gives a 44-point frame as 43.99999999999997, so a hundredth of a point is allowed.
        XCTAssertGreaterThanOrEqual(open.frame.height, 43.99, "Open in Spotify is smaller than a touch target")
    }

    /// Policy II.4: each Spotify result in Listen, and the saved pick, carries Spotify's mark as a link to its own track in Spotify.
    func testListenMarksEachSpotifyResultAndTheSavedPickWithALinkToItsTrack() throws {
        let app = launch(["-plRoute", "song-grace", "-plState", "spotify=demo"])
        defer { app.terminate() }
        let change = app.buttons["strip-change"]
        XCTAssertTrue(change.waitForExistence(timeout: 10), "no player bar for the demo recording")
        change.tap()
        let results = app.buttons.matching(identifier: "listen-result")
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10), "Listen listed no Spotify results")
        shot("listen-spotify-results", of: app)
        let links = app.buttons.matching(identifier: "listen-result-open")
        XCTAssertEqual(results.count, 3, "the demo search answers three recordings")
        XCTAssertEqual(links.count, results.count, "not every Spotify result links to its track")
        let liveLink = links["Open Who You Say I Am (Live) in Spotify"]
        XCTAssertTrue(liveLink.exists, "the live recording's link does not name its track")
        for link in links.allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(link.frame.height, 43.99, "\(link.label) is smaller than a touch target")
        }

        results.matching(NSPredicate(format: "label CONTAINS %@", "Who You Say I Am (Live)")).firstMatch.tap()
        let listen = app.buttons["song-listen"]
        XCTAssertTrue(listen.waitForExistence(timeout: 10), "Listen did not close after the pick")
        listen.tap()
        let pick = app.buttons["listen-pick-open"]
        XCTAssertTrue(pick.waitForExistence(timeout: 10), "the saved pick does not link to its track")
        XCTAssertEqual(pick.label, "Open Who You Say I Am (Live) in Spotify")
        shot("listen-spotify-saved", of: app)
    }
}
