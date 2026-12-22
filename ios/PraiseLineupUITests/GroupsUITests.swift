// the lineup editor's and Add from library's Last used marks on a leader's phone, a leader removing a passed date
// from Earlier, and a coming and a passed date page with a plain setlist showing its Setlist heading once, in line
// with Who plays what (`GroupsUITests`)
//
// Also described together with `DeviceWordsUITests`: see the comment at the top of `DeviceWordsUITests.swift`.

import XCTest

/// Intent (PLS-12, PRD L "Several groups"): "With two or more groups the first tab is Lineup and lists every group's coming dates soonest
/// first, each tagged with its group's kind; Groups lists your groups and offers Start a group and Join with a code;
/// Library has chips for each group and Add song asks where the song goes; Leave is on the group's Members page." Ruth Jansen, a drummer
/// in New Life Church and The Wanderers, is seeded by `-plState groups=2`; no server stands behind her. With PL_SHOTS_DIR set the
/// journey also photographs each step, for the pictures that go with the change.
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
        return tab.waitForExistence(timeout: 2) ? tab : app.collectionViews["Sidebar"].staticTexts[name]
    }

    func testLineupListsBothGroupsDatesSoonestFirstWithTheirKinds() {
        let app = launch()
        XCTAssertTrue(section("Lineup", in: app).waitForExistence(timeout: 8), "the first tab is Lineup")
        XCTAssertTrue(section("Groups", in: app).waitForExistence(timeout: 3), "the fourth tab is Groups")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "This week")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 3))
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'"))
        XCTAssertEqual(rows.count, 5, "three Wanderers dates and two New Life Sundays")
        let labels = (0..<rows.count).map { rows.element(boundBy: $0).label }
        XCTAssertTrue(labels[0].contains("Band") && labels[0].contains("The Wanderers"), "the Friday gig is first: \(labels[0])")
        XCTAssertTrue(labels[1].contains("Church"), "Sunday comes after Friday: \(labels[1])")
        XCTAssertTrue(labels.contains { $0.contains("you: drums") })
        shoot("lineup")
    }

    /// Intent (the captain: "see the last 2 sundays line up"): Lineup lists each group's last two past dates under Earlier without a tap, a
    /// tap opens that date's songs as a read-only page, and "All earlier dates" lists every one.
    func testEarlierListsPastDatesAndOpensAReadOnlyPage() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2,earlier=1", "-smallestTextSize", "14", "-myPart", "Drums", "-appearance", "Light",
                    "-showStarterSongs", "1",
                ], freshRoot: true))
        XCTAssertTrue(app.staticTexts["Earlier"].waitForExistence(timeout: 8), "an Earlier list sits under Coming up")
        app.swipeUp()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
        XCTAssertEqual(rows.count, 3, "New Life's last two Sundays and the band's last gig")
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("1 song"), rows.element(boundBy: 0).label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'")).count, 5, "Coming up is unchanged")
        shoot("earlier-list")
        app.buttons["earlier-all"].tap()
        XCTAssertTrue(app.navigationBars["All earlier dates"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'")).count, 4, "every past date")
        shoot("earlier-all")
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-'")).element(boundBy: 0)
        // The seed gives the band's gig the second song and each past Sunday the first.
        let expected = first.identifier.contains("gig-past-1") ? "House of the Rising Sun" : "Great Is Thy Faithfulness"
        first.tap()
        XCTAssertTrue(app.staticTexts["Passed"].waitForExistence(timeout: 5), "the page says it has passed")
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
        XCTAssertTrue(app.descendants(matching: .any)["stage-mode"].waitForExistence(timeout: 5), "stage mode opens on the date's songs")
        XCTAssertTrue(app.descendants(matching: .any)["stage-practice"].exists, "the top bar says Practice")
        XCTAssertFalse(app.descendants(matching: .any)["stage-following"].exists)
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
            XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 8), "Lineup did not open")
            for _ in 0..<6 where !rows.firstMatch.isHittable { app.swipeUp() }
            rows.firstMatch.tap()
            let parts = app.staticTexts["Who plays what"]
            XCTAssertTrue(parts.waitForExistence(timeout: 5), "the \(page) New Life Sunday's page did not open")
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
        XCTAssertTrue(app.staticTexts["Earlier"].waitForExistence(timeout: 8))
        app.swipeUp()
        // The person leads only the church. Earlier lists the newest date first, which on a Saturday or a Sunday is the band's past
        // Friday gig, where they only drum and see no Remove (issue #857).
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'earlier-date-' AND label CONTAINS 'Church'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
        shoot("remove-before-earlier")
        let id = rows.element(boundBy: 0).identifier
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Passed"].waitForExistence(timeout: 5))
        let remove = app.buttons["remove-service"]
        if !remove.exists { app.swipeUp() }
        XCTAssertTrue(remove.waitForExistence(timeout: 3), "a leader sees Remove on a passed date")
        shoot("remove-button")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove for good"].waitForExistence(timeout: 5))
        app.buttons["Remove for good"].tap()
        XCTAssertTrue(app.staticTexts["Earlier"].waitForExistence(timeout: 8), "the page closed back to the list")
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
        // The first New Life Sunday on Lineup (the band's Friday gig is sooner).
        let sunday = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-' AND label CONTAINS 'Church'")).firstMatch
        XCTAssertTrue(sunday.waitForExistence(timeout: 8))
        sunday.tap()
        XCTAssertTrue(app.buttons["edit-setlist"].waitForExistence(timeout: 5), "a leader can edit the next Sunday's setlist")
        app.buttons["edit-setlist"].tap()
        XCTAssertTrue(app.buttons["Add from library"].waitForExistence(timeout: 10), "the setlist editor opened")
        app.buttons["Add from library"].tap()
        let fount = app.buttons["add-11111111-1111-1111-1111-111111111111"]
        let wayfaring = app.buttons["add-own-wayfaring"]
        // The Songbook is on, so the sheet lists 1,182 songs and draws only the rows near the top: each marked song is found by searching for it.
        let search = app.textFields["Title, artist or key"]
        search.tap()
        search.typeText("Wayfaring")
        XCTAssertTrue(wayfaring.waitForExistence(timeout: 5))
        XCTAssertTrue(wayfaring.label.contains("Last used"), wayfaring.label)
        // Narrowed to the two marked songs so a picture shows them: "Wayfaring" is grey, "Great Is Thy Faithfulness" amber.
        shoot("last-used-add-grey")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 9))
        search.typeText("Great Is Thy")
        XCTAssertTrue(fount.waitForExistence(timeout: 5))
        XCTAssertTrue(fount.label.contains("Last used"), fount.label)
        shoot("last-used-add")
        fount.tap()
        let row = app.buttons["lineup-11111111-1111-1111-1111-111111111111"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("last used"), "VoiceOver reads the mark with the row: \(row.label)")
        shoot("last-used-editor")
    }

    func testTappingALineupDateOpensThatDatesOwnPageAndTheCardShowsProgressAndKind() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] ' · Gig'")).firstMatch.exists, "the next card names the kind")
        XCTAssertTrue(app.otherElements["lineup-progress"].exists || app.staticTexts["lineup-progress"].exists, "the next card shows practice progress")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'"))
        XCTAssertTrue((1...3).contains { rows.element(boundBy: $0).label.contains("Rehearsal") })
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["date-stage"].waitForExistence(timeout: 5), "a date opens its own page, not the group's first page")
        shoot("lineup-date-page")
    }

    func testGroupsListsMyGroupsAndOpeningOneShowsItsOwnFeedWithLeave() {
        let app = launch("team")
        XCTAssertTrue(app.staticTexts["Church · 2 people · drums"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Band · 4 people · drums"].exists)
        XCTAssertTrue(app.buttons["Start a group"].exists)
        XCTAssertFalse(app.buttons["Start a band"].exists || app.buttons["Create a church team"].exists, "the card names no kind")
        XCTAssertTrue(app.buttons["Join with a code"].exists)
        shoot("groups")
        app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"].tap()
        shoot("group-opened")
        XCTAssertTrue(app.buttons["Members"].waitForExistence(timeout: 5))
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["4 members"].waitForExistence(timeout: 3))
        let leave = app.buttons["Leave The Wanderers"]
        for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
        XCTAssertTrue(leave.waitForExistence(timeout: 3))
        leave.tap()
        XCTAssertTrue(app.staticTexts["Leave The Wanderers?"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Your own songs stay yours"].exists)
        XCTAssertTrue(app.staticTexts["Join again any time with a new code."].exists)
        shoot("leave")
        // PLS-618: the sheet names the device the person holds, "this iPad" on an iPad, and an iPhone keeps "this phone".
        XCTAssertTrue(
            app.words("Its songs, dates and feed leave this \(thisDeviceWord)").firstMatch.exists,
            "the Leave sheet says the group's songs, dates and feed leave this \(thisDeviceWord)")
        XCTAssertEqual(app.wordsNamingAnotherDevice.count, 0, "no words on the Leave sheet name another device")
    }

    /// Intent (PRD 6.2 L, PLS-277): "iPad: the sidebar lists Lineup, Library, Tools and each group by name." Opening a group's row opens
    /// that group's own Feed, Schedule and Members.
    func testPadSidebarListsEachGroupByNameAndOpensItsPage() throws {
        try XCTSkipUnless(isPad, "only the iPad has the sidebar")
        let app = launch()
        let sidebar = app.collectionViews["Sidebar"]
        XCTAssertTrue(sidebar.staticTexts["Lineup"].waitForExistence(timeout: 8))
        XCTAssertTrue(sidebar.staticTexts["Library"].exists && sidebar.staticTexts["Tools"].exists)
        XCTAssertTrue(sidebar.staticTexts["New Life Church"].firstMatch.exists, "the church is listed by name")
        let band = sidebar.staticTexts["The Wanderers"].firstMatch
        XCTAssertTrue(band.exists, "the band is listed by name")
        shoot("pad-sidebar-before-tap")
        band.tap()
        XCTAssertTrue(app.buttons["Members"].waitForExistence(timeout: 5), "the group opens its own page")
        XCTAssertTrue(app.buttons["Schedule"].exists && app.buttons["Feed"].exists)
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["4 members"].waitForExistence(timeout: 3), "it is The Wanderers' page")
        shoot("pad-sidebar-group")
    }

    /// Intent (captain, PLS-89): "I want to be able to change icons of the churches and change colors so I don't confuse the churches."
    /// Holding a group on Groups opens Icon and color; Save keeps the pick, which the sheet then shows as selected; Cancel changes nothing.
    func testHoldingAGroupOpensIconAndColorAndASavedPickIsKept() {
        let app = launch("team")
        let band = app.buttons["group-A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"]
        XCTAssertTrue(band.waitForExistence(timeout: 8))
        shoot("look-groups-before")
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Icon and color"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["look-color-gold"].isSelected, true, "a first band starts gold")
        XCTAssertEqual(app.buttons["look-icon-wave"].isSelected, true, "and with the wave")
        app.buttons["look-color-berry"].tap()
        app.buttons["look-icon-dove"].tap()
        XCTAssertEqual(app.buttons["look-color-berry"].isSelected, true)
        shoot("look-sheet")
        app.buttons["look-cancel"].tap()
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertEqual(app.buttons["look-color-gold"].waitForExistence(timeout: 3) && app.buttons["look-color-gold"].isSelected, true, "Cancel changed nothing")
        app.buttons["look-color-berry"].tap()
        app.buttons["look-icon-cross"].tap()
        app.buttons["look-save"].tap()
        XCTAssertTrue(app.buttons["Start a group"].waitForExistence(timeout: 3), "Save closes the sheet")
        shoot("look-groups-after")
        band.press(forDuration: 1.2)
        app.buttons["Icon and color"].firstMatch.tap()
        XCTAssertEqual(
            app.buttons["look-color-berry"].waitForExistence(timeout: 3) && app.buttons["look-color-berry"].isSelected, true,
            "the saved colour is the one shown")
        XCTAssertEqual(app.buttons["look-icon-cross"].isSelected, true, "and the saved icon")
    }

    /// A library's row on Library's home, found by the name it carries.
    private func libraryRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'library-' AND label CONTAINS %@", name)).firstMatch
    }

    func testLibraryHasARowForEachGroupAndAddSongAsksWhereItGoes() {
        let app = launch("library")
        for name in ["Mine", "New Life Church", "The Wanderers", "Songbook"] {
            XCTAssertTrue(libraryRow(name, in: app).waitForExistence(timeout: 8), "library \(name)")
        }
        libraryRow("The Wanderers", in: app).tap()
        XCTAssertTrue(app.staticTexts["House of the Rising Sun"].waitForExistence(timeout: 3), "the band's song shows in its library")
        XCTAssertFalse(app.staticTexts["Great Is Thy Faithfulness"].exists, "New Life's song does not")
        shoot("library-band")
        if app.buttons["library-back"].exists { app.buttons["library-back"].tap() }
        libraryRow("New Life Church", in: app).tap()
        let faithfulness = app.staticTexts["Great Is Thy Faithfulness"]
        let list = app.scrollViews.containing(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
        // The list builds a row as it scrolls near the screen (PLS-567), so a song far down is found by scrolling to it. The swipe is on
        // the Library list itself: on an iPad the middle of the screen is the song pane beside it, which does not scroll the list.
        for _ in 0..<25 where !faithfulness.exists { list.swipeUp(velocity: .fast) }
        XCTAssertTrue(faithfulness.waitForExistence(timeout: 3), "the list scrolls to Great Is Thy Faithfulness")
        // A member does not lead New Life Church, so its library has no Add song; Library's home has one.
        app.buttons["library-back"].tap()
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.staticTexts["Add to"].waitForExistence(timeout: 3), "Add song asks where the song goes")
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
        XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 10))
        let groupRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'add-to-' AND identifier != 'add-to-mine'"))
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.buttons["add-to-mine"].waitForExistence(timeout: 5))
        let group = groupRows.firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 5), "the person leads a group, so Add song offers it")
        let groupName = group.label.components(separatedBy: ",").first ?? group.label
        group.tap()
        app.buttons["add-song-create"].tap()
        app.buttons["add-song-combine"].tap()
        let name = app.textFields["Song name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "Combine songs opened beside the Library")
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (name.value as? String ?? "").count) + "Pinned Medley")
        // The Library's plus button sets Add to back to Mine while Combine songs stays open.
        app.buttons["Add song"].tap()
        app.buttons["add-to-mine"].tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        // Library's home counts each library's songs: the group had one and Mine had one, so the group now has two and Mine still one.
        app.section("Library").tap()
        let groupRow = libraryRow(groupName, in: app)
        XCTAssertTrue(groupRow.waitForExistence(timeout: 5))
        XCTAssertTrue(groupRow.label.contains("2 songs"), "the song is in \(groupName), where Add to stood: \(groupRow.label)")
        XCTAssertTrue(
            libraryRow("Mine", in: app).label.contains("1 song"), "the song did not follow the plus button into Mine: \(libraryRow("Mine", in: app).label)")
    }

    /// Intent (the songs read model task): Combine songs picks each of its two songs from a sheet that lists every listed song and finds one by a search,
    /// so a church with thousands of songs does not build a menu entry for each; the picked song takes the slot.
    func testCombineSongsPicksASongFromTheSheetByASearch() {
        let app = launch("combine", state: "groups=2")
        let first = app.buttons["First song"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), "Combine songs shows its first song picker")
        first.tap()
        let search = app.textFields["Title, artist or key"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the picker opens a sheet with a search")
        shoot("combine-sheet")
        search.tap()
        search.typeText("zzzzqq")
        XCTAssertTrue(app.staticTexts["No songs match “zzzzqq”."].waitForExistence(timeout: 5), "a search that finds nothing says so")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        search.typeText("Dove Divine")
        let dove = app.descendants(matching: .any)["combine-pick-come-holy-spirit-dove-divine"].firstMatch
        XCTAssertTrue(dove.waitForExistence(timeout: 5), "the search finds Come, Holy Spirit, Dove Divine")
        XCTAssertFalse(app.descendants(matching: .any)["combine-pick-ah-holy-jesus"].firstMatch.exists, "the search leaves out a song that does not match")
        dove.tap()
        XCTAssertFalse(search.waitForExistence(timeout: 2), "picking a song closes the sheet")
        XCTAssertTrue(app.staticTexts["Come, Holy Spirit, Dove Divine"].firstMatch.exists, "the first slot now holds the picked song")
        shoot("combine-picked")
    }

    func testAMemberOfBothGroupsLeavingTheBandGoesBackToSundayAndTeam() throws {
        throw XCTSkip("Leaving needs the server; the unit test GroupsTests covers it against the server's answers")
    }

    func testLineupAndGroupsPassTheAccessibilityAudit() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 8))
        try app.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .dynamicType]))
        let again = launch("team")
        XCTAssertTrue(again.buttons["Start a group"].waitForExistence(timeout: 8))
        try again.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .dynamicType]))
    }
}
