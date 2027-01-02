// the lineup editor's and Add from library's Last used marks on a leader's phone, a leader removing a passed date
// from Earlier, and a coming and a passed date page with a plain setlist showing its Setlist heading once, in line
// with Who plays what, and a person in one church or one band starting or joining another group from its page
// (`GroupsUITests`)
//
// Also described together with `DeviceWordsUITests`: see the comment at the top of `DeviceWordsUITests.swift`.

import XCTest

/// Intent (PLS-12, PRD L "Several groups"): with two or more groups, Home lists every group's coming dates soonest first, each tagged with
/// its group's kind; Groups lists your groups and offers Start a group and Join with a code; Library opens on the person's libraries with one
/// search across them, and Add song asks where the song goes; Leave is on the group's Members page. The tabs read Home and Groups whatever
/// groups a person is in (issue #1268). Ruth Jansen, a drummer in New Life Church and The Wanderers, is seeded by `-plState groups=2`; no
/// server stands behind her. With PL_SHOTS_DIR set the journey also photographs each step, for the pictures that go with the change.
/// Intent (PLS-618, "On an iPad, every sentence outside Settings and the account questions that names the device says this iPad, and an
/// iPhone keeps its words"): the Leave sheet and Add song's Photos row names the device the test runs on.
final class GroupsUITests: UITestCase {
    private func launch(_ route: String = "sunday", dark: Bool = false, state: String = "groups=2") -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", route, "-plState", state, "-smallestTextSize", "14", "-myPart", "Drums",
                    "-appearance", dark ? "Dark" : "Light", "-showStarterSongs", "1",
                ], freshRoot: true))
        return app
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// A tab on iPhone, a sidebar row on iPad.
    private func section(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let tab = app.tabBars.buttons[name]
        return tab.appears(within: 2) ? tab : app.collectionViews["Sidebar"].staticTexts[name]
    }

    /// Intent (issue #1739 named the band on its songs): a band's own screens say band where a church's say team.
    func testABandsScreensNameTheBand() {
        var app = launch("lineup-editor", state: "band=1")
        func expect(_ label: String, _ name: String, inSheet: Bool = false) {
            let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            XCTAssertTrue(text.appears(within: 8), "\(name): \(label)")
            if text.exists && !isPad && !inSheet { app.reveal(text) }
            shoot(name)
        }
        expect("A playlist or recording for the band.", "band-editor-link")
        expect("Publish and notify the band", "band-editor-publish")
        app = launch("lineup-editor", state: "band=1")
        let song = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "lineup-")).firstMatch
        XCTAssertTrue(song.appears(within: 8), "a song of the setlist")
        song.tap()
        expect("Key this gig", "band-song-sheet-key", inSheet: true)
        expect("Note for this gig", "band-song-sheet-note", inSheet: true)
        expect("Save for this gig", "band-song-sheet-save", inSheet: true)
        app = launch("sunday", state: "band=1")
        expect("Edit parts", "band-next-gig")
        expect("bandmates ready", "band-next-gig-ready")
        app = launch("notifications", state: "band=1")
        expect("A notification names your band", "band-notifications")
        expect("A gig you play on has its songs", "band-notification-setlist")
        expect("Your part in a gig changes", "band-notification-rota")
        expect("A leader posts to the band or adds an event", "band-notification-announcements")
        expect("Band posts", "band-notification-posts")
        expect("A bandmate shares a post", "band-notification-post")
        XCTAssertTrue(app.switches["Schedule changes"].exists, "band-notification-post: Schedule changes")
        app = launch("date-not-sent", state: "band=1,notSent=1")
        expect("The band has not seen this date.", "band-date-not-sent")
        app = launch("team-feed", state: "band=1,notSent=1")
        expect("The band has not seen this post.", "band-post-not-sent")
        app = launch("settings", state: "band=1")
        let stageFocus = app.buttons["stage-focus-setup"]
        XCTAssertTrue(stageFocus.appears(within: 8), "band-settings: Stage Focus setup")
        app.reveal(stageFocus)
        shoot("band-settings")
        XCTAssertTrue(app.staticTexts["Gig"].exists, "band-settings: Gig")
        XCTAssertTrue(app.switches["Add my gigs to Calendar"].exists, "band-settings: Add my gigs to Calendar")
    }

    /// Intent (issue #1773, the church's words a band still read): a band's Schedule asks for the days a person can't play, and says that the
    /// leaders see them as they fill the parts, for bands have no rota.
    func testABandsAwayDatesSpeakOfPlaying() {
        let app = launch("team")
        let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
        XCTAssertTrue(band.appears(within: 8), "Groups lists the band")
        band.tap()
        let schedule = app.buttons["Schedule"]
        XCTAssertTrue(schedule.appears(within: 5), "the band's page has its Schedule")
        schedule.tap()
        let away = app.buttons["away-dates"]
        XCTAssertTrue(away.appears(within: 5), "the Schedule offers Away dates")
        shoot("band-away-row")
        XCTAssertTrue(away.label.contains("Mark the days you can't play"), away.label)
        away.tap()
        XCTAssertTrue(app.buttons["away-add"].appears(within: 5), "the Away dates sheet opens")
        shoot("band-away-sheet")
        XCTAssertTrue(app.words("Your leaders see these days when they fill the parts").firstMatch.exists)
    }

    func testLineupListsBothGroupsDatesSoonestFirstWithTheirKinds() {
        let app = launch()
        XCTAssertTrue(section("Home", in: app).appears(within: 8), "the first tab is Home")
        XCTAssertTrue(section("Groups", in: app).appears(within: 3), "the fourth tab is Groups")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "This week")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Coming up"].appears(within: 3))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'"))
        XCTAssertEqual(rows.count, 5, "three Wanderers dates and two New Life Sundays")
        let labels = (0..<rows.count).map { rows.element(boundBy: $0).label }
        XCTAssertTrue(labels[0].contains("Band") && labels[0].contains("The Wanderers"), "the Friday gig is first: \(labels[0])")
        XCTAssertTrue(labels[1].contains("Church"), "Sunday comes after Friday: \(labels[1])")
        XCTAssertTrue(labels.contains { $0.contains("you: drums") })
        shoot("lineup")
    }

    /// Intent (the ask in full): "Nothing saved from a date's page, setlist or Roles sheet ever changes another group than the one the page
    /// was opened for." The setlist editor of New Life's next date is still up on Home when the band is opened on the Groups tab.
    func testTheSetlistEditorOfOneGroupDoesNotTurnIntoAnotherGroupsWhenThatOneOpens() {
        let app = launch("lineup-editor", state: "groups=2,repro=leads")
        let add = app.buttons["Add from library"]
        XCTAssertTrue(add.appears(within: 8), "the editor of New Life's next date is open")
        shoot("setlist-editor-own-group")
        section("Groups", in: app).tap()
        let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
        XCTAssertTrue(band.appears(within: 5), "Groups lists the band")
        band.tap()
        XCTAssertTrue(app.navigationBars["The Wanderers"].appears(within: 5), "the band's page opens")
        section("Home", in: app).tap()
        let told = app.staticTexts["Another group is open now, so this can't be saved to New Life Church."]
        XCTAssertTrue(told.appears(within: 5), "the page says why it saves nothing")
        XCTAssertFalse(add.exists, "the editor now edits the band's gig")
        shoot("setlist-editor-other-group")
    }

    /// Intent (the captain: "see the last 2 sundays line up"): Home lists each group's last two past dates under Earlier without a tap, a
    /// tap opens that date's songs as a read-only page, and "All earlier dates" lists every one.
    func testEarlierListsPastDatesAndOpensAReadOnlyPage() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2,earlier=1", "-smallestTextSize", "14", "-myPart", "Drums", "-appearance", "Light",
                    "-showStarterSongs", "1",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Earlier"].appears(within: 8), "an Earlier list sits under Coming up")
        app.swipeUp()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'"))
        XCTAssertTrue(rows.firstMatch.appears(within: 3))
        XCTAssertEqual(rows.count, 3, "New Life's last two Sundays and the band's last gig")
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("1 song"), rows.element(boundBy: 0).label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'")).count, 5, "Coming up is unchanged")
        shoot("earlier-list")
        app.buttons["earlier-all"].tap()
        XCTAssertTrue(app.navigationBars["All earlier dates"].appears(within: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'")).count, 4, "every past date")
        shoot("earlier-all")
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'")).element(boundBy: 0)
        // The seed gives the band's gig the second song and each past Sunday the first.
        let expected = first.identifier.contains("gig-past-1") ? "House of the Rising Sun" : "Great Is Thy Faithfulness"
        first.tap()
        XCTAssertTrue(app.staticTexts["Passed"].appears(within: 5), "the page says it has passed")
        XCTAssertTrue(app.staticTexts[expected].exists, "the tapped date's setlist shows")
        XCTAssertFalse(app.buttons["date-stage"].exists, "no Start stage mode")
        XCTAssertFalse(app.buttons["edit-date"].exists)
        XCTAssertFalse(app.buttons["edit-setlist"].exists)
        XCTAssertFalse(app.buttons["assign-parts"].exists)
        shoot("earlier-date-page")
        // PLS-886: the captain asked to practise a passed date in stage mode; it plays alone and the top bar says Practice.
        let practise = app.buttons["date-practise"]
        XCTAssertTrue(practise.exists, "Practise in stage mode sits on a passed date")
        practise.tap()
        XCTAssertTrue(app.descendants(matching: .any)["stage-mode"].appears(within: 5), "stage mode opens on the date's songs")
        XCTAssertTrue(app.descendants(matching: .any)["stage-practice"].exists, "the top bar says Practice")
        XCTAssertFalse(app.descendants(matching: .any)["stage-following"].appears(within: 1))
        shoot("earlier-date-practice")
    }

    /// Intent (issue #950): a date page with songs in a plain setlist, coming or passed, shows its Setlist heading once, its left edge in line
    /// with the page's other section label, "Who plays what". New Life Church plans each Sunday as one setlist with no named sets; its coming
    /// Sunday (today, with one song: `repro=church-songs`) and its last one are read. A leader's page is read, as it puts Edit setlist beside
    /// the heading on the coming Sunday.
    func testADatePageWithAPlainSetlistShowsItsSetlistHeadingOnce() {
        continueAfterFailure = true
        for passed in [false, true] {
            let app = launch(
                LaunchScenario(
                    arguments: [
                        "-plRoute", "sunday", "-plState", "groups=2,earlier=1,events=leader,repro=church-songs", "-smallestTextSize", "14",
                        "-myPart", "Drums", "-appearance", "Light", "-showStarterSongs", "1",
                    ], freshRoot: true))
            let page = passed ? "passed" : "coming"
            // The band's dates are first under Coming up and, on a Saturday or a Sunday, under Earlier (issue #857).
            let rows = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS 'Church'", passed ? "earlier-date-" : "lineup-date-"))
            XCTAssertTrue(app.staticTexts["Coming up"].appears(within: 8), "Home did not open")
            for _ in 0..<6 where !rows.firstMatch.isHittable { app.swipeUp() }
            rows.firstMatch.tap()
            let parts = app.staticTexts["Who plays what"]
            XCTAssertTrue(parts.appears(within: 5), "the \(page) New Life Sunday's page did not open")
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch.exists, "the \(page) Sunday has no songs")
            let headings = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Setlist'")).allElementsBoundByIndex
            XCTAssertEqual(headings.count, 1, "the \(page) page's Setlist headings: \(headings.map(\.label))")
            if let heading = headings.first {
                XCTAssertEqual(
                    heading.frame.minX, parts.frame.minX, accuracy: 0.5, "the \(page) page's \"\(heading.label)\" is out of line with Who plays what")
            }
            shoot("plain-setlist-\(page)")
            app.terminate()
        }
    }

    /// Intent (the captain: "a way to delete the schedule for sun 15, as this is a mistake"): a leader opens a passed date from Earlier,
    /// removes it after one confirmation, and it is gone from Earlier.
    func testALeaderRemovesAPassedDateFromEarlier() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2,earlier=1,events=leader", "-smallestTextSize", "14", "-myPart", "Drums", "-appearance",
                    "Light", "-showStarterSongs", "1",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Earlier"].appears(within: 8))
        app.swipeUp()
        // The person leads only the church. Earlier lists the newest date first, which on a Saturday or a Sunday is the band's past
        // Friday gig, where they only drum and see no Remove (issue #857).
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-' AND label CONTAINS 'Church'"))
        XCTAssertTrue(rows.firstMatch.appears(within: 3))
        shoot("remove-before-earlier")
        let id = rows.element(boundBy: 0).identifier
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Passed"].appears(within: 5))
        let remove = app.buttons["remove-service"]
        XCTAssertTrue(remove.appears(within: 3), "a leader sees Remove on a passed date")
        app.reveal(remove)
        shoot("remove-button")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove for good"].appears(within: 5))
        app.assertQuestion(pointsAt: remove, "a date's own page")
        app.buttons["Remove for good"].tap()
        XCTAssertTrue(app.staticTexts["Earlier"].appears(within: 8), "the page closed back to the list")
        XCTAssertTrue(app.buttons[id].waitForNonExistence(timeout: 5), "the removed date is still under Earlier")
        shoot("remove-after-earlier")
    }

    /// Intent (the captain: "to help me plan if that song I already used in a previous Sunday"): in the setlist editor and in Add from
    /// library, a song shows "Last used" with its date, amber when that was one of the 2 dates before this one and grey otherwise.
    func testSetlistEditorMarksWhenASongWasLastUsed() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2,earlier=1,lastused=1", "-smallestTextSize", "14", "-myPart", "Drums", "-appearance",
                    "Light", "-showStarterSongs", "1",
                ], freshRoot: true))
        // The first New Life Sunday on Home (the band's Friday gig is sooner).
        let sunday = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-' AND label CONTAINS 'Church'")).firstMatch
        XCTAssertTrue(sunday.appears(within: 8))
        sunday.tap()
        XCTAssertTrue(app.buttons["edit-setlist"].appears(within: 5), "a leader can edit the next Sunday's setlist")
        app.buttons["edit-setlist"].tap()
        XCTAssertTrue(app.buttons["Add from library"].appears(within: 10), "the setlist editor opened")
        app.buttons["Add from library"].tap()
        let fount = app.buttons["add-11111111-1111-1111-1111-111111111111"]
        let wayfaring = app.buttons["add-own-wayfaring"]
        // The Songbook is on, so the sheet lists 1,182 songs and draws only the rows near the top: each marked song is found by searching for it.
        let search = app.textFields["Title, artist or key"]
        search.tap()
        search.typeText("Wayfaring")
        XCTAssertTrue(wayfaring.appears(within: 5))
        XCTAssertTrue(wayfaring.label.contains("Last used"), wayfaring.label)
        // Narrowed to the two marked songs so a picture shows them: "Wayfaring" is grey, "Great Is Thy Faithfulness" amber.
        shoot("last-used-add-grey")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 9))
        search.typeText("Great Is Thy")
        XCTAssertTrue(fount.appears(within: 5))
        XCTAssertTrue(fount.label.contains("Last used"), fount.label)
        shoot("last-used-add")
        fount.tap()
        let row = app.buttons["lineup-11111111-1111-1111-1111-111111111111"]
        XCTAssertTrue(row.appears(within: 5))
        XCTAssertTrue(row.label.contains("last used"), "VoiceOver reads the mark with the row: \(row.label)")
        shoot("last-used-editor")
    }

    func testTappingALineupDateOpensThatDatesOwnPageAndTheCardShowsProgressAndKind() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Coming up"].appears(within: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] ' · Gig'")).firstMatch.exists, "the next card names the kind")
        XCTAssertTrue(app.otherElements["lineup-progress"].exists || app.staticTexts["lineup-progress"].exists, "the next card shows practice progress")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'"))
        XCTAssertTrue((1...3).contains { rows.element(boundBy: $0).label.contains("Rehearsal") })
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["date-stage"].appears(within: 5), "a date opens its own page, not the group's first page")
        shoot("lineup-date-page")
    }

    func testGroupsListsMyGroupsAndOpeningOneShowsItsOwnFeedWithLeave() {
        let app = launch("team")
        XCTAssertTrue(app.staticTexts["Church · 2 people · drums"].appears(within: 8))
        XCTAssertTrue(app.staticTexts["Band · 4 people · drums"].exists)
        XCTAssertTrue(app.buttons["Start a group"].exists)
        XCTAssertFalse(app.buttons["Start a band"].exists || app.buttons["Create a church team"].exists, "the card names no kind")
        XCTAssertTrue(app.buttons["Join with a code"].exists)
        shoot("groups")
        app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"].tap()
        shoot("group-opened")
        XCTAssertTrue(app.buttons["Members"].appears(within: 5))
        XCTAssertFalse(app.buttons["start-or-join-group"].exists, "with two groups the list's card offers it, not each group's page")
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["4 members"].appears(within: 3))
        let leave = app.buttons["Leave The Wanderers"]
        for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
        XCTAssertTrue(leave.appears(within: 3))
        leave.tap()
        XCTAssertTrue(app.staticTexts["Leave The Wanderers?"].appears(within: 3))
        XCTAssertTrue(app.staticTexts["Your own songs stay yours"].exists)
        XCTAssertTrue(app.staticTexts["Join again any time with a new code."].exists)
        shoot("leave")
        // PLS-618: the sheet names the device the person holds, "this iPad" on an iPad, and an iPhone keeps "this phone".
        XCTAssertTrue(
            app.words("Its songs, dates and feed leave this \(thisDeviceWord)").firstMatch.exists,
            "the Leave sheet says the group's songs, dates and feed leave this \(thisDeviceWord)")
        XCTAssertEqual(app.wordsNamingAnotherDevice.count, 0, "no words on the Leave sheet name another device")
    }

    /// Intent (docs/PRD.md journey 12 and issue #1458: "A person in exactly one church or band can start a group, or join one with a code,
    /// from inside the app"): the page of their one group offers both, on Feed, Schedule and Members, and Back returns to that page.
    func testAPersonInOneChurchCanStartOrJoinAnotherGroup() { startsOrJoins(from: "announce=1", titled: "Sunday band", as: "one-church") }

    func testAPersonInOneBandCanStartOrJoinAnotherGroup() { startsOrJoins(from: "band=1,announce=0", titled: "The Wanderers", as: "one-band") }

    private func startsOrJoins(from state: String, titled title: String, as shot: String) {
        let app = launch("team", state: state)
        let page = app.navigationBars[title]
        XCTAssertTrue(page.appears(within: 10), "with one group, Groups opens that group's page")
        shoot("\(shot)-feed")
        let more = app.buttons["start-or-join-group"]
        XCTAssertTrue(more.appears(within: 5), "the page of a person's one group offers Start or join a group")
        XCTAssertEqual(more.label, "Start or join a group")
        for (row, form) in [("start-group-band", "Start your band"), ("start-group-church", "Create a church")] {
            more.tap()
            app.buttons["Start a group"].tap()
            XCTAssertTrue(app.buttons[row].appears(within: 5), "Start a group asks band or church team")
            app.buttons[row].tap()
            XCTAssertTrue(app.staticTexts[form].appears(within: 5), "\(row) opens its form")
            app.buttons["Back"].tap()
            XCTAssertTrue(page.appears(within: 5), "Back from \(form) returns to the group's page")
        }
        for segment in ["Schedule", "Members"] {
            app.buttons[segment].firstMatch.tap()
            XCTAssertTrue(more.appears(within: 5), "\(segment) offers it too")
            shoot("\(shot)-\(segment.lowercased())")
        }
        more.tap()
        XCTAssertTrue(app.buttons["Join with a code"].appears(within: 5))
        shoot("\(shot)-menu")
        app.buttons["Join with a code"].tap()
        XCTAssertTrue(app.textFields["invite-code"].appears(within: 5), "Join with a code opens the code page")
        app.buttons["Back"].tap()
        XCTAssertTrue(page.appears(within: 5), "Back from the code returns to the group's page")
    }

    /// Intent (PRD 6.2 L, PLS-277): "iPad: the sidebar lists Home, Library, Tools and Groups, with each group by name under Groups when there
    /// are two or more, and Settings." Opening a group's row opens that group's own Feed, Schedule and Members.
    func testPadSidebarListsEachGroupByNameAndOpensItsPage() throws {
        try XCTSkipUnless(isPad, "only the iPad has the sidebar")
        let app = launch()
        let sidebar = app.collectionViews["Sidebar"]
        XCTAssertTrue(sidebar.staticTexts["Home"].appears(within: 8))
        XCTAssertTrue(sidebar.staticTexts["Library"].exists && sidebar.staticTexts["Tools"].exists)
        XCTAssertTrue(sidebar.staticTexts["New Life Church"].firstMatch.exists, "the church is listed by name")
        let band = sidebar.staticTexts["The Wanderers"].firstMatch
        XCTAssertTrue(band.exists, "the band is listed by name")
        shoot("pad-sidebar-before-tap")
        band.tap()
        XCTAssertTrue(app.buttons["Members"].appears(within: 5), "the group opens its own page")
        XCTAssertTrue(app.buttons["Schedule"].exists && app.buttons["Feed"].exists)
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["4 members"].appears(within: 3), "it is The Wanderers' page")
        shoot("pad-sidebar-group")
    }

    /// Intent (captain, PLS-89): "I want to be able to change icons of the churches and change colors so I don't confuse the churches."
    /// Holding a group on Groups opens Icon and color; Save keeps the pick, which the sheet then shows as selected; Cancel changes nothing.
    func testHoldingAGroupOpensIconAndColorAndASavedPickIsKept() {
        let app = launch("team")
        let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
        XCTAssertTrue(band.appears(within: 8))
        shoot("look-groups-before")
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Icon and color"].appears(within: 3))
        XCTAssertEqual(app.buttons["look-color-gold"].isSelected, true, "a first band starts gold")
        XCTAssertEqual(app.buttons["look-icon-wave"].isSelected, true, "and with the wave")
        app.buttons["look-color-berry"].tap()
        app.buttons["look-icon-dove"].tap()
        XCTAssertEqual(app.buttons["look-color-berry"].isSelected, true)
        shoot("look-sheet")
        app.buttons["look-cancel"].tap()
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertEqual(app.buttons["look-color-gold"].appears(within: 3) && app.buttons["look-color-gold"].isSelected, true, "Cancel changed nothing")
        app.buttons["look-color-gray"].tap()
        app.buttons["look-icon-folder"].tap()
        app.buttons["look-save"].tap()
        XCTAssertTrue(app.buttons["Start a group"].appears(within: 3), "Save closes the sheet")
        shoot("look-groups-after")
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertEqual(
            app.buttons["look-color-gray"].appears(within: 3) && app.buttons["look-color-gray"].isSelected, true,
            "the saved colour is the one shown, gray for a group too (issue #1270)")
        XCTAssertEqual(app.buttons["look-icon-folder"].isSelected, true, "and the saved icon")
    }

    /// A library's row on Library's home, found by the name it carries.
    private func libraryRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'library-' AND label CONTAINS %@", name)).firstMatch
    }

    func testLibraryHasARowForEachGroupAndAddSongAsksWhereItGoes() {
        let app = launch("library")
        for name in ["Mine", "New Life Church", "The Wanderers", "Songbook"] {
            XCTAssertTrue(libraryRow(name, in: app).appears(within: 8), "library \(name)")
        }
        libraryRow("The Wanderers", in: app).tap()
        XCTAssertTrue(app.staticTexts["House of the Rising Sun"].appears(within: 3), "the band's song shows in its library")
        XCTAssertFalse(app.staticTexts["Great Is Thy Faithfulness"].exists, "New Life's song does not")
        shoot("library-band")
        if app.buttons["library-back"].exists { app.buttons["library-back"].tap() }
        libraryRow("New Life Church", in: app).tap()
        let faithfulness = app.staticTexts["Great Is Thy Faithfulness"]
        let list = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
        // The list builds a row as it scrolls near the screen (PLS-567), so a song far down is found by scrolling to it. The swipe is on
        // the Library list itself: on an iPad the middle of the screen is the song pane beside it, which does not scroll the list.
        for _ in 0..<25 where !faithfulness.exists { list.swipeUp(velocity: .fast) }
        XCTAssertTrue(faithfulness.appears(within: 3), "the list scrolls to Great Is Thy Faithfulness")
        // A member does not lead New Life Church, so its library has no Add song; Library's home has one.
        app.buttons["library-back"].tap()
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.staticTexts["Add to"].appears(within: 3), "Add song asks where the song goes")
        XCTAssertTrue(app.buttons["Mine"].exists || app.staticTexts["Mine"].exists)
        app.buttons["add-song-import"].tap()
        shoot("add-song")
        // PLS-618: Photos, under Import a chord sheet, says the picture is read on this iPad on an iPad, and an iPhone keeps "this phone".
        XCTAssertTrue(
            app.words("A picture of a chord sheet, read on this \(thisDeviceWord)").firstMatch.exists,
            "Photos says the picture is read on this \(thisDeviceWord)")
        XCTAssertEqual(app.wordsNamingAnotherDevice.count, 0, "no words on Add song name another device")
    }

    /// PLS-1204 and model rule 6 ("a song is saved where Add to stood when it arrived"): on an iPad Combine songs stays open beside the Library,
    /// whose plus button can change Add to before Save. The combined song goes where Add to stood when Combine songs opened.
    func testACombinedSongGoesWhereAddToStoodWhenCombineOpenedEvenAfterThePlusButtonChangedIt() throws {
        try XCTSkipUnless(isPad, "Combine songs stays open beside the Library only on an iPad")
        let app = launch("library", state: "groups=2,repro=leads")
        XCTAssertTrue(app.buttons["Add song"].appears(within: 10))
        let groupRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'add-to-' AND identifier != 'add-to-mine'"))
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.buttons["add-to-mine"].appears(within: 5))
        let group = groupRows.firstMatch
        XCTAssertTrue(group.appears(within: 5), "the person leads a group, so Add song offers it")
        let groupName = group.label.components(separatedBy: ",").first ?? group.label
        group.tap()
        app.buttons["add-song-create"].tap()
        app.buttons["add-song-combine"].tap()
        let name = app.textFields["Song name"]
        XCTAssertTrue(name.appears(within: 10), "Combine songs opened beside the Library")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (name.value as? String ?? "").count) + "Pinned Medley")
        // The Library's plus button sets Add to back to Mine while Combine songs stays open.
        app.buttons["Add song"].tap()
        app.buttons["add-to-mine"].tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].appears(within: 5))
        app.buttons["Save"].tap()
        // Library's home counts each library's songs: the group had one and Mine had one, so the group now has two and Mine still one.
        app.section("Library").tap()
        let groupRow = libraryRow(groupName, in: app)
        XCTAssertTrue(groupRow.appears(within: 5))
        XCTAssertTrue(groupRow.label.contains("2 songs"), "the song is in \(groupName), where Add to stood: \(groupRow.label)")
        XCTAssertTrue(
            libraryRow("Mine", in: app).label.contains("1 song"), "the song did not follow the plus button into Mine: \(libraryRow("Mine", in: app).label)")
    }

    /// Intent (the songs read model task): Combine songs picks each of its two songs from a sheet that lists every listed song and finds one by a search,
    /// so a church with thousands of songs does not build a menu entry for each; the picked song takes the slot.
    func testCombineSongsPicksASongFromTheSheetByASearch() {
        let app = launch("combine", state: "groups=2")
        let first = app.buttons["First song"]
        XCTAssertTrue(first.appears(within: 10), "Combine songs shows its first song picker")
        first.tap()
        let search = app.textFields["Title, artist or key"]
        XCTAssertTrue(search.appears(within: 5), "the picker opens a sheet with a search")
        shoot("combine-sheet")
        search.tap()
        search.typeText("zzzzqq")
        XCTAssertTrue(app.staticTexts["No songs match “zzzzqq”."].appears(within: 5), "a search that finds nothing says so")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        search.typeText("Dove Divine")
        let dove = app.descendants(matching: .any)["combine-pick-come-holy-spirit-dove-divine"].firstMatch
        XCTAssertTrue(dove.appears(within: 5), "the search finds Come, Holy Spirit, Dove Divine")
        XCTAssertFalse(app.descendants(matching: .any)["combine-pick-ah-holy-jesus"].firstMatch.exists, "the search leaves out a song that does not match")
        dove.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 2), "picking a song closes the sheet")
        XCTAssertTrue(app.staticTexts["Come, Holy Spirit, Dove Divine"].firstMatch.exists, "the first slot now holds the picked song")
        shoot("combine-picked")
    }

    /// Intent (issue #1646): the song sheet lists the other slot's song, and picking it keeps the page and the name typed on it; the page then works on
    /// that one song, shown for each slot, until Save opens the new song.
    func testCombineSongsStaysOpenWithOneSongInBothSlots() {
        let device = isPad ? "ipad" : "iphone"
        let app = launch("combine", state: "groups=2")
        let name = app.textFields["Song name"]
        XCTAssertTrue(name.appears(within: 10), "Combine songs opened")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (name.value as? String ?? "").count) + "Dove Twice\n")
        // iOS picks where in the name the tap puts the cursor, so words of the old name may stay behind the typed ones.
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'Dove Twice'"), object: name)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 10), .completed, "the typed name did not show")
        let typed = name.value as? String ?? ""
        let verses = app.buttons.matching(identifier: "Add Verse 1 from Come, Holy Spirit, Dove Divine")
        for slot in ["First song", "Second song"] {
            app.buttons[slot].tap()
            let search = app.textFields["Title, artist or key"]
            XCTAssertTrue(search.appears(within: 5), "the picker opens a sheet with a search")
            search.tap()
            search.typeText("Dove Divine")
            let dove = app.buttons["combine-pick-come-holy-spirit-dove-divine"].firstMatch
            XCTAssertTrue(dove.appears(within: 5), "\(slot): the sheet leaves out Come, Holy Spirit, Dove Divine")
            dove.tap()
            XCTAssertTrue(search.waitForNonExistence(timeout: 5), "picking a song closes the sheet")
            shoot("combine-\(device)-one-song-in-\(slot.prefix(while: \.isLetter).lowercased())")
            XCTAssertTrue(verses.firstMatch.appears(within: 5), "\(slot): the page closed or shows no sections")
            // The page draws its preview, where it used to close, only once the order holds a section.
            if slot == "First song" { verses.firstMatch.tap() }
        }
        XCTAssertEqual(verses.count, 2, "each slot shows its song's sections")
        XCTAssertEqual(name.value as? String, typed, "the typed name is gone")
        verses.element(boundBy: 1).tap()
        app.swipeUp()
        shoot("combine-\(device)-one-song-twice-order")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[typed].firstMatch.appears(within: 10), "Save did not open the new song")
        shoot("combine-\(device)-one-song-twice-saved")
    }

    /// Intent (VISION.md, "Songs belong to whoever brought them"; docs/PRD.md section 8, rule 1): a song added to Mine is offered no group's song and
    /// says why, and a song added to a group takes that group's songs, also when the other group was the open one. `CombineTargetsTests` runs every pair.
    func testCombineSongsOffersAGroupsSongsOnlyForASongAddedToThatGroup() {
        let device = isPad ? "ipad" : "iphone"
        var app = launch("library", state: "groups=2,repro=leads")
        XCTAssertTrue(libraryRow("Mine", in: app).appears(within: 20))
        app.openFirstSongOfCombine()
        XCTAssertTrue(app.buttons["source-mine"].exists)
        XCTAssertFalse(app.buttons["source-group"].exists, "a song added to Mine is offered the open group's songs")
        shoot("combine-\(device)-first-song-sheet-mine")
        app.searchSongSheet("Great Is Thy")
        XCTAssertTrue(app.staticTexts["No songs match “Great Is Thy”."].appears(within: 5), "New Life Church's song is offered for a song added to Mine")
        XCTAssertTrue(app.staticTexts["A group's songs stay in that group, so a song of your own cannot use them."].exists, "the sheet does not say why")
        shoot("combine-\(device)-group-song-search-mine")

        app.terminate()
        app = launch("library", state: "groups=2,repro=leads")
        XCTAssertTrue(libraryRow("The Wanderers", in: app).appears(within: 20))
        libraryRow("The Wanderers", in: app).tap()
        XCTAssertTrue(app.staticTexts["House of the Rising Sun"].appears(within: 5))
        app.openFirstSongOfCombine()
        XCTAssertTrue(app.buttons["source-group"].exists, "a song added to The Wanderers is not offered their songs")
        shoot("combine-\(device)-first-song-sheet-band")
        app.buttons["combine-pick-22222222-2222-2222-2222-222222222222"].tap()
        let section = app.buttons["Add Verse 1 from House of the Rising Sun"]
        XCTAssertTrue(section.appears(within: 5), "the picked song did not take the slot")
        section.tap()
        shoot("combine-\(device)-page-band")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        // The Library was left on The Wanderers' own list; its home counts every library's songs. On iPad that list is still beside the song,
        // and opening the sidebar would cover its way back.
        if !isPad { app.section("Library").tap() }
        XCTAssertTrue(app.buttons["library-back"].appears(within: 5))
        app.buttons["library-back"].tap()
        let band = libraryRow("The Wanderers", in: app)
        XCTAssertTrue(band.appears(within: 5))
        XCTAssertTrue(band.label.contains("2 songs"), "the new song is not with The Wanderers' own: \(band.label)")
        XCTAssertTrue(libraryRow("Mine", in: app).label.contains("1 song"), libraryRow("Mine", in: app).label)
        XCTAssertTrue(libraryRow("New Life Church", in: app).label.contains("1 song"), libraryRow("New Life Church", in: app).label)
        shoot("combine-\(device)-library-band")
    }

    func testAMemberOfBothGroupsLeavingTheBandGoesBackToSundayAndTeam() throws {
        throw XCTSkip("Leaving needs the server; the unit test GroupsTests covers it against the server's answers")
    }

    func testLineupAndGroupsPassTheAccessibilityAudit() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Coming up"].appears(within: 8))
        try app.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .dynamicType]))
        let again = launch("team")
        XCTAssertTrue(again.buttons["Start a group"].appears(within: 8))
        try again.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .dynamicType]))
    }
}
