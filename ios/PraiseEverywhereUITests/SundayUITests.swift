import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "marking a song ready updates the ring on This Sunday", and the Schedule
/// lets the leader assign people (design ScheduleView) while a member only sees who is on.
final class SundayUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route, "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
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
