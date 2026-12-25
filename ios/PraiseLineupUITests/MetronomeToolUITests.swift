// Save for team in Tools, Metronome, Lineup saving this Sunday's tempo for a leader and a member, which a chart
// opened from This Sunday then plays, while the song's own tempo stays, an earlier date picked in Choose a lineup
// playing its own songs with no Save for team, the open group's next date pickable with no songs to go back from an
// earlier date, no Change without a group, and a Just me player's Lineup side playing their own setlist at each
// song's tempo, never the sample church's songs or date, and still on after a trip to Practice, through an iPad's
// sidebar as an iPhone's tabs, and its Save for team saving the song's own tempo on this phone, which their chart
// from the Library then plays, never the sample church's date (`MetronomeToolUITests`)

import XCTest

/// Intent (issue #483): Save for team in Tools, Metronome, This Sunday changed the song's own tempo, so where this Sunday had a tempo of
/// its own for the song the save seemed to do nothing, and a member was not offered it. Now it saves this Sunday's tempo, as Save for team
/// on a chart opened from This Sunday does, for a leader and a member, and the song keeps its own tempo (PRD 6.1 D).
final class MetronomeToolUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ route: String, me: String, reset: Bool = false) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: ["-plRoute", route, "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "me=\(me)"], freshRoot: reset))
        return app
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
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
        let app = launch(LaunchScenario(arguments: ["-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "justMe=1"], freshRoot: true))
        XCTAssertEqual(panelTempo(app), "72")
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 5), "the metronome did not open on Free")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Amazing Grace,'")).firstMatch.exists)
    }

    /// Whether a row of the sample church's lineup shows (Holy, Holy, Holy first and Amazing Grace last, PRD 7.6).
    private func sampleChurchSongShown(_ app: XCUIApplication) -> Bool {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Holy, Holy, Holy,' OR label BEGINSWITH 'Amazing Grace,'")).firstMatch.exists
    }

    /// Intent (issue #948): a Just me player's metronome never shows the sample church's songs or date; its Lineup side plays the player's own
    /// setlist, as Start stage mode does, and says so when the setlist has no songs.
    /// Intent (issue #978, PRD 7.3 screen 17): the Lineup side picked before the trip to Practice is still on when Tools opens again, on an
    /// iPad's sidebar as on an iPhone's tabs.
    func testAJustMePlayersLineupSidePlaysTheirOwnSetlist() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "justMe=1", "-showStarterSongs", "1",
                    "-smallestTextSize", "14",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 10), "the metronome did not open on Free")
        let switchSides = app.buttons.matching(identifier: "Lineup").allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        switchSides[0].tap()
        shoot("justme-no-setlist")
        XCTAssertTrue(app.staticTexts["No songs in your setlist yet. Free plays any tempo."].waitForExistence(timeout: 5), "the empty setlist is not named")
        XCTAssertFalse(app.descendants(matching: .any)["metronome-date"].exists, "a Just me player sees the sample church's date")
        XCTAssertFalse(sampleChurchSongShown(app), "a Just me player sees the sample church's songs")

        app.section("Practice").tap()
        app.buttons["build-setlist"].tap()
        app.textFields["setlist-name"].tap()
        app.textFields["setlist-name"].typeText("Open mic, Friday\n")
        for (id, title) in [("mighty-fortress", "A Mighty Fortress"), ("all-hail", "All Hail the Power")] { app.pickForSetlist(id, titled: title) }
        app.buttons["save-setlist"].tap()
        XCTAssertTrue(app.staticTexts["Open mic, Friday"].waitForExistence(timeout: 5))
        app.section("Tools").tap()

        let setlist = app.descendants(matching: .any)["metronome-setlist"]
        XCTAssertTrue(setlist.waitForExistence(timeout: 10), "the Lineup side does not name the setlist")
        shoot("justme-setlist")
        XCTAssertTrue(setlist.label.contains("Open mic, Friday") && setlist.label.contains("2 songs"), setlist.label)
        XCTAssertFalse(sampleChurchSongShown(app), "a Just me player sees the sample church's songs")
        // StarterLibrary.json charts A Mighty Fortress Is Our God at 84 and All Hail the Power of Jesus' Name at 90.
        XCTAssertTrue(app.staticTexts["A Mighty Fortress Is Our God"].exists, "the setlist's first song is not loaded")
        XCTAssertEqual(panelTempo(app), "84")
        let second = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "All Hail the Power of Jesus' Name,")).firstMatch
        XCTAssertTrue(second.exists, "the setlist's second song is not listed")
        second.tap()
        app.scrollViews.firstMatch.swipeDown()
        XCTAssertEqual(panelTempo(app), "90", "the second song does not play at its own tempo")
        shoot("justme-setlist-second")
    }

    /// Intent (issue #948): Save for team on a Just me player's setlist song never writes a tempo to the sample church's date. It saves where
    /// Save for team on their chart from the Library does: the song's own tempo on this phone (TempoTarget.thisPhone), so the chart opened
    /// from the Library plays the saved tempo. StarterLibrary.json charts A Mighty Fortress Is Our God at 84.
    func testAJustMePlayersSaveForTeamOnTheirSetlistNeverWritesToTheSampleChurchsDate() {
        var app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "justMe=1", "-showStarterSongs", "1",
                    "-smallestTextSize", "14",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 10), "the metronome did not open on Free")
        app.section("Practice").tap()
        app.buttons["build-setlist"].tap()
        app.textFields["setlist-name"].tap()
        app.textFields["setlist-name"].typeText("Hymns\n")
        app.pickForSetlist("mighty-fortress", titled: "A Mighty Fortress")
        app.buttons["save-setlist"].tap()
        XCTAssertTrue(app.staticTexts["Hymns"].waitForExistence(timeout: 5))
        app.section("Tools").tap()
        let switchSides = app.buttons.matching(identifier: "Lineup").allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        switchSides[0].tap()
        XCTAssertTrue(app.descendants(matching: .any)["metronome-setlist"].waitForExistence(timeout: 10), "the Lineup side does not name the setlist")
        XCTAssertFalse(app.descendants(matching: .any)["metronome-date"].exists, "a Just me player sees the sample church's date")
        XCTAssertEqual(panelTempo(app), "84")
        app.buttons["Faster"].tap()
        let save = app.buttons["Save 85 for team"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Save for team is not offered on a Just me player's setlist song")
        shoot("justme-save-for-team-offered")
        save.tap()
        XCTAssertEqual(panelTempo(app), "85", "the saved tempo did not stay in the tool")
        XCTAssertFalse(app.buttons["Back to 84"].exists, "85 is still a practice tempo after Save for team")
        shoot("justme-save-for-team-saved")
        app.terminate()

        app = launch(
            LaunchScenario(
                route: "song-mighty-fortress", state: "justMe=1",
                arguments: ["-plSilentAudio", "-myPart", "Drums", "-showStarterSongs", "1", "-smallestTextSize", "14"]))
        XCTAssertEqual(panelTempo(app), "85", "Save for team on a Just me setlist song did not save the song's own tempo on this phone")
        shoot("justme-save-for-team-library-chart")
    }

    /// Intent (PLS-888 piece 2, the captain: "can select the previous line up if needed if the drummers wants to practice previous line up"):
    /// Change opens Choose a lineup, a past date plays its own songs and offers no Save for team, and a date of another group opens that group.
    func testAPastLineupCanBeChosenAndPlaysItsOwnSongsWithoutSaveForTeam() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "groups=2,earlier=1,me=leader",
                    "-smallestTextSize", "14", "-myPart", "Drums", "-showStarterSongs", "1",
                ], freshRoot: true))
        // The next date of this set-up has no songs, so the page opens on Free.
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 10))
        // The switch's Lineup is the one above the page; the other is the Lineup tab at the bottom.
        let switchSides = app.buttons.matching(identifier: "Lineup").allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        switchSides[0].tap()
        let dateRow = app.descendants(matching: .any)["metronome-date"]
        XCTAssertTrue(dateRow.waitForExistence(timeout: 10), "the Lineup side opens with a date row")
        XCTAssertTrue(dateRow.label.hasPrefix("Next date"), dateRow.label)
        XCTAssertTrue(app.buttons["Free"].exists, "the switch reads Lineup | Free")
        app.buttons["metronome-date-change"].tap()
        XCTAssertTrue(app.staticTexts["Choose a lineup"].waitForExistence(timeout: 5))
        shoot("chooser")
        let earlier = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'"))
        XCTAssertEqual(earlier.count, 4, "every earlier date of both groups is listed")
        // The seed gives each past Sunday Great Is Thy Faithfulness and the band's past gig House of the Rising Sun.
        let sunday = earlier.matching(NSPredicate(format: "identifier CONTAINS 'sun-past-1'")).firstMatch
        sunday.tap()
        XCTAssertTrue(app.staticTexts["Great Is Thy Faithfulness"].waitForExistence(timeout: 5), "the past date's own song is loaded")
        XCTAssertTrue(dateRow.label.hasPrefix("Earlier date"), "the date row says the date has passed: \(dateRow.label)")
        XCTAssertFalse(app.buttons["Save for team"].exists, "a past date offers no Save for team")
        shoot("past-date")

        app.buttons["metronome-date-change"].tap()
        let gig = app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'gig-past-1'")).firstMatch
        XCTAssertTrue(gig.waitForExistence(timeout: 5))
        gig.tap()
        XCTAssertTrue(app.staticTexts["House of the Rising Sun"].waitForExistence(timeout: 5), "another group's date opens that group")
        XCTAssertFalse(app.buttons["Save for team"].exists)
    }

    /// Intent (PLS-899, the follow-up to PLS-888 piece 2): the open group's next date stays pickable in Choose a lineup even with no
    /// songs, so after an earlier date a person can go back to it without switching to Free and reopening the page.
    func testTheNextDateWithNoSongsIsPickableAgainAfterAnEarlierDate() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "tools-metronome", "-plSilentAudio", "-plState", "groups=2,earlier=1,me=leader",
                    "-smallestTextSize", "14", "-myPart", "Drums", "-showStarterSongs", "1",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Free tempo"].waitForExistence(timeout: 10), "the next date has no songs, so the page opens on Free")
        let switchSides = app.buttons.matching(identifier: "Lineup").allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        switchSides[0].tap()
        let dateRow = app.descendants(matching: .any)["metronome-date"]
        XCTAssertTrue(dateRow.waitForExistence(timeout: 10))
        app.buttons["metronome-date-change"].tap()
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-' AND identifier CONTAINS 'sun-past-1'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Great Is Thy Faithfulness"].waitForExistence(timeout: 5))
        XCTAssertTrue(dateRow.label.hasPrefix("Earlier date"), dateRow.label)

        app.buttons["metronome-date-change"].tap()
        XCTAssertTrue(app.staticTexts["Choose a lineup"].waitForExistence(timeout: 5))
        // The church is the open group; the band's next gig has songs, so only the church's next date (sun-1) tests this.
        let next = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-' AND identifier ENDSWITH '-sun-1'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the next date row is listed")
        XCTAssertTrue(next.isEnabled, "the open group's next date is pickable although it has no songs")
        next.tap()
        XCTAssertTrue(app.staticTexts["No songs on the next date yet. Free plays any tempo."].waitForExistence(timeout: 5))
        XCTAssertTrue(dateRow.label.hasPrefix("Next date"), dateRow.label)
    }

    /// Intent (review decision on #927): a person with no groups has only the sample schedule, so the date row offers no Change that would
    /// open an empty Choose a lineup, and the switch still reads Lineup | Free.
    func testWithoutGroupsTheDateRowOffersNoChange() {
        let app = launch("tools-metronome", me: "leader", reset: true)
        let dateRow = app.descendants(matching: .any)["metronome-date"]
        XCTAssertTrue(dateRow.waitForExistence(timeout: 10), "the Lineup side has no date row")
        XCTAssertTrue(dateRow.label.hasPrefix("Next date"), dateRow.label)
        XCTAssertTrue(app.buttons["Free"].exists, "the switch reads Lineup | Free")
        XCTAssertFalse(app.buttons["metronome-date-change"].exists, "Change is offered with no groups to choose from")
        shoot("no-groups")
    }
}
