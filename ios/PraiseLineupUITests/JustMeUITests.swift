import XCTest

/// Intent (PRD 6.2 I, piece 1 acceptance): "A first-run UI test for each start: Just me", "Just me reaches Practice with airplane mode on and
/// no Apple Account signed in" (the server address below goes nowhere, so a call to it would show), and "Adding a 31st song of your own
/// offers Plus instead of saving".
final class JustMeUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// `-plPayments` turns the purchase code on for the run (PLS-320: it is off in every shipped build); the tests of the free app leave it out.
    private func launch(state: String? = nil, route: String? = nil, extra: [String] = [], payments: Bool = true, starterSwitch: String? = "1") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", "Light"] + (starterSwitch.map { ["-showStarterSongs", $0] } ?? []) + extra
        if payments { app.launchArguments.append("-plPayments") }
        if let state { app.launchArguments += ["-plState", state] }
        if let route { app.launchArguments += ["-plRoute", route] }
        app.launch()
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testJustMeStartsWithNoSignInAndReachesPractice() {
        // The Songbook switch is set on, as an install that already had it is; a new install starts with no songs (FirstSongsUITests, PLS-923).
        let app = launch()
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 10), "a fresh app opens on Welcome")
        XCTAssertFalse(app.buttons["sign-in-apple"].exists || app.buttons["sign-in-google"].exists, "Welcome asks for no sign-in")
        shoot(app, "1-welcome")
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 5))
        shoot(app, "2-how-will-you-play")
        app.buttons["choice-just-me"].tap()
        XCTAssertTrue(app.staticTexts["What do you play?"].waitForExistence(timeout: 5), "a new install is asked what they play")
        shoot(app, "2b-what-do-you-play")
        app.buttons["instrument-skip"].tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10), "Just me opens Practice")
        XCTAssertTrue(app.staticTexts["free-songs-count"].exists)
        XCTAssertEqual(app.staticTexts["free-songs-count"].label, "0 of 30 free songs")
        // An iPad's sidebar rows are read below, on Groups: upright, the sidebar comes out over the page, and here Practice still has buttons to tap.
        if !isPad { XCTAssertTrue(app.tabBars.buttons["Practice"].exists && app.tabBars.buttons["Groups"].exists, "the first and fourth tab read Practice and Groups") }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "A Mighty Fortress Is Our God")).firstMatch.exists, "the starter songs are there")
        shoot(app, "3-practice-new")

        // The setlist: build one, then it starts stage mode.
        app.buttons["build-setlist"].tap()
        app.textFields["setlist-name"].tap()
        app.textFields["setlist-name"].typeText("Open mic, Friday\n")
        for id in ["mighty-fortress", "all-hail", "praise-to-the-lord"] { app.buttons["setlist-pick-\(id)"].tap() }
        shoot(app, "4-setlist-editor")
        app.buttons["save-setlist"].tap()
        XCTAssertTrue(app.staticTexts["Open mic, Friday"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["3 songs · about 12 minutes"].exists)
        shoot(app, "5-practice-setlist")
        app.buttons["Start stage mode"].tap()
        XCTAssertTrue(app.staticTexts["A Mighty Fortress Is Our God"].waitForExistence(timeout: 10), "stage mode opens on the setlist's first song")
        shoot(app, "6-stage")
        app.terminate()

        // Groups for a Just me player: only the card to play with others.
        let groups = launch(state: "justMe=1", route: "team")
        if isPad {
            XCTAssertTrue(groups.navigationBars["Groups"].waitForExistence(timeout: 10))
            XCTAssertTrue(groups.section("Practice").waitForExistence(timeout: 5) && groups.section("Groups").exists, "the sidebar's first and fourth rows read Practice and Groups")
        }
        groups.section("Groups").tap()
        XCTAssertTrue(groups.buttons["Start a group"].waitForExistence(timeout: 5))
        XCTAssertFalse(groups.buttons["Create a church team"].exists, "the card names no kind")
        XCTAssertTrue(groups.buttons["Join with a code"].exists)
        shoot(groups, "7-groups")
    }

    /// Intent (PLS-435, the captain: Just me "don't ask if im guitar player, pianist or ukulele, drums etc"): a new install's Just me asks
    /// what they play; Drums sets My part, which Settings then shows; Back starts nothing; Skip changes nothing.
    func testWhatDoYouPlaySetsMyPartAndBackAndSkipChangeNothing() {
        let app = launch(starterSwitch: nil)
        app.buttons["Get started"].tap()
        app.buttons["choice-just-me"].tap()
        XCTAssertTrue(app.staticTexts["What do you play?"].waitForExistence(timeout: 5))
        for answer in ["guitar", "piano", "ukulele", "bass", "drums", "vocals"] { XCTAssertTrue(app.buttons["instrument-\(answer)"].exists, answer) }
        app.buttons["Back"].tap()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 5), "Back returns, and Just me was not started")
        app.buttons["choice-just-me"].tap()
        app.buttons["instrument-drums"].tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10), "an answer opens Practice")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let part = app.buttons["my-part-drums"]
        XCTAssertTrue(part.waitForExistence(timeout: 5))
        XCTAssertTrue(part.isSelected, "My part is on Drums")
        XCTAssertFalse(app.buttons["my-part-song-leader"].exists, "a Just me player is offered no Song leader")
        shoot(app, "2c-settings-my-part")
        app.buttons["my-part-guitar"].tap()
        XCTAssertTrue(app.buttons["my-part-guitar"].isSelected, "My part is back on Guitar for the tests that follow")
        app.terminate()

        // The launch arguments stand in for earlier choices (this device keeps My part between runs): Skip must leave both as they are.
        let skipped = launch(extra: ["-myPart", "Vocals"], starterSwitch: nil)
        skipped.buttons["Get started"].tap()
        skipped.buttons["choice-just-me"].tap()
        skipped.buttons["instrument-skip"].tap()
        XCTAssertTrue(skipped.navigationBars["Practice"].waitForExistence(timeout: 10), "Skip opens Practice")
        skipped.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
        XCTAssertTrue(skipped.buttons["my-part-vocals"].waitForExistence(timeout: 5))
        XCTAssertTrue(skipped.buttons["my-part-vocals"].isSelected, "Skip leaves My part as it was")
    }

    /// Intent (PLS-435): the question is for a new install's first run only, never when a Just me player reopens first run from Settings.
    func testReopenedFirstRunDoesNotAskWhatYouPlay() {
        let app = launch(state: "justMe=1", route: "settings")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        app.buttons["start-or-join-group"].tap()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 5))
        app.buttons["choice-just-me"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Just me closes first run and returns to Settings, where it was opened")
        XCTAssertFalse(app.staticTexts["What do you play?"].exists, "an installed Just me player is not asked again")
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// First run opened from Settings closes back onto Settings on both devices. On an iPhone Settings is pushed on Practice's page stack,
    /// which the root view keeps while first run is up (PLS-492 shell-place); on an iPad it is a section of the sidebar.
    /// This leaves Settings for Practice the way a person does: the iPhone's back button, which names Practice, or the iPad's sidebar.
    private func leaveSettingsForPractice(_ app: XCUIApplication) {
        if isPad { app.section("Practice").tap(); return }
        let back = app.navigationBars["Settings"].buttons["BackButton"]
        XCTAssertTrue(back.exists, "Settings has a back button")
        XCTAssertEqual(back.label, "Practice", "on an iPhone Settings sits on Practice")
        back.tap()
    }

    /// Groups is a tab on iPhone and a row of the sidebar on iPad.
    private func openGroups(_ app: XCUIApplication) {
        let tab = app.tabBars.buttons["Groups"]
        let row = app.collectionViews["Sidebar"].staticTexts["Groups"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10) || row.exists, "Groups is reachable")
        if tab.exists { tab.tap() } else { row.tap() }
    }

    /// Intent (PLS-447, "make it generic and not only for a called church"): Start a group asks band or church team, a row opens that
    /// kind's form, Back returns to Groups, and closing the sheet changes nothing.
    func testStartAGroupAsksTheKindAndBackReturns() throws {
        let app = launch(state: "justMe=1", route: "team")
        openGroups(app)
        app.buttons["start-group"].tap()
        XCTAssertTrue(app.buttons["start-group-band"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["start-group-church"].exists)
        shoot(app, "8-start-group-sheet")
        // On an iPad the sheet leaves the page beside it in view and hides it from VoiceOver, so element detection finds no element for
        // that page's text; there it is left out, as in AccessibilityAuditTests' sheets. On an iPhone, where the sheet covers the page, it stays.
        let pageBehind: XCUIAccessibilityAuditType = UIDevice.current.userInterfaceIdiom == .pad ? .elementDetection : []
        try app.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .dynamicType]).subtracting(pageBehind))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Groups"].waitForExistence(timeout: 5), "closing the sheet changes nothing")
        XCTAssertFalse(app.buttons["start-group-band"].exists)
        app.buttons["start-group"].tap()
        app.buttons["start-group-band"].tap()
        XCTAssertTrue(app.staticTexts["Start your band"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.navigationBars["Groups"].waitForExistence(timeout: 5), "Back from the band form returns to Groups")
        XCTAssertFalse(app.navigationBars["Practice"].exists)
        app.buttons["start-group"].tap()
        app.buttons["start-group-church"].tap()
        XCTAssertTrue(app.staticTexts["Create a church"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.navigationBars["Groups"].waitForExistence(timeout: 5), "Back from the church form returns to Groups")
        XCTAssertFalse(app.navigationBars["Practice"].exists)
        XCTAssertTrue(app.buttons["start-group"].exists)
    }

    /// Intent (PLS-265, the captain's "I accidentally chose Just me ... i cant go back to the welcome page and no delete or logout"):
    /// with nobody signed in, Settings says so, offers Sign in, has no Delete my account, and Start over erases the device and shows Welcome.
    /// Intent (PLS-612, "On an iPad, Settings, Sign out, Delete my account and Start over name the device the person holds (this iPad), and
    /// an iPhone keeps its words"): Settings' footers and the Start over question say this iPad on an iPad and this iPhone on an iPhone.
    func testStartOverFromSettingsWhenNobodyIsSignedIn() {
        let app = launch(state: "justMe=1", route: "settings", extra: ["-plDesignSystem", "0"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["settings-sign-in"].exists, "Settings offers Sign in to a Just me player")
        XCTAssertTrue(app.staticTexts["Not signed in"].exists)
        shoot(app, "settings-groups-footer")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "Your own songs stay on this \(thisDevice).")).firstMatch.exists,
                      "the Groups footer says the songs stay on this \(thisDevice)")
        let startOver = app.buttons["start-over"]
        app.reveal(startOver)
        XCTAssertTrue(startOver.exists, "nobody is signed in: Start over is offered")
        XCTAssertFalse(app.buttons["delete-account"].exists, "and there is no account to delete")
        shoot(app, "start-over-settings")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "Start over erases this \(thisDevice) and shows Welcome.")).firstMatch.exists,
                      "the Account footer says Start over erases this \(thisDevice)")
        XCTAssertEqual(app.words(naming: otherDevice).count, 0, "no words on Settings name the \(otherDevice)")
        startOver.tap()
        let confirm = app.buttons.matching(identifier: "start-over-confirm").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Start over asks first")
        shoot(app, "start-over-confirm")
        XCTAssertEqual(confirm.label, "Erase this \(thisDevice) and start over")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "your settings from this \(thisDevice) and shows Welcome.")).firstMatch.exists,
                      "the question says what leaves this \(thisDevice)")
        app.assertQuestion(pointsAt: startOver, "Start over")
        XCTAssertEqual(app.words(naming: otherDevice).count, 0, "no words in the question name the \(otherDevice)")
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 10), "erasing shows Welcome")
        XCTAssertTrue(app.buttons["Get started"].exists && app.buttons["I have an invite code"].exists && app.buttons["I already have an account"].exists)
        // Start over is a new start: Just me opens Practice, as on a new install, not the Settings page Start over was tapped on.
        app.buttons["Get started"].tap()
        app.buttons["choice-just-me"].tap()
        let skip = app.buttons["instrument-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "Just me asks what they play, as on a new install")
        skip.tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10), "Just me after Start over opens Practice")
        XCTAssertFalse(app.navigationBars["Settings"].exists, "Settings, where Start over was tapped, is not open")
        shoot(app, "start-over-just-me")
    }

    /// Intent (the privacy page's "Start over erases everything on this device"): a Spotify link pasted in Listen for a starter song is gone
    /// after Start over. A starter song keeps its id on every start, so a link kept under that id came back on the next Just me start.
    func testStartOverForgetsAListenLinkPastedForAStarterSong() {
        let app = launch(state: "justMe=1", route: "song-mighty-fortress")
        let listen = app.buttons["song-listen"]
        XCTAssertTrue(listen.waitForExistence(timeout: 10), "the starter song opens")
        listen.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Listen opens its sheet")
        field.tap()
        field.typeText("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)) // the sheet rises with the keyboard; tap Save where it settles
        app.buttons["listen-save"].tap()
        XCTAssertTrue(app.buttons["listen-forget"].waitForExistence(timeout: 5), "the pasted link is kept")
        shoot(app, "start-over-listen-link-kept")
        app.buttons["Close"].tap()

        app.section("Practice").tap()
        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Practice's avatar opens Settings")
        settings.tap()
        let startOver = app.buttons["start-over"]
        XCTAssertTrue(startOver.waitForExistence(timeout: 10))
        app.reveal(startOver)
        startOver.tap()
        let confirm = app.buttons.matching(identifier: "start-over-confirm").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Start over asks first")
        confirm.tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 10), "erasing shows Welcome")
        app.buttons["Get started"].tap()
        app.buttons["choice-just-me"].tap()
        let skip = app.buttons["instrument-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap()

        let library = app.section("Library")
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        // A new start lists no songs (PLS-923): the Songbook library browses the same starter song.
        XCTAssertTrue(app.openLibrary("Starter"), "the Songbook did not open")
        app.searchLibrary("Mighty Fortress")
        let song = app.buttons["song-mighty-fortress"]
        XCTAssertTrue(song.waitForExistence(timeout: 10), "the new start offers the same starter song")
        song.tap()
        XCTAssertTrue(listen.waitForExistence(timeout: 10))
        listen.tap()
        XCTAssertTrue(app.buttons["listen-open"].waitForExistence(timeout: 5), "Listen opens its sheet")
        shoot(app, "start-over-listen-after")
        XCTAssertFalse(app.buttons["listen-forget"].exists, "the link pasted before Start over came back")
        XCTAssertTrue(app.buttons["listen-save"].exists, "Listen opens on an empty field")
    }

    /// Intent (the Start over question's "This erases ... your settings from this iPhone", the privacy page's "Start over erases everything on
    /// this device"): the choices made in Settings and the metronome's sound before Start over are gone after it, the app icon included, on
    /// screen at once and when the app opens again, as on a new install. The launch leaves out the appearance and text size the other tests
    /// pass, which would stand in for this device's own choices.
    func testStartOverPutsEveryDisplayChoiceBackAsOnANewInstall() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plResetStore", "-plServer", "http://127.0.0.1:9", "-showStarterSongs", "1", "-plState", "justMe=1", "-plRoute", "settings", "-plDesignSystem",
            "0",
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        app.chooseDisplayChoices()
        app.chooseDrumBeat()
        shoot(app, "erase-settings-chosen")

        let startOver = app.buttons["start-over"]
        app.reveal(startOver)
        startOver.tap()
        let confirm = app.buttons.matching(identifier: "start-over-confirm").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Start over asks first")
        confirm.tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 10), "erasing shows Welcome")
        XCTAssertTrue(app.closeIconAlert(), "the app icon goes back to Volt by day's")
        shoot(app, "erase-welcome")
        app.openSettingsAsJustMe()
        shoot(app, "erase-settings-after")
        app.assertNewInstallChoices("after Start over")
        app.assertClickSound("after Start over")

        // A new launch reads what the device kept: nothing. It leaves out the reset, which forgets My part whatever the erase kept.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-plResetStore" }
        app.launch()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        app.assertNewInstallChoices("on the next launch")
        app.assertClickSound("on the next launch")
    }

    /// Intent (PLS-265, "I meant to start a band"): a Just me player starts or joins a group from Settings; Back returns with nothing changed.
    func testStartOrJoinAGroupFromSettingsAndBack() {
        let app = launch(state: "justMe=1", route: "settings")
        let row = app.buttons["start-or-join-group"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["choice-band"].exists && app.buttons["choice-church"].exists)
        XCTAssertTrue(app.staticTexts["You can add a band or a church team later."].exists)
        shoot(app, "start-or-join")
        app.buttons["Back"].tap()
        // Back returns to Settings, where first run was opened; the person is still a Just me player and nothing changed.
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Back leaves first run for Settings with nothing changed")
        XCTAssertTrue(app.buttons["start-or-join-group"].exists, "still a Just me player: Settings offers Start or join a group")
        shoot(app, "start-or-join-back")
        leaveSettingsForPractice(app)
        XCTAssertTrue(app.staticTexts["free-songs-count"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["free-songs-count"].label, "0 of 30 free songs")
    }

    /// Intent (PLS-320): PraiseLineup is free for now. No count, no limit, no Plus row, with the payment switch off.
    func testTheFreeAppShowsNoPurchaseAnywhere() {
        let app = launch(state: "justMe=1,own=30", route: "practice", payments: false)
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["free-songs-count"].exists, "no 30-song bar on Practice")
        XCTAssertFalse(app.buttons["More with Plus"].exists)
        let library = launch(state: "justMe=1,own=30", route: "library", payments: false)
        XCTAssertTrue(library.buttons["Add song"].waitForExistence(timeout: 10))
        library.buttons["Add song"].tap()
        XCTAssertFalse(library.staticTexts["add-song-free-count"].exists, "no count in Add song")
        library.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paste chords and lyrics")).firstMatch.tap()
        XCTAssertTrue(library.navigationBars["Paste chords and lyrics"].waitForExistence(timeout: 5), "the 31st song opens the editor")
        XCTAssertFalse(library.otherElements["plus-sheet"].exists || library.staticTexts["PraiseLineup Plus"].exists, "and never Plus")
        let settings = launch(route: "settings", payments: false)
        XCTAssertTrue(settings.staticTexts["Songbook"].waitForExistence(timeout: 10))
        XCTAssertFalse(settings.descendants(matching: .any)["plus-row"].exists, "no Plus group in Settings")
    }

    func testTheThirtyFirstSongOffersPlusInsteadOfSaving() {
        let app = launch(state: "justMe=1,own=30", route: "library")
        app.buttons["Add song"].tap()
        XCTAssertEqual(app.staticTexts["add-song-free-count"].label, "30 of 30 free songs used")
        shoot(app, "8-add-song-30")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Paste chords and lyrics")).firstMatch.tap()
        XCTAssertTrue(app.otherElements["plus-sheet"].waitForExistence(timeout: 5) || app.staticTexts["PraiseLineup Plus"].waitForExistence(timeout: 5), "Plus is offered")
        XCTAssertFalse(app.navigationBars["Paste chords and lyrics"].exists, "the editor did not open")
        shoot(app, "9-plus")
    }

    func testPracticeShowsTheCountWithTheBar() {
        let app = launch(state: "justMe=1,own=8", route: "sunday")
        XCTAssertEqual(app.staticTexts["free-songs-count"].waitForExistence(timeout: 10) ? app.staticTexts["free-songs-count"].label : "", "8 of 30 free songs")
        shoot(app, "10-practice-8-of-30")
    }

    /// Intent (PLS-435, the captain: "a guide on how to use the app ... guiding how to navigate and build list"): Practice shows a Getting started
    /// card whose steps tick themselves; building a setlist ticks its step; Hide removes the card and Settings shows it again; with no songs
    /// the setlist sheet says to add a song first.
    func testGettingStartedCardTicksHidesAndComesBackFromSettings() {
        let app = launch(state: "justMe=1")
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10))
        // The Songbook switch is on in this launch, so step one, Choose your first songs, is already done (PLS-923).
        XCTAssertEqual(app.staticTexts["guide-count"].label, "1 of 4 done")
        shoot(app, "11-practice-getting-started")
        app.buttons["guide-where"].tap()
        XCTAssertTrue(app.staticTexts["Groups"].waitForExistence(timeout: 5), "Where things are names the places")
        shoot(app, "12-where-things-are")
        app.buttons["Close"].tap()
        app.buttons["guide-buildSetlist"].tap()
        app.buttons["setlist-pick-mighty-fortress"].tap()
        app.buttons["save-setlist"].tap()
        XCTAssertTrue(app.staticTexts["guide-count"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["guide-count"].label, "2 of 4 done", "the setlist step ticked itself")
        app.buttons["guide-hide"].tap()
        XCTAssertFalse(app.staticTexts["guide-count"].exists, "Hide removes the card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
        let show = app.buttons["show-getting-started"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.tap()
        leaveSettingsForPractice(app)
        XCTAssertTrue(app.staticTexts["guide-count"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["guide-count"].label, "2 of 4 done", "Show Getting started brings the card back with its ticks")
    }

    func testBuildSetlistWithNoSongsSaysToAddASongFirst() {
        let app = launch(state: "justMe=1", starterSwitch: "0")
        let choose = app.descendants(matching: .any)["guide-chooseSongs"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10), "with no songs the card offers to choose first songs")
        XCTAssertEqual(choose.frame.minY < app.buttons["guide-openSong"].frame.minY, true, "Choose your first songs comes first")
        app.buttons["build-setlist"].tap()
        XCTAssertTrue(app.staticTexts["Add a song first"].waitForExistence(timeout: 5))
        shoot(app, "13-setlist-no-songs")
        app.buttons["setlist-go-library"].tap()
        XCTAssertTrue(app.librarySearch.waitForExistence(timeout: 5), "the button goes to the Library")
    }

    /// Intent (PLS-524, moved to the libraries-first Library): Mine is a library of its own whatever the person has, it says there are no
    /// songs while there are none, and its name is the person's to change by holding it on Library's home.
    func testTheMineLibraryIsThereFromTheStartAndCanBeRenamed() throws {
        // An iPad lists libraries in its sidebar, whose rows take no menu: a menu there fails the accessibility audit (see PadSidebar.libraryLabel).
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad's sidebar rows take no Rename menu")
        let empty = launch(state: "justMe=1", route: "library", payments: false, starterSwitch: "0")
        XCTAssertTrue(empty.staticTexts["No songs here yet."].waitForExistence(timeout: 10))
        XCTAssertTrue(empty.openLibrary("Starter"), "the Songbook is always there to browse (PLS-923)")
        empty.terminate()

        let app = launch(state: "justMe=1,own=2", route: "library", payments: false, starterSwitch: "0")
        XCTAssertTrue(app.staticTexts["My song 1"].waitForExistence(timeout: 10), "a song of your own is in Mine")
        app.showSidebar()
        let mine = app.descendants(matching: .any)["library-Mine"].firstMatch
        if !mine.exists, app.buttons["library-back"].exists { app.buttons["library-back"].tap() }
        XCTAssertTrue(mine.waitForExistence(timeout: 10), "Library's home lists Mine")
        mine.press(forDuration: 1.2)
        app.buttons["Rename"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Lyrics \u{1F3B5}")
        XCTAssertTrue(app.staticTexts["Use letters, numbers, spaces and ' ’ - . , & ( ) only."].waitForExistence(timeout: 3), "an emoji is refused with the rule")
        XCTAssertFalse(app.buttons["library-name-save"].isEnabled)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        field.typeText("Lyrics")
        app.buttons["library-name-save"].tap()

        let renamed = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'library-Mine' AND label CONTAINS 'Lyrics'")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5), "the library shows the name as typed")
        shoot(app, "library-renamed")
    }

    /// Intent (PLS-493, PRD screen 10, in the libraries-first Library): a Just me player who started a church and
    /// kept their songs finds them in Mine, and the church's library lists only the church's songs. `events=solo-leader` stands in for
    /// the church they started; its song is a ChordPro file imported at launch, before the Just me songs are added.
    func testInOneChurchYourOwnSongsAreInMineAndNotInTheChurchsLibrary() throws {
        let songFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try AccessibilityAuditTests.praiseToTheLord.write(to: songFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: songFile) }
        let state = "justMe=1,own=2,events=solo-leader"
        let app = launch(state: state, route: "library", extra: ["-plImport", songFile.path, "-plImportSave"], payments: false, starterSwitch: "0")
        let churchSong = app.staticTexts["Praise to the Lord, the Almighty, the King of Creation"]
        XCTAssertTrue(churchSong.waitForExistence(timeout: 10), "the church's song is in the Library")
        shoot(app, "one-church-church")
        XCTAssertFalse(app.staticTexts["My song 1"].exists || app.staticTexts["My song 2"].exists, "your own songs are not the church's")

        XCTAssertTrue(app.openLibrary("Mine"), "a song of your own lists Mine in one church too")
        XCTAssertTrue(app.staticTexts["My song 1"].waitForExistence(timeout: 5) && app.staticTexts["My song 2"].exists)
        XCTAssertFalse(churchSong.exists, "the church's song is not yours")
        shoot(app, "one-church-mine")
        app.terminate()

        // Settings > Library > Your library renames the tab wherever it can show.
        let settings = launch(state: state, route: "settings", payments: false, starterSwitch: "0")
        let row = settings.descendants(matching: .any)["library-name-row"].firstMatch
        for _ in 0..<8 where !row.exists { settings.swipeUp() }
        XCTAssertTrue(row.exists, "Settings offers Your library in one church with a song of your own")
    }

    /// Intent (PRD screen 10: "a tag naming whose song it is"), in the libraries-first Library: one search across the libraries names the
    /// library each song is listed under, the church's song under the church's name and each song of the person's own under Mine. The
    /// same set-up as the test above: Riverside Church is the only group, with two songs of its own.
    func testInOneChurchASearchSaysWhoseEachSongIs() throws {
        let songFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try AccessibilityAuditTests.praiseToTheLord.write(to: songFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: songFile) }
        let app = launch(state: "justMe=1,own=2,events=solo-leader", route: "library", extra: ["-plImport", songFile.path, "-plImportSave"],
                         payments: false, starterSwitch: "0")
        // An iPad opens on the church's library; the sidebar's Library row goes to Library's home. A phone goes back to it.
        if UIDevice.current.userInterfaceIdiom == .pad {
            app.showSidebar()
            app.section("Library").tap()
        } else if app.buttons["library-back"].waitForExistence(timeout: 10) {
            app.buttons["library-back"].tap()
        }
        let every = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search all libraries'")).firstMatch
        XCTAssertTrue(every.waitForExistence(timeout: 10), "Library's home has one search")
        // The field's placeholder changes once it takes focus, so the app types into whatever has the keyboard.
        every.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "tapping the search brings up the keyboard")
        app.typeText("o")
        func header(_ text: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }
        XCTAssertTrue(header("Riverside Church · ").waitForExistence(timeout: 10), "the church's song is listed under the church's name")
        XCTAssertTrue(header("Mine · ").exists, "the person's own songs are listed under Mine")
        shoot(app, "one-church-row-tags")
    }
}
