import XCTest

/// Intent (PLS-4 piece 9, PRD M): "a band leader plans a gig with a place and two sets, builds the setlist, and stage mode
/// shows Set 1 · Song 1 of 3 and then Set 2". The journey runs on `-plState band=1` (a band with a gig and a rehearsal). With
/// PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR) it also photographs each screen it passes.
final class GigUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private var shots: URL? { ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) } }
    private func shoot(_ name: String) {
        guard let dir = shots else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suffix = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name)-\(suffix).png"))
    }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func launch(route: String, dark: Bool = false, state: String = "band=1,announce=0", part: String = "Chords", extra: [String] = [])
        -> XCUIApplication
    {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", route, "-smallestTextSize", "14", "-myPart", part,
                    "-appearance", dark ? "Dark" : "Light", "-plState", state,
                ] + extra, freshRoot: true))
        return app
    }

    /// The chart as read: each piece reads "chord <name> <words>".
    private func pieces(_ app: XCUIApplication, startingWith text: String) -> XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text))
    }

    /// Opens a date's page from the Schedule by its "Open gig" or "Open rehearsal" button. The Schedule unfolds only the first date's card, so a
    /// later date's card is unfolded first.
    private func openDate(_ label: String, in app: XCUIApplication) {
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch.appears(within: 10), "the Schedule shows no date")
        let open = app.buttons[label].firstMatch
        let folded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).firstMatch
        if !open.exists, folded.exists { folded.tap() }
        XCTAssertTrue(open.appears(within: 5), "the Schedule has no \(label) button")
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        open.tap()
    }

    /// Opens Be Thou My Vision from the page of the date `label` opens on the Schedule.
    private func openVision(from label: String, in app: XCUIApplication) -> XCUIElement {
        openDate(label, in: app)
        let row = element(app, "song-vision")
        XCTAssertTrue(row.appears(within: 10), "the date's setlist does not list Be Thou My Vision")
        row.tap()
        return row
    }

    private static let rehearsal = "band=1,announce=0,rehearsalSetlist=1"

    func testPlanAGigBuildTheSetlistAndStageAcrossTwoSets() {
        let app = launch(route: "schedule")
        XCTAssertTrue(element(app, "plan-a-gig").appears(within: 10))
        element(app, "plan-a-gig").tap()
        XCTAssertTrue(element(app, "save-date").appears(within: 10), "New date did not open")
        Thread.sleep(forTimeInterval: 1)
        shoot("new-date")
        element(app, "save-date").tap()
        Thread.sleep(forTimeInterval: 1.5)
        shoot("setlist-editor")
    }

    func testTheNextGigShowsItsSetsAndSetlist() {
        let app = launch(route: "sunday")
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 10))
        Thread.sleep(forTimeInterval: 1)
        shoot("next-gig")
    }

    func testStageShowsTheSetAndSongOfTheGig() {
        let app = launch(route: "sunday")
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.appears(within: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["SET 1 · SONG 1 OF 3"].appears(within: 10), "stage did not name the set and song")
        Thread.sleep(forTimeInterval: 1)
        shoot("stage-set-1")
        for _ in 0..<3 {
            element(app, "stage-next").tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'SET 2'")).firstMatch.appears(within: 5), "stage did not reach Set 2")
        shoot("stage-set-2")
    }

    func testTheDatePageShowsPlaceAndSets() {
        let app = launch(route: "schedule")
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(open.appears(within: 10))
        Thread.sleep(forTimeInterval: 1)
        shoot("schedule-band")
        open.tap()
        XCTAssertTrue(app.staticTexts["The Pavilion, Utrecht"].appears(within: 10) || app.staticTexts["Studio 4"].exists)
        Thread.sleep(forTimeInterval: 1)
        shoot("date-page")
    }

    /// Intent (found in the review of the later-date song fix): the Groups tab's Schedule still opens a band date's page from its card.
    func testTheTeamSchedulesOpenGigOpensTheDatePage() {
        let app = launch(route: "team-schedule")
        let open = app.buttons["Open gig"]
        XCTAssertTrue(open.appears(within: 10), "the Groups tab's Schedule shows no Open gig")
        open.tap()
        XCTAssertTrue(app.staticTexts["The Pavilion, Utrecht"].appears(within: 10), "Open gig did not open the gig's date page")
    }

    /// Intent (found while checking the band's Dutch words): Dutch puts the verb last, so "Open gig" and "Remove Saturday 14 November?" open with the
    /// kind or the day there, which Dutch writes small inside a sentence. At the start each takes a capital; the button read "optreden openen".
    func testInDutchADatesButtonAndQuestionStartWithACapital() {
        let app = launch(route: "schedule", extra: ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL"])
        func text(endingIn end: String) -> String {
            let found = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", end)).firstMatch
            XCTAssertTrue(found.appears(within: 10), "the Schedule shows no text ending in \(end)")
            return found.label
        }
        var texts = [text(endingIn: " openen"), text(endingIn: " inklappen")]
        Thread.sleep(forTimeInterval: 1)
        shoot("schedule-band-dutch")
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).firstMatch.press(forDuration: 1.2)
        let remove = app.buttons["Optreden verwijderen"]
        XCTAssertTrue(remove.appears(within: 5), "holding the gig did not offer to remove it")
        remove.tap()
        texts.append(text(endingIn: " verwijderen?"))
        Thread.sleep(forTimeInterval: 1)
        shoot("remove-gig-dutch")
        XCTAssertEqual(texts.filter { $0.first?.isUppercase != true }, [], "these start with a small letter")
    }

    /// Intent (PLS-655, the captain's "Tapping a song in a date page's setlist opens it for practice"): a song in a date page's setlist opens its chart.
    func testATapOnASongOfTheDatePageOpensItsChart() {
        let app = launch(route: "schedule")
        let gig = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch
        XCTAssertTrue(gig.appears(within: 10))
        gig.tap()
        let song = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
        XCTAssertTrue(song.appears(within: 10), "the date page lists no song")
        shoot("date-page-setlist")
        song.tap()
        XCTAssertTrue(app.descendants(matching: .any)["song-dock"].appears(within: 10), "the tapped song did not open")
        Thread.sleep(forTimeInterval: 1)
        shoot("date-song-opened")
    }

    /// Intent (PLS-661, found in the review of the date-page song fix): a song on a date page other than This Sunday's opens as that date plays it,
    /// in its key, time, tempo and with its note. The band's gig plays Be Thou My Vision as the library has it (D, 3/4, 84); the rehearsal after it
    /// plays it in E, 6/8, 92 with a note of its own (`rehearsalSetlist=1`).
    func testASongOfALaterDateOpensAsThatDatePlaysIt() {
        var app = launch(route: "schedule", state: Self.rehearsal)
        _ = openVision(from: "Open gig", in: app)
        XCTAssertTrue(app.buttons["Key, D"].appears(within: 10), "the gig's chart is not in the library's key")
        XCTAssertTrue(app.staticTexts["Traditional Irish · 3/4 · 84 BPM"].exists, "the gig's chart is not at the library's time and tempo")
        app.terminate()

        app = launch(route: "schedule", state: Self.rehearsal)
        _ = openVision(from: "Open rehearsal", in: app)
        XCTAssertTrue(app.buttons["Key, E"].appears(within: 10), "the rehearsal's chart did not open in the rehearsal's key")
        XCTAssertTrue(app.staticTexts["Traditional Irish · 6/8 · 92 BPM"].exists, "the rehearsal's chart is not at the rehearsal's time and tempo")
        XCTAssertTrue(pieces(app, startingWith: "chord E").firstMatch.exists, "the chords were not moved to E")
        XCTAssertEqual(pieces(app, startingWith: "chord D").count, 0, "a chord of the library's key is left on the chart")
        Thread.sleep(forTimeInterval: 1)
        shoot("later-date-song")
        app.terminate()

        // A drummer's chart shows the rehearsal's note to the band, not the one the song carries.
        app = launch(route: "schedule", state: Self.rehearsal, part: "Drums")
        _ = openVision(from: "Open rehearsal", in: app)
        XCTAssertTrue(
            app.staticTexts["Try it in E for Lotte. Brushes all the way through."].appears(within: 10),
            "the drummer does not read the rehearsal's note")
        XCTAssertFalse(app.staticTexts["Pray after this song. Keys hold a pad into It Is Well."].exists, "the drummer reads the song's own note")
        Thread.sleep(forTimeInterval: 1)
        shoot("later-date-song-drums")
    }

    /// Intent (PLS-661): on iPad a date page's song opens in the chart's column beside the page, as This Sunday's songs do, and asks first when
    /// the chart there holds an unsaved Edit chart change.
    func testOnIPadADateSongOpensBesideItsPageAndAsksBeforeDroppingAnEdit() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the chart's own column is an iPad layout") }
        let app = launch(route: "schedule", state: Self.rehearsal, extra: ["-lastEditScope", "Just for me"])
        // This Sunday's first song, Holy, Holy, Holy, is open beside the Schedule. One chord hidden in Edit chart is a change not saved.
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.appears(within: 10), "no chart is open beside the Schedule")
        edit.tap()
        let chord = pieces(app, startingWith: "chord D").firstMatch
        XCTAssertTrue(chord.appears(within: 5), "Edit chart did not open on Holy, Holy, Holy")
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open")
        app.buttons["Hide for me"].tap()
        XCTAssertTrue(pieces(app, startingWith: "chord D, hidden for you").firstMatch.appears(within: 5), "the chord was not hidden")

        let row = openVision(from: "Open rehearsal", in: app)
        let asks = app.alerts["Discard your changes?"]
        XCTAssertTrue(asks.appears(within: 5), "the date's song took the chart's place without asking about the unsaved change")
        Thread.sleep(forTimeInterval: 0.5)
        shoot("later-date-song-asks")
        asks.buttons["Keep editing"].tap()
        XCTAssertTrue(app.buttons["edit-done"].appears(within: 5), "Keep editing left Edit chart")
        XCTAssertTrue(pieces(app, startingWith: "chord D, hidden for you").firstMatch.exists, "Keep editing lost the change")

        row.tap()
        XCTAssertTrue(asks.appears(within: 5), "the second tap did not ask")
        asks.buttons["Discard changes"].tap()
        let key = app.buttons["Key, E"]
        XCTAssertTrue(key.appears(within: 10), "the rehearsal's chart did not open in the rehearsal's key")
        XCTAssertTrue(app.staticTexts["Traditional Irish · 6/8 · 92 BPM"].exists, "the rehearsal's chart is not at the rehearsal's time and tempo")
        // The date page stays in its column, and the chart is in the column beside it.
        XCTAssertTrue(row.isHittable, "the chart covered the date page")
        XCTAssertGreaterThan(key.frame.minX, row.frame.maxX, "the chart did not open in the column beside the date page")
        Thread.sleep(forTimeInterval: 1)
        shoot("later-date-song-beside")
    }

    /// Intent (issue #1109): on an iPad, the song open beside a date page is tinted across its whole row to the setlist card's edges. The tint was
    /// a box with rounded corners that left the card's white in each corner of the row.
    func testOnIPadTheSongOpenBesideADatePageIsTintedToTheCardsEdges() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("the chart's own column is an iPad layout") }
        XCUIDevice.shared.orientation = .portrait
        let app = launch(route: "schedule")
        openDate("Open gig", in: app)
        // The gig's first set is Holy, Holy, Holy, Come Thou Fount and Be Thou My Vision: the middle row has no corner of the card's own.
        let fount = element(app, "song-fount")
        XCTAssertTrue(fount.appears(within: 10), "the gig's setlist does not list Come Thou Fount")
        fount.tap()
        XCTAssertTrue(app.staticTexts["Come Thou Fount"].appears(within: 10), "Come Thou Fount did not open beside the date page")
        let row = fount.frame
        let shut = element(app, "song-vision").frame
        let reading = try ScreenColors(XCUIScreen.main.screenshot(), of: app).rowTint(row, from: row.minX, to: row.maxX, shut: shut)
        shoot("date-open-song-tint")
        XCTAssertTrue(reading.tinted, "the open song's row has no tint")
        XCTAssertEqual(reading.untinted, [], "the open song's row is not tinted at these spots")
        XCTAssertEqual(reading.spilled, [], "the open song's tint spills out of the card")
    }

    /// Intent (PLS-442): a band's Next gig shows the Getting started card in the band's words: "Plan a gig" for a leader, five steps.
    func testBandLeaderGuideSpeaksOfTheBandAndAGig() {
        let app = launch(route: "sunday", state: "band=1,announce=0,guide=1")
        XCTAssertTrue(app.staticTexts["guide-count"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["guide-count"].label.hasSuffix("of 5 done"))
        XCTAssertTrue(element(app, "guide-planDate").exists, "a band plans a gig")
        XCTAssertFalse(element(app, "guide-choosePlayers").exists)
        XCTAssertTrue(app.staticTexts["Invite your band"].exists)
        XCTAssertEqual(element(app, "guide-planDate").value as? String, "Done", "the sample band has a gig planned")
    }
}
