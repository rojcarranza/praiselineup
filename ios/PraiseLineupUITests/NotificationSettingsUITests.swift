import XCTest

/// Intent (captain's backend plan, piece 7): notification settings mute each kind on its own, and the choice is still there after the
/// app is opened again.
final class NotificationSettingsUITests: UITestCase {
    private func launch(reset: Bool) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: ["-plRoute", "notifications", "-myPart", "Chords", "-smallestTextSize", "14"] + (reset ? ["-mutedNotificationKinds", "()"] : []),
                freshRoot: reset))
        return app
    }

    func testAKindIsMutedOnItsOwnAndStaysMutedAfterARelaunch() {
        let app = launch(reset: true)
        let announcements = app.switches["Announcements"]
        XCTAssertTrue(announcements.waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Setlist published"].value as? String, "1", "every kind starts on")
        XCTAssertEqual(app.switches["Day-before reminders"].value as? String, "1", "PLS-331: the day-before reminder has a switch of its own")
        announcements.tap()
        XCTAssertEqual(announcements.value as? String, "0")
        XCTAssertEqual(app.switches["Team posts"].value as? String, "1", "the other kinds are unchanged")
        app.terminate()

        let again = launch(reset: false)
        XCTAssertTrue(again.switches["Announcements"].waitForExistence(timeout: 5))
        XCTAssertEqual(again.switches["Announcements"].value as? String, "0")
        XCTAssertEqual(again.switches["Rota changes"].value as? String, "1")
        again.switches["Announcements"].tap()
    }
}
