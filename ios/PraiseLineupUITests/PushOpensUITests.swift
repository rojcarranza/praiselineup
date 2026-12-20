import XCTest

/// Intent (PLS-350, from the server's report and moved pushes, backend PR #112): tapping "A post was reported in Sunday band" opens the
/// leader's review list on Members, and tapping "Schedule changed for Sunday band" opens that date's own page, in the group the push is
/// about. `-plOpenPush` hands the app the server's payload as a tap would; Apple's own delivery is `PushDeliveryUITests`.
final class PushOpensUITests: UITestCase {
    /// Launches on This Sunday from an empty store, with the push tapped as the app starts.
    private func launch(_ arguments: [String] = [], push: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            ["-plRoute", "sunday", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", "Light", "-plResetStore"]
            + arguments + ["-plOpenPush", push]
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

    /// The leader reported Esther's prayer request, so the review list holds it; then a report push is tapped.
    func testAReportPushOpensTheLeadersReviewList() {
        let prayer = "Please pray for my mum's surgery on Thursday."
        let app = launch(
            ["-plState", "reported=sample-prayer"],
            push:
                #"{"aps":{"alert":{"body":"A post was reported in Sunday band"}},"kind":"report","teamID":"3B0481C8-C4FA-45E4-A5F3-32083E14130E","postID":"6D1F5E0A-3C2B-4A8E-9F7D-2B1C0E9A8D7F"}"#
        )
        let list = app.staticTexts["Reported posts"]
        XCTAssertTrue(list.waitForExistence(timeout: 8), "the tap opened Team on Members, where the review list is")
        XCTAssertTrue(app.buttons["Members"].isSelected)
        XCTAssertTrue(app.staticTexts[prayer].exists, "Esther's prayer request is in it")
        XCTAssertTrue(app.buttons["Keep"].waitUntilHittable(timeout: 5), "the review list is scrolled into view")
        XCTAssertTrue(app.buttons["Remove"].isHittable)
        shoot("push-report-review-list")
    }

    func testAMovedDatePushOpensThatDate() {
        let app = launch(
            push:
                #"{"aps":{"alert":{"body":"Schedule changed for Sunday band"}},"kind":"moved","teamID":"3B0481C8-C4FA-45E4-A5F3-32083E14130E","sundayID":"n15"}"#
        )
        XCTAssertTrue(app.buttons["date-stage"].waitForExistence(timeout: 8), "the tap opened the date's own page")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '15 November' OR label CONTAINS[c] 'November 15'")).firstMatch.exists,
            "the page is the moved date's, 15 November")
        shoot("push-moved-date-page")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 5), "Back goes to This Sunday")
    }

    /// Dates fixes: a rota change opens the date it names, as a moved date does (the same goes for Setlist published and Someone can't make it).
    func testARotaChangePushOpensThatDate() {
        let app = launch(
            push: #"{"aps":{"alert":{"body":"Rota changed for Sunday band"}},"kind":"rota","teamID":"3B0481C8-C4FA-45E4-A5F3-32083E14130E","sundayID":"n15"}"#)
        XCTAssertTrue(app.buttons["date-stage"].waitForExistence(timeout: 8), "the tap opened the date's own page, not only Sunday")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '15 November' OR label CONTAINS[c] 'November 15'")).firstMatch.exists)
    }

    /// Dates fixes: a New event notice opens the event it names, and an event this phone has not pulled yet shows Loading with Try again, not
    /// This event was removed.
    func testANewEventPushOpensTheEventAndLoadsOneNotPulledYet() {
        var app = launch(
            ["-plState", "events=solo-leader"],
            push: #"{"aps":{"alert":{"body":"New event in Riverside Church"}},"kind":"event","eventID":"AAAAAAAA-0000-4000-8000-000000000001"}"#)
        XCTAssertTrue(app.staticTexts["church-event-title"].waitForExistence(timeout: 8), "the tap opened the event's page")
        XCTAssertEqual(app.staticTexts["church-event-title"].label, "Christmas Eve service")
        app.terminate()

        app = launch(
            ["-plState", "events=solo-leader"],
            push: #"{"aps":{"alert":{"body":"New event in Riverside Church"}},"kind":"event","eventID":"AAAAAAAA-0000-4000-8000-0000000000FF"}"#)
        XCTAssertTrue(app.descendants(matching: .any)["church-event-loading"].waitForExistence(timeout: 8), "an event on its way shows Loading")
        XCTAssertTrue(app.buttons["Try again"].exists, "with a way to ask again")
        XCTAssertFalse(app.descendants(matching: .any)["church-event-removed"].exists, "and does not say it was removed")
        shoot("push-new-event-loading")
    }

    /// PLS-331: tapping the day-before reminder opens tomorrow's date page, as a moved date does.
    func testADayBeforeReminderOpensThatDate() {
        let app = launch(
            push:
                #"{"aps":{"alert":{"title":"Sunday band tomorrow","body":"2 songs not marked Ready yet"},"mutable-content":1},"kind":"reminder","teamID":"3B0481C8-C4FA-45E4-A5F3-32083E14130E","sundayID":"n15","songIDs":["0B3A4E8C-1D2F-4A5B-9C6D-7E8F9A0B1C2D"]}"#
        )
        XCTAssertTrue(app.buttons["date-stage"].waitForExistence(timeout: 8), "the tap opened the date's own page")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '15 November' OR label CONTAINS[c] 'November 15'")).firstMatch.exists,
            "the page is the reminder's date, 15 November")
        shoot("push-reminder-date-page")
    }

    /// Ruth is in New Life Church (open) and The Wanderers: a push about the band opens the band first, as a tap on Lineup or Groups does.
    func testInSeveralGroupsAPushOpensItsOwnGroupFirst() {
        var app = launch(
            ["-plState", "groups=2"],
            push:
                #"{"aps":{"alert":{"body":"Schedule changed for The Wanderers"}},"kind":"moved","teamID":"7E0481C8-C4FA-45E4-A5F3-32083E14130E","sundayID":"gig-2"}"#
        )
        XCTAssertTrue(app.buttons["date-stage"].waitForExistence(timeout: 8), "the band's gig opened, not a loading page in the church")
        XCTAssertFalse(app.descendants(matching: .any)["date-loading"].exists)
        shoot("push-moved-other-group")
        app.terminate()

        app = launch(
            ["-plState", "groups=2"],
            push:
                #"{"aps":{"alert":{"body":"A note was reported in The Wanderers"}},"kind":"report","teamID":"7E0481C8-C4FA-45E4-A5F3-32083E14130E","postID":"6D1F5E0A-3C2B-4A8E-9F7D-2B1C0E9A8D7F"}"#
        )
        XCTAssertTrue(app.navigationBars["The Wanderers"].waitForExistence(timeout: 8), "Groups opened the band's page")
        XCTAssertTrue(app.buttons["Members"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Members"].isSelected)
        shoot("push-report-other-group")
    }
}

extension XCUIElement {
    fileprivate func waitUntilHittable(timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if exists && isHittable { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return exists && isHittable
    }
}
