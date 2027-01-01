// `GroupEventsUITests` adds, edits and deletes an event as a leader, reads as a member, deletes a refused event as a member and finds the
// Calendar link as a church admin (`PL_SHOTS_DIR` photographs them).

import XCTest

/// Intent (PLS-491 piece 2): a church group has church events. A leader adds, edits and deletes one on the Schedule, a member only
/// reads them, and church admins reach the Calendar link in Members.
final class GroupEventsUITests: UITestCase {
    private func launch(_ route: String, _ state: String) -> XCUIApplication {
        let app = launch(LaunchScenario(arguments: ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-plState", state], freshRoot: true))
        return app
    }

    private func firstEvent(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'church-event-AAAAAAAA'")).firstMatch
    }

    func testALeaderAddsEditsAndDeletesAGroupEvent() {
        let app = launch("schedule", "events=solo-leader")
        let add = app.buttons["new-church-event"]
        XCTAssertTrue(add.appears(within: 10), "a leader sees New church event")
        XCTAssertTrue(firstEvent(in: app).exists, "the church's events are on the Schedule")
        add.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.appears(within: 5), "the form opened")
        XCTAssertFalse(app.buttons["save-church-event"].isEnabled, "an event with no title cannot be saved")
        title.tap()
        title.typeText("Prayer night")
        app.buttons["save-church-event"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prayer night'")).firstMatch
        XCTAssertTrue(row.appears(within: 5), "the new event is on the Schedule")
        row.tap()
        XCTAssertTrue(app.staticTexts["church-event-title"].appears(within: 5))
        app.buttons["edit-church-event"].tap()
        let edited = app.textFields.firstMatch
        XCTAssertTrue(edited.appears(within: 5))
        edited.tap()
        edited.typeText(" together")
        app.buttons["save-church-event"].tap()
        XCTAssertTrue(app.staticTexts["Prayer night together"].appears(within: 5), "the edit shows on the event page")
        let delete = app.buttons["delete-church-event"]
        delete.tap()
        XCTAssertTrue(app.buttons["Delete for good"].appears(within: 5), "one question stands before the event goes")
        app.assertQuestion(pointsAt: delete, "Delete this event")
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).element(boundBy: 1)
        if confirm.appears(within: 3) { confirm.tap() }
        XCTAssertTrue(app.buttons["new-church-event"].appears(within: 5), "back on the Schedule")
        let event = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Prayer night'")).firstMatch
        XCTAssertTrue(event.waitForNonExistence(timeout: 5), "the event is gone")
    }

    func testAMemberReadsEventsAndHasNoEditControls() {
        let app = launch("schedule", "events=solo-member")
        XCTAssertTrue(firstEvent(in: app).appears(within: 10), "a member sees the church events")
        XCTAssertFalse(app.buttons["new-church-event"].exists, "a member cannot add one")
        firstEvent(in: app).tap()
        XCTAssertTrue(app.staticTexts["church-event-title"].appears(within: 5))
        XCTAssertFalse(app.buttons["edit-church-event"].exists)
        XCTAssertFalse(app.buttons["delete-church-event"].exists)
    }

    /// Intent (issue #1572): somebody who no longer leads the church can delete an event of theirs that the server refused and only their
    /// phone holds; the church's own events stay a leader's to delete.
    func testAMemberDeletesTheirRefusedEventAndNoOther() {
        let app = launch("schedule", "events=solo-refused-member")
        let refused = app.buttons["church-event-local-prayer-night"]
        XCTAssertTrue(refused.appears(within: 10), "the refused event is on the Schedule")
        firstEvent(in: app).tap()
        XCTAssertTrue(app.staticTexts["church-event-title"].appears(within: 5))
        XCTAssertFalse(app.buttons["delete-church-event"].exists, "the church's own event has no Delete for a member")
        app.buttons["BackButton"].tap()
        XCTAssertTrue(refused.appears(within: 5))
        refused.tap()
        let delete = app.buttons["delete-church-event"]
        XCTAssertTrue(delete.appears(within: 5), "a member can delete the event only this phone holds")
        XCTAssertFalse(app.buttons["edit-church-event"].exists, "a member cannot send it again")
        delete.tap()
        XCTAssertTrue(app.staticTexts["It is only on this device. This can't be undone."].appears(within: 5), "the question says what is lost")
        app.buttons["Delete for good"].tap()
        XCTAssertTrue(firstEvent(in: app).appears(within: 5), "back on the Schedule, with the church's events")
        XCTAssertTrue(refused.waitForNonExistence(timeout: 5), "the event is gone")
    }

    func testAChurchAdminSeesTheCalendarLinkInMembers() {
        let app = launch("team-members", "events=solo-admin")
        XCTAssertTrue(app.descendants(matching: .any)["calendar-link-section"].firstMatch.appears(within: 10), "the Calendar link is in Members")
    }

    /// Intent (issue #1703): the calendar link's two questions open from the rows that ask them.
    func testTheCalendarLinksQuestionsOpenFromTheirRows() throws {
        let church = try SignalListener(answer: #"{"path": "/calendar/riverside.ics", "token": "riverside"}"#)
        let app = launch(
            LaunchScenario(
                route: "team-members", state: "events=solo-admin", server: try XCTUnwrap(URL(string: church.address)),
                arguments: ["-myPart", "Chords", "-smallestTextSize", "14"], freshRoot: true))
        defer { withExtendedLifetime(church) {} }
        for (title, answer) in [("Make a new link", "Make a new link"), ("Turn off the link", "Turn off")] {
            let asked = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssertTrue(asked.appears(within: 10), "a church admin sees \(title)")
            app.reveal(asked)
            asked.tap()
            XCTAssertTrue(app.popovers.buttons[answer].appears(within: 5), "\(title) asks first")
            app.assertQuestion(pointsAt: asked, title)
            app.closeQuestion()
        }
    }

    func testAMemberHasNoCalendarLink() {
        let app = launch("team-members", "events=solo-member")
        // The Members page is up (an iPad has no tab bar to wait for).
        XCTAssertTrue(app.buttons["members-roles"].appears(within: 10))
        XCTAssertFalse(app.descendants(matching: .any)["calendar-link-section"].firstMatch.appears(within: 2))
    }

    /// Pictures for review, on request: `PL_SHOTS_DIR` names the folder.
    func testPhotographTheEventScreens() throws {
        let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] ?? ""
        try XCTSkipIf(folder.isEmpty, "PL_SHOTS_DIR is not set; this only runs on request")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        // A question exists before it has faded in, so a picture counts once the next one is the same.
        func shoot(_ name: String) throws {
            var last = Data()
            for _ in 0..<20 {
                let now = XCUIScreen.main.screenshot().pngRepresentation
                if now == last { return try now.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")) }
                last = now
            }
            XCTFail("\(name) kept moving")
        }
        let leader = launch("schedule", "events=solo-leader")
        XCTAssertTrue(leader.buttons["new-church-event"].appears(within: 10))
        try shoot("schedule-leader")
        leader.buttons["new-church-event"].tap()
        XCTAssertTrue(leader.buttons["save-church-event"].appears(within: 5))
        try shoot("form")
        leader.terminate()
        let member = launch("schedule", "events=solo-member")
        XCTAssertTrue(firstEvent(in: member).appears(within: 10))
        try shoot("schedule-member")
        firstEvent(in: member).tap()
        XCTAssertTrue(member.staticTexts["church-event-title"].appears(within: 5))
        try shoot("event-member")
        member.terminate()
        for person in ["leader", "member"] {
            let app = launch("schedule", "events=solo-refused-\(person)")
            let refused = app.buttons["church-event-local-prayer-night"]
            XCTAssertTrue(refused.appears(within: 10))
            refused.tap()
            XCTAssertTrue(app.staticTexts["church-event-title"].appears(within: 5))
            try shoot("refused-event-\(person)")
            app.buttons["delete-church-event"].tap()
            XCTAssertTrue(app.buttons["Delete for good"].appears(within: 5))
            try shoot("refused-event-\(person)-delete")
            app.terminate()
        }
        let admin = launch("team-members", "events=solo-admin")
        XCTAssertTrue(admin.descendants(matching: .any)["calendar-link-section"].firstMatch.appears(within: 10))
        try shoot("members-admin")
    }
}
