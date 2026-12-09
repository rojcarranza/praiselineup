import XCTest

/// Intent (PLS-751's approved plan, part Today's practice): the first tab shows a Today's practice card under the next date with one or two
/// songs to practise today, from the next date's songs not yet marked Ready (with no date, the person's own setlist), each opening the song
/// page; this week's practice days against a weekly goal the person sets (default 3); an optional daily reminder with its own switch in
/// Settings > Notifications, off until turned on; and all of it behind a feature switch that is off by default. The clock is Wednesday 11
/// November 2026, so This Sunday is four days away. With PL_SHOTS_DIR set, each first tab is photographed there.
final class TodaysPracticeUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String = "sunday", state: String, switchOn: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            [
                "-plRoute", route, "-plResetStore", "-plState", state, "-myPart", "Chords", "-smallestTextSize", "14",
                "-appearance", "Light",
            ] + (switchOn ? ["-plTodaysPractice"] : ["-plTodaysPracticeOff"]) + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        // Small drags until the card's week row clears the tab bar, so the picture shows the whole card under the date.
        let week = element(app, "practice-week")
        let bar = app.tabBars.firstMatch
        var drags = 0
        while week.exists, bar.exists, week.frame.maxY > bar.frame.minY - 8, drags < 8 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -120)))
            drags += 1
        }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Scrolls the first tab until the card is on screen, as a person would.
    private func card(_ app: XCUIApplication, _ name: String = #function) -> XCUIElement {
        let card = element(app, "todays-practice")
        if !card.waitForExistence(timeout: 10) {
            shot(app, "missing-card-\(name)")
            XCTFail("no Today's practice card")
        }
        var swipes = 0
        while !card.isHittable, swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        return card
    }

    /// Today's songs: each row is named by its song's id.
    private func songRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'"))
    }

    private func label(_ app: XCUIApplication, _ id: String) -> String {
        let found = element(app, id)
        XCTAssertTrue(found.waitForExistence(timeout: 5), "\(id) is missing")
        return found.label
    }

    func testThisSundaysSongsNotYetReadyComeFirstInTheirOrder() {
        // The sample church's This Sunday is Sunday 1 November, so its day has come: the two songs not yet ready that come first today,
        // Come Thou Fount (played today already) and Be Thou My Vision. Holy, Holy, Holy is ready and left out.
        let app = launch(state: "readySongs=holy,practiceDays=2,played=fount")
        _ = card(app)
        XCTAssertEqual(label(app, "todays-practice-source"), "4 songs to go before Sun 1 Nov")
        XCTAssertEqual(songRows(app).count, 2, "never more than two")
        let fount = element(app, "todays-practice-song-fount")
        let vision = element(app, "todays-practice-song-vision")
        XCTAssertTrue(fount.exists, "Come Thou Fount, the first song not ready, is not on the card")
        XCTAssertTrue(fount.label.contains("Played"), "a song played for two minutes today shows Played")
        XCTAssertTrue(vision.exists, "Be Thou My Vision, the next song not ready, is not on the card")
        XCTAssertFalse(vision.label.contains("Played"))
        XCTAssertEqual(label(app, "practice-week-count"), "3 of 3 days this week", "the two days before today and today")
        shot(app, "todays-practice-sunday")
        vision.tap()
        XCTAssertTrue(app.buttons["Mark ready"].waitForExistence(timeout: 10), "the song did not open as This Sunday plays it")
    }

    func testTheWeeklyGoalIsTheOnePicked() {
        let app = launch(state: "practiceDays=1")
        _ = card(app)
        XCTAssertEqual(label(app, "practice-week-count"), "1 of 3 days this week", "the goal starts at three days and a short week says only that")
        element(app, "practice-goal").tap()
        let five = app.buttons["5 days a week"]
        XCTAssertTrue(five.waitForExistence(timeout: 5), "the goal menu did not open")
        five.tap()
        XCTAssertEqual(label(app, "practice-week-count"), "1 of 5 days this week")
    }

    func testABandPractisesForItsNextGig() {
        let app = launch(state: "band=1,announce=0,practiceDays=3")
        _ = card(app)
        XCTAssertTrue(label(app, "todays-practice-source").contains("songs to go before"), "the band's card is not for its next gig")
        XCTAssertGreaterThan(songRows(app).count, 0)
        shot(app, "todays-practice-gig")
    }

    func testSeveralGroupsPractiseForLineupsNextDate() {
        // New Life's service today at 10:00 comes first on Lineup with one song, Great Is Thy Faithfulness, and the card practises for it.
        let app = launch(state: "groups=2,repro=church-songs,practiceDays=2")
        _ = card(app)
        XCTAssertEqual(label(app, "todays-practice-source"), "1 song to go before Wed 11 Nov")
        let songs = songRows(app)
        XCTAssertEqual(songs.count, 1)
        XCTAssertTrue(songs.firstMatch.label.contains("Great Is Thy Faithfulness"), songs.firstMatch.label)
        shot(app, "todays-practice-lineup")
        songs.firstMatch.tap()
        XCTAssertTrue(app.buttons["Mark ready"].waitForExistence(timeout: 10), "the song did not open as New Life's date plays it")
    }

    func testJustMePractisesTheirOwnSetlist() {
        let app = launch(state: "justMe=1,own=3,ownSetlist=1,practiceDays=1")
        _ = card(app)
        XCTAssertEqual(label(app, "todays-practice-source"), "From your setlist")
        let songs = songRows(app)
        XCTAssertEqual(songs.count, 1, "three songs over a week: one today")
        XCTAssertTrue(songs.firstMatch.label.contains("My song 1"))
        shot(app, "todays-practice-just-me")
        songs.firstMatch.tap()
        XCTAssertFalse(
            element(app, "todays-practice").waitForExistence(timeout: 2) && element(app, "todays-practice").isHittable,
            "the song did not open over the Practice tab")
    }

    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// At the largest text size the card's title and goal, and each song's details and Played, keep whole words: the goal stands under the
    /// title, and Played under the details instead of beside them, so a row's details never stand one word to a line.
    private func assertLargestTextKeepsWordsWhole(_ app: XCUIApplication, shotName: String) {
        let card = card(app)
        let title = card.staticTexts["Today's practice"].firstMatch
        let goal = element(app, "practice-goal")
        XCTAssertTrue(title.exists && goal.exists, "the card's title or goal is missing")
        XCTAssertGreaterThanOrEqual(goal.frame.minY, title.frame.maxY - 1, "the goal does not stand under the title")
        // Squeezed beside the goal the title broke inside its words (Tod / ay's / prac / tice): four lines. Whole words are two.
        XCTAssertLessThan(
            title.frame.height, goal.frame.height * 3, "the title takes more than two lines: \(title.frame.height) against the goal's \(goal.frame.height)")
        let row = songRows(app).firstMatch
        XCTAssertTrue(row.exists, "the card has no song")
        XCTAssertTrue(row.label.contains("Played"), "the first song is not played, so Played does not show")
        // Details one word to a line made a row several times the height of its title and details; stacked, it is title, details and Played.
        let tallest = row.frame.height
        XCTAssertLessThan(tallest, app.frame.height * 0.6, "a song row is as tall as the screen")
        shot(app, shotName)
        // The card is taller than the screen at this size: its top, with the title and goal, is photographed too.
        var drags = 0
        while title.frame.minY < 200, drags < 8 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 150)))
            drags += 1
        }
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(shotName)-top.png"))
    }

    func testLargestTextOnThisSundayKeepsTheCardsWordsWhole() {
        let app = launch(state: "readySongs=holy,practiceDays=2,played=fount", extra: Self.largestText)
        assertLargestTextKeepsWordsWhole(app, shotName: "todays-practice-sunday-largest")
        XCTAssertTrue(element(app, "todays-practice-source").label.contains("songs to go before"))
    }

    func testLargestTextOnJustMePracticeKeepsTheCardsWordsWhole() {
        let app = launch(state: "justMe=1,own=3,ownSetlist=1,practiceDays=1,played=own-1", extra: Self.largestText)
        assertLargestTextKeepsWordsWhole(app, shotName: "todays-practice-just-me-largest")
        XCTAssertEqual(element(app, "todays-practice-source").label, "From your setlist")
    }

    func testTheCardAndTheReminderStayHiddenWhileTheSwitchIsOff() {
        let app = launch(state: "readySongs=holy,practiceDays=2", switchOn: false)
        XCTAssertTrue(element(app, "song-fount").waitForExistence(timeout: 10), "This Sunday did not open")
        XCTAssertFalse(element(app, "todays-practice").exists, "the card shows with its switch off")
        shot(app, "todays-practice-off-sunday")
        app.terminate()

        let settings = launch(route: "notifications", state: "announce=0", switchOn: false)
        XCTAssertTrue(settings.navigationBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(element(settings, "practice-reminder").exists, "the reminder shows with the switch off")
    }

    func testTheDailyReminderHasItsOwnSwitchOffUntilTurnedOn() {
        let app = launch(route: "notifications", state: "announce=0")
        let reminder = element(app, "practice-reminder")
        XCTAssertTrue(reminder.waitForExistence(timeout: 10), "no Daily practice reminder in Settings > Notifications")
        var swipes = 0
        while !reminder.isHittable, swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        let toggle = app.switches["Daily practice reminder"]
        XCTAssertTrue(toggle.exists, "the reminder has no switch of its own")
        XCTAssertEqual(toggle.value as? String, "0", "the reminder is on before the person turned it on")
        XCTAssertFalse(element(app, "practice-reminder-time").exists, "a time shows for a reminder that is off")
        shot(app, "todays-practice-reminder-off")
    }

    /// The card and the reminder row pass Apple's accessibility audit, with every check the first tab and Settings run
    /// (`AccessibilityAuditTests`). On the iPad that leaves out the contrast check on the first tab, where the song chart and its dock
    /// sit beside the card.
    func testTheCardAndTheReminderPassTheAccessibilityAudit() throws {
        // Song progress is off here: on an iPad the audit reads text of the Your progress row, in the chart beside the card, as possibly
        // clipped, with no element named. That row has its own bounds test (SongProgressUITests).
        let app = launch(state: "readySongs=holy,practiceDays=2,played=fount", extra: ["-plSongProgressOff"])
        let card = card(app)
        XCTAssertTrue(card.isHittable, "the card is not on screen to audit")
        let findings = try AccessibilityAuditTests.audit(
            app, route: "sunday with Today's practice", types: AccessibilityAuditTests.auditTypes("sunday"))
        XCTAssertTrue(findings.isEmpty, findings.joined(separator: "; "))
        app.terminate()

        let settings = launch(route: "notifications", state: "announce=0")
        let reminder = element(settings, "practice-reminder")
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        var swipes = 0
        while !reminder.isHittable, swipes < 6 {
            settings.swipeUp()
            swipes += 1
        }
        let rows = try AccessibilityAuditTests.audit(
            settings, route: "notifications with the practice reminder", types: AccessibilityAuditTests.auditTypes("notifications"))
        XCTAssertTrue(rows.isEmpty, rows.joined(separator: "; "))
    }
}
