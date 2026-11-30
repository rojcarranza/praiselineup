import XCTest

/// Intent (issue #483): Save for team in Tools, Metronome, This Sunday changed the song's own tempo, so where this Sunday had a tempo of
/// its own for the song the save seemed to do nothing, and a member was not offered it. Now it saves this Sunday's tempo, as Save for team
/// on a chart opened from This Sunday does, for a leader and a member, and the song keeps its own tempo (PRD 6.1 D).
final class MetronomeToolUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ route: String, me: String, reset: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "me=\(me)"]
            + (reset ? ["-plResetStore"] : [])
        app.launch()
        return app
    }

    /// The tempo the panel shows, as VoiceOver reads its number: "73 beats per minute, Adagio".
    private func panelTempo(_ app: XCUIApplication) -> String {
        let number = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES '^[0-9]+ beats per minute.*'")).firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 10), "no tempo panel")
        return String(number.label.prefix { $0.isNumber })
    }

    func testSaveForTeamSavesThisSundaysTempoAndLeavesTheSongsOwn() {
        for me in ["leader", "Ruth Jansen"] {
            // Amazing Grace is 72 in the Library and plays at 72 this Sunday until someone saves this Sunday's tempo.
            var app = launch("tools-metronome", me: me, reset: true)
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Amazing Grace,'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(me): Amazing Grace is not in this Sunday's list")
            row.tap()
            // Loading a song low in the list leaves the page scrolled down, with the panel under the title bar.
            app.scrollViews.firstMatch.swipeDown()
            XCTAssertEqual(panelTempo(app), "72", "\(me): the tool did not load Amazing Grace")
            app.buttons["Faster"].tap()
            let save = app.buttons["Save 73 for team"]
            XCTAssertTrue(save.waitForExistence(timeout: 5), "\(me): Save for team is not offered")
            save.tap()
            XCTAssertEqual(panelTempo(app), "73", "\(me): the saved tempo did not stay in the tool")
            XCTAssertFalse(app.buttons["Back to 72"].exists, "\(me): 73 is still a practice tempo after Save for team")
            XCTAssertTrue(row.label.hasPrefix("Amazing Grace, 73 beats per minute"), "\(me): the list reads \(row.label)")
            app.terminate()

            app = launch("lineup-song-grace", me: me)
            XCTAssertEqual(panelTempo(app), "73", "\(me): a chart opened from This Sunday does not play the tempo saved in Tools")
            app.terminate()

            app = launch("song-grace", me: me)
            XCTAssertEqual(panelTempo(app), "72", "\(me): Save for team in Tools changed the song's own tempo")
            app.terminate()
        }
    }

    /// Intent: PLS-888 piece 1 - a Just me player's metronome opens on Free (72 BPM, 4/4), not on the sample church's hymns.
    func testAJustMePlayerOpensOnFree() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "justMe=1", "-plResetStore"]
        app.launch()
        XCTAssertEqual(panelTempo(app), "72")
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 5), "the metronome did not open on Free")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Amazing Grace,'")).firstMatch.exists)
    }
}
