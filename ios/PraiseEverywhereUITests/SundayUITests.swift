import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "marking a song ready updates the ring on This Sunday", and the Schedule
/// lets the leader assign people (design ScheduleView) while a member only sees who is on.
final class SundayUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route, "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + extra
        if !state.isEmpty { app.launchArguments += ["-peState", state] }
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testMarkingASongReadyUpdatesTheRing() {
        let app = launch(route: "sunday")
        XCTAssertTrue(element(app, "0 of 5 songs ready").waitForExistence(timeout: 10), "the ring did not show 0 of 5")
        XCTAssertTrue(app.staticTexts["5 songs left to practise"].exists)
        element(app, "song-holy").tap()
        XCTAssertTrue(app.buttons["Key, D"].waitForExistence(timeout: 10), "the song did not open")
        // Mark ready sits under the chart's last page; on a short screen (the iPhone Duo's cover display) the hymn pages,
        // so the pages are turned until it shows, as a person would.
        let mark = app.buttons["Mark ready"]
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !mark.waitForExistence(timeout: 2), chart.exists, turns < 4 { chart.swipeLeft(); turns += 1 }
        XCTAssertTrue(mark.exists, "Mark ready did not show after \(turns) page turns")
        mark.tap()
        XCTAssertTrue(app.buttons["Ready"].waitForExistence(timeout: 5))
        // On an iPhone the song covers This Sunday; go back (the iPhone Duo's cover display puts the back button in a side rail,
        // not a navigation bar). On an iPad both are on screen.
        if !element(app, "1 of 5 songs ready").waitForExistence(timeout: 2) {
            let back = app.buttons["BackButton"]
            if back.waitForExistence(timeout: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        XCTAssertTrue(element(app, "1 of 5 songs ready").waitForExistence(timeout: 5), "the ring did not move to 1 of 5")
        XCTAssertTrue(app.staticTexts["4 songs left to practise"].exists)
        app.terminate()
    }

    /// Intent (PREB-14, the two-simulator check): the member marks the lineup ready song after song. On the iPad the second
    /// tap on the lineup left the first song's chart in place, so the member could never mark the second song.
    func testOpeningAnotherLineupSongShowsItsChart() {
        let app = launch(route: "sunday", state: "readySongs=holy")
        XCTAssertTrue(element(app, "1 of 5 songs ready").waitForExistence(timeout: 10), "the ring did not show 1 of 5")
        element(app, "song-holy").tap()
        XCTAssertTrue(readyButton(app, "Ready").waitForExistence(timeout: 5), "Holy, Holy, Holy did not open as the song already marked ready")
        if !element(app, "song-fount").isHittable { // on an iPhone the song covers This Sunday
            let back = app.buttons["BackButton"]
            if back.waitForExistence(timeout: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        element(app, "song-fount").tap()
        XCTAssertTrue(readyButton(app, "Mark ready").waitForExistence(timeout: 5), "Come Thou Fount did not open in place of Holy, Holy, Holy")
    }

    /// Intent (the captain, 2 November 2026): remove the Mark ready toggle from the Library: "I only want that features when I'm
    /// practicing the current lineup only, not all the songs in the library". Amazing Grace is in the lineup and in the Library;
    /// opened from the Library no page of its chart offers Mark ready, and opened from This Sunday its last page still does.
    /// The Library lists the starter hymn only with the Starter songs switch on, which is off by default.
    func testMarkReadyShowsOnlyOnASongOpenedFromTheLineup() {
        let library = launch(route: "library", extra: ["-showStarterSongs", "1"])
        element(library, "song-grace").tap()
        XCTAssertTrue(library.buttons["Display"].waitForExistence(timeout: 10), "Amazing Grace did not open from the Library")
        let chart = library.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        // Every page, up to the last one, where the lineup's song keeps the toggle.
        for _ in 0..<5 {
            XCTAssertFalse(library.buttons["Mark ready"].waitForExistence(timeout: 2), "the Library's song offers Mark ready on \(chart.exists ? chart.label : "its chart")")
            guard chart.exists, let page = chart.label.split(separator: " ").last, !chart.label.hasPrefix("Chart page \(page) of") else { break }
            chart.swipeLeft()
        }
        library.terminate()

        let sunday = launch(route: "sunday")
        element(sunday, "song-grace").tap()
        XCTAssertTrue(readyButton(sunday, "Mark ready").waitForExistence(timeout: 5), "the lineup's Amazing Grace did not offer Mark ready")
        sunday.terminate()
    }

    /// The ready button under the chart's last page; a short screen pages the hymn, so the pages are turned until it shows.
    private func readyButton(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let button = app.buttons[label]
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !button.waitForExistence(timeout: 2), chart.exists, turns < 4 { chart.swipeLeft(); turns += 1 }
        return button
    }

    func testLeaderFillsAnOpenRoleFromTheSchedule() {
        let app = launch(route: "schedule")
        let edit = app.buttons["Edit Sunday 15 November"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "the Schedule did not show the leader's Edit")
        // 15 November (bass) and 22 November (drums) each show one open role.
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "label == '1 open'"))
        XCTAssertEqual(open.count, 2, "two Sundays did not show an open role")
        XCTAssertFalse(element(app, "Bass, Sam Mulder").exists)
        edit.tap()
        let bass = element(app, "assign-Bass")
        XCTAssertTrue(bass.waitForExistence(timeout: 5), "the assign sheet did not open")
        bass.tap()
        let sam = app.buttons["Sam Mulder"]
        XCTAssertTrue(sam.waitForExistence(timeout: 5), "the people chips did not show")
        sam.tap()
        app.buttons["Save and notify team"].tap()
        XCTAssertTrue(app.buttons["Save and notify team"].waitForNonExistence(timeout: 5), "the sheet did not close")
        XCTAssertTrue(element(app, "Bass, Sam Mulder").waitForExistence(timeout: 5), "the card did not show Sam on bass")
        XCTAssertEqual(open.count, 1, "15 November still shows an open role, or 22 November lost its own")
        app.terminate()
    }

    func testMemberSeesWhoIsOnWithoutEditing() {
        let app = launch(route: "schedule", state: "me=member")
        XCTAssertTrue(element(app, "You're on").waitForExistence(timeout: 10), "the member's card did not say You're on")
        XCTAssertTrue(element(app, "Keys, you").exists)
        XCTAssertTrue(app.buttons["Can't make it? Tell Anna"].exists)
        XCTAssertFalse(app.buttons["Edit Sunday 1 November"].exists, "a member can edit the schedule")
        XCTAssertFalse(app.buttons["Add service"].exists)
        app.terminate()
    }
}
