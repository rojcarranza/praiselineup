import XCTest

/// Intent (PLS-12, PRD L "Several groups"): "With two or more groups the first tab is Lineup and lists every group's coming dates soonest
/// first, each tagged with its group's kind; Groups lists your groups and offers Start a group and Join with a code;
/// Library has chips for each group and Add song asks where the song goes; Leave is on the group's Members page." Ruth Jansen, a drummer
/// in New Life Church and The Wanderers, is seeded by `-plState groups=2`; no server stands behind her. With PL_SHOTS_DIR set the
/// journey also photographs each step, for the pictures that go with the change.
final class GroupsUITests: UITestCase {
    private func launch(_ route: String = "sunday", dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-plState", "groups=2", "-smallestTextSize", "14", "-myPart", "Drums",
                               "-appearance", dark ? "Dark" : "Light", "-showStarterSongs", "1"]
        app.launch()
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
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "sunday", "-plResetStore", "-plState", "groups=2,earlier=1", "-smallestTextSize", "14", "-myPart", "Drums", "-appearance", "Light", "-showStarterSongs", "1"]
        app.launch()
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
    }

    func testTappingALineupDateOpensThatDatesOwnPageAndTheCardShowsProgressAndKind() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Coming up"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] ' · Gig'")).firstMatch.exists, "the next card names the kind")
        XCTAssertTrue(app.otherElements["lineup-progress"].exists || app.staticTexts["lineup-progress"].exists, "the next card shows practice progress")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-'"))
        XCTAssertTrue(rows.element(boundBy: 1).label.contains("Rehearsal") || rows.element(boundBy: 2).label.contains("Rehearsal") || rows.element(boundBy: 3).label.contains("Rehearsal"))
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
        XCTAssertEqual(app.buttons["look-color-berry"].waitForExistence(timeout: 3) && app.buttons["look-color-berry"].isSelected, true, "the saved colour is the one shown")
        XCTAssertEqual(app.buttons["look-icon-cross"].isSelected, true, "and the saved icon")
    }

    func testLibraryHasAChipForEachGroupAndAddSongAsksWhereItGoes() {
        let app = launch("library")
        for chip in ["All", "Mine", "New Life Church", "The Wanderers", "Starter"] {
            XCTAssertTrue(app.buttons[chip].waitForExistence(timeout: 8), "chip \(chip)")
        }
        app.buttons["The Wanderers"].tap()
        XCTAssertTrue(app.staticTexts["House of the Rising Sun"].waitForExistence(timeout: 3), "the band's song shows under its chip")
        XCTAssertFalse(app.staticTexts["Great Is Thy Faithfulness"].exists, "New Life's song does not")
        shoot("library-band")
        app.buttons["All"].tap()
        XCTAssertTrue(app.staticTexts["Great Is Thy Faithfulness"].waitForExistence(timeout: 3))
        app.buttons["Add song"].tap()
        XCTAssertTrue(app.staticTexts["Add to"].waitForExistence(timeout: 3), "Add song asks where the song goes")
        XCTAssertTrue(app.buttons["Mine"].exists || app.staticTexts["Mine"].exists)
        shoot("add-song")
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
