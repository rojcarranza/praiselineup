// Moved from ios/README.md, where this suite was described (README line 91):
//
// `ChurchEventsUITests` adds, edits and deletes an event as a leader, reads as a member and finds the Calendar link
// as a church admin (`PL_SHOTS_DIR` photographs them).

import XCTest

/// Intent (PLS-491 piece 2): a church group has church events. A leader adds, edits and deletes one on the Schedule, a member only
/// reads them, and church admins reach the Calendar link in Members.
final class ChurchEventsUITests: UITestCase {
    private func launch(_ route: String, _ state: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", state]
        app.launch()
        return app
    }

    private func firstEvent(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'church-event-AAAAAAAA'")).firstMatch
    }

    func testALeaderAddsEditsAndDeletesAChurchEvent() {
        let app = launch("schedule", "events=solo-leader")
        let add = app.buttons["new-church-event"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "a leader sees New church event")
        XCTAssertTrue(firstEvent(in: app).exists, "the church's events are on the Schedule")
        add.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the form opened")
        XCTAssertFalse(app.buttons["save-church-event"].isEnabled, "an event with no title cannot be saved")
        title.tap()
        title.typeText("Prayer night")
        app.buttons["save-church-event"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prayer night'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the new event is on the Schedule")
        row.tap()
        XCTAssertTrue(app.staticTexts["church-event-title"].waitForExistence(timeout: 5))
        app.buttons["edit-church-event"].tap()
        let edited = app.textFields.firstMatch
        XCTAssertTrue(edited.waitForExistence(timeout: 5))
        edited.tap()
        edited.typeText(" together")
        app.buttons["save-church-event"].tap()
        XCTAssertTrue(app.staticTexts["Prayer night together"].waitForExistence(timeout: 5), "the edit shows on the event page")
        app.buttons["delete-church-event"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).element(boundBy: 1)
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
        XCTAssertTrue(app.buttons["new-church-event"].waitForExistence(timeout: 5), "back on the Schedule")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prayer night'")).firstMatch.exists, "the event is gone")
    }

    func testAMemberReadsEventsAndHasNoEditControls() {
        let app = launch("schedule", "events=solo-member")
        XCTAssertTrue(firstEvent(in: app).waitForExistence(timeout: 10), "a member sees the church events")
        XCTAssertFalse(app.buttons["new-church-event"].exists, "a member cannot add one")
        firstEvent(in: app).tap()
        XCTAssertTrue(app.staticTexts["church-event-title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["edit-church-event"].exists)
        XCTAssertFalse(app.buttons["delete-church-event"].exists)
    }

    func testAChurchAdminSeesTheCalendarLinkInMembers() {
        let app = launch("team-members", "events=solo-admin")
        XCTAssertTrue(app.descendants(matching: .any)["calendar-link-section"].firstMatch.waitForExistence(timeout: 10), "the Calendar link is in Members")
    }

    func testAMemberHasNoCalendarLink() {
        let app = launch("team-members", "events=solo-member")
        // The Members page is up (an iPad has no tab bar to wait for).
        XCTAssertTrue(app.buttons["members-roles"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["calendar-link-section"].firstMatch.waitForExistence(timeout: 2))
    }

    /// Pictures for review, on request: `PL_SHOTS_DIR` names the folder.
    func testPhotographTheEventScreens() throws {
        let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] ?? ""
        try XCTSkipIf(folder.isEmpty, "PL_SHOTS_DIR is not set; this only runs on request")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        func shoot(_ name: String) throws {
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
        let leader = launch("schedule", "events=solo-leader")
        XCTAssertTrue(leader.buttons["new-church-event"].waitForExistence(timeout: 10))
        try shoot("schedule-leader")
        leader.buttons["new-church-event"].tap()
        XCTAssertTrue(leader.buttons["save-church-event"].waitForExistence(timeout: 5))
        try shoot("form")
        leader.terminate()
        let member = launch("schedule", "events=solo-member")
        XCTAssertTrue(firstEvent(in: member).waitForExistence(timeout: 10))
        try shoot("schedule-member")
        firstEvent(in: member).tap()
        XCTAssertTrue(member.staticTexts["church-event-title"].waitForExistence(timeout: 5))
        try shoot("event-member")
        member.terminate()
        let admin = launch("team-members", "events=solo-admin")
        XCTAssertTrue(admin.descendants(matching: .any)["calendar-link-section"].firstMatch.waitForExistence(timeout: 10))
        try shoot("members-admin")
    }
}
