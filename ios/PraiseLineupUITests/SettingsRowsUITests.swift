// the Settings rows that open a page (Icons and colors, Notifications, Design system and its groups, upright and on its side), and Settings keeping its place when the phone switches between light and dark

import XCTest

/// Intent (task PREB-46's goal): "On an iPad, tapping Notifications in Settings opens the Notifications page, upright and on its side,
/// and any other Settings row that links to a page does the same." Those rows are Notifications and Design system, and Design system's
/// own rows link through the same route. The iPhone reaches them through its own stack, so it walks them too.
final class SettingsRowsUITests: UITestCase {
    private var problems: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    private func launch(_ route: String) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", route, "-plDesignSystem", "1", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                ], freshRoot: true))
        return app
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Taps a row, looks inside its page, then goes back. A row that does not open is noted and the walk goes on, so one run names every row that fails.
    private func open(_ title: String, from parent: String, in app: XCUIApplication, _ way: String, inside: () -> Void = {}) {
        // A row reads its title, then whatever else it shows: "Notifications, Off", "Feed, PostCard".
        let row = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title), ")).firstMatch
        guard row.appears(within: 10) else {
            problems.append("\(way): \(parent) has no \(title) row")
            return
        }
        // Under the title bar, where turning the phone can leave it, a row counts as hittable, and a tap there scrolls the page to its top.
        let covered = app.navigationBars[parent].frame.maxY - row.frame.minY
        if row.isHittable, covered > 0 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: covered + 40)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
        row.tap()
        guard app.navigationBars[title].appears(within: 10) else {
            shoot("\(way)-\(title)-did-not-open")
            problems.append("\(way): \(title) did not open")
            return
        }
        shoot("\(way)-\(title)")
        inside()
        app.buttons["BackButton"].tap()
        if !app.navigationBars[parent].appears(within: 10) { problems.append("\(way): Back from \(title) did not reach \(parent)") }
    }

    private func walkTheRows(in app: XCUIApplication, _ way: String) {
        XCTAssertTrue(app.navigationBars["Settings"].appears(within: 15), "Settings did not open")
        open("Icons and colors", from: "Settings", in: app, way) {
            for id in ["look-of-Mine", "look-of-Starter"] where !app.buttons[id].appears(within: 5) {
                problems.append("\(way): Icons and colors lists no \(id)")
            }
        }
        open("Notifications", from: "Settings", in: app, way) {
            if !app.switches["Setlist published"].appears(within: 5) { problems.append("\(way): the Notifications page shows no switches") }
        }
        // Task goal: Settings > Contact and privacy opens a page with the contact address, the privacy policy and the takedown address.
        open("Contact and privacy", from: "Settings", in: app, way) {
            for id in ["contact-address", "takedown-address"] where !app.buttons[id].appears(within: 5) {
                problems.append("\(way): Contact and privacy shows no \(id) row")
            }
            open("Privacy policy", from: "Contact and privacy", in: app, way)
        }
        open("Design system", from: "Settings", in: app, way) {
            for group in ["Colours and type", "Core", "Forms", "Lists", "Navigation", "Music", "Feedback", "Feed"] {
                open(group, from: "Design system", in: app, way)
            }
        }
    }

    func testTheRowsOpenTheirPagesUprightAndAfterTurningOnItsSide() {
        let app = launch("settings")
        walkTheRows(in: app, "upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["library-looks-row"].standsStill(within: 10), "Settings did not come to rest on its side")
        walkTheRows(in: app, "turned")
        XCTAssertEqual(problems, [], "a Settings row did not open its page")
    }

    /// Started on its side, on another section, and into Settings through the sidebar, as a person gets there.
    func testTheRowsOpenTheirPagesOnAnIPadStartedOnItsSide() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "the sidebar is the iPad's")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch("team")
        let sidebar = app.collectionViews["Sidebar"]
        XCTAssertTrue(sidebar.appears(within: 15), "the sidebar did not show")
        sidebar.staticTexts["Settings"].tap()
        walkTheRows(in: app, "on-its-side")
        XCTAssertEqual(problems, [], "a Settings row did not open its page")
    }

    /// A page left open when a person moves to another section is gone when they come back, and its row still opens it once: one Back returns to Settings.
    func testARowOpensItsPageOnceAfterLeavingSettingsWithThePageOpen() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "the sidebar is the iPad's")
        let app = launch("settings")
        XCTAssertTrue(app.navigationBars["Settings"].appears(within: 15), "Settings did not open")
        let notifications = app.buttons.matching(NSPredicate(format: "label == 'Notifications' OR label BEGINSWITH 'Notifications, '")).firstMatch
        notifications.tap()
        XCTAssertTrue(app.navigationBars["Notifications"].appears(within: 10), "Notifications did not open")
        let sidebar = app.collectionViews["Sidebar"]
        sidebar.staticTexts["Groups"].tap()
        XCTAssertTrue(app.navigationBars["Sunday band"].appears(within: 10), "the group's page did not open")
        sidebar.staticTexts["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].appears(within: 10), "coming back did not show Settings")
        notifications.tap()
        XCTAssertTrue(app.navigationBars["Notifications"].appears(within: 10), "Notifications did not open again")
        app.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].appears(within: 10), "one Back did not return to Settings")
    }

    /// Intent (issue #1422): "Settings stays where the person scrolled it when the iPhone switches between light and dark mode". A church
    /// admin's page is the longest, and shorter ones never moved. Each place has its own launch: only the first switch after one moved the page.
    func testSettingsStaysWhereItWasScrolledWhenThePhoneSwitchesBetweenLightAndDark() throws {
        let device = XCUIDevice.shared
        let phone = device.appearance
        addTeardownBlock { device.appearance = phone }
        for (place, swipes, id) in [("part way", 1, "language-row"), ("at its end", 6, "link-apple")] {
            device.appearance = .light
            let app = launch(LaunchScenario(route: "settings", state: "events=solo-admin", arguments: ["-appearance", "Automatic"], freshRoot: true))
            XCTAssertTrue(app.navigationBars["Settings"].appears(within: 15), "Settings did not open")
            for _ in 0..<swipes { app.swipeUp() }
            let row = app.descendants(matching: .any)[id].firstMatch
            app.waitUntilIdle()
            let scrolled = row.frame
            XCTAssertTrue(row.isHittable, "\(place): \(id) is not on the screen")
            shoot("settings-\(place)-1-light")
            for (step, look) in [("2-dark", XCUIDevice.Appearance.dark), ("3-light-again", .light)] {
                let ground = try pageColor(of: app)
                device.appearance = look
                let deadline = Date().addingTimeInterval(10)
                while try pageColor(of: app) == ground, Date() < deadline {}
                XCTAssertNotEqual(try pageColor(of: app), ground, "\(place), \(step): the page kept its look")
                let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in row.frame != scrolled }, object: nil)
                moved.isInverted = true
                let result = XCTWaiter().wait(for: [moved], timeout: 2)
                shoot("settings-\(place)-\(step)")
                if result != .completed { problems.append("\(place), \(step): \(id) went from \(scrolled.minY) to \(row.frame.minY)") }
            }
            app.terminate()
        }
        XCTAssertEqual(problems, [], "Settings moved when the phone switched its look")
    }

    /// The page's colour beside the status bar's clock.
    private func pageColor(of app: XCUIApplication) throws -> String {
        try StatusBarClockReading(XCUIScreen.main.screenshot(), above: 50, of: app).pageHex
    }

    /// Intent (issue #1270, the owner's answer "A Settings list, and holding a library"): Settings, Library, Icons and colors lists every
    /// group and every other library, and each row opens that library's icon and colour. The Church section no longer has a row for it.
    func testIconsAndColorsListsEveryLibraryAndEachOpensItsSheet() {
        let app = launch(
            LaunchScenario(route: "sunday", state: "groups=2", arguments: ["-smallestTextSize", "14", "-appearance", "Light", "-showStarterSongs", "1"]))
        let row = app.buttons["library-looks-row"]
        app.buttons["Settings, Ruth Jansen"].tap()
        XCTAssertTrue(row.appears(within: 10), "Settings has no Icons and colors row")
        app.reveal(row)
        row.tap()
        XCTAssertTrue(app.navigationBars["Icons and colors"].appears(within: 10), "Icons and colors did not open")
        shoot("icons-and-colors")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'look-of-'"))
        let names = rows.allElementsBoundByIndex.map(\.label)
        for name in ["New Life Church", "The Wanderers", "Mine", "Songbook"] {
            XCTAssertEqual(names.filter { $0.hasPrefix(name) }.count, 1, "one row for \(name): \(names)")
        }
        for index in 0..<names.count {
            rows.element(boundBy: index).tap()
            let preview = app.descendants(matching: .any)["look-preview"].firstMatch
            XCTAssertTrue(preview.appears(within: 5), "\(names[index]) did not open its sheet")
            let name = names[index].components(separatedBy: ", ")[0]
            XCTAssertTrue(preview.label.contains(name), "the sheet of \(name) shows \(preview.label)")
            app.buttons["look-cancel"].tap()
            XCTAssertTrue(preview.waitForNonExistence(timeout: 5))
        }
    }

    /// Intent (PLS-325, the captain's ask "switch Dutch in the app"): Settings has a Language row that shows the language in use and,
    /// tapped, brings iOS Settings to the front, where iOS keeps the per-app Language choice.
    func testTheLanguageRowOpensIOSSettings() {
        let app = launch("settings")
        XCTAssertTrue(app.navigationBars["Settings"].appears(within: 15), "Settings did not open")
        let row = app.buttons["language-row"]
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.exists, "Settings shows no Language row")
        XCTAssertTrue(row.label.contains("English"), "the Language row does not name the language in use: \(row.label)")
        shoot("settings-language-row")
        row.tap()
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(preferences.wait(for: .runningForeground, timeout: 15), "the Language row did not bring iOS Settings to the front")
        preferences.terminate()
        app.activate()
    }
}
