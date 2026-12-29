import XCTest

/// Intent: "Away dates added or edited while the server has ended the sign-in are still there after signing in again, or no screen can
/// change them then." The Away dates sheet is open as the server ends the sign-in: it closes, and no page left on the phone opens it
/// again, for someone who began by signing in (back on Welcome) and for someone who began as Just me (back on their own tabs), from both
/// pages that hold the Schedule. `AwayDatesTests` checks the list that signing in again brings back. Against the local server, as the rest
/// of FirstRunUITests; deleting the account is how a test ends a sign-in there.
extension FirstRunUITests {
    private enum SchedulePage { case home, group }

    func testAnOpenAwayDatesSheetClosesWhenTheServerEndsTheSignIn() {
        let app = endTheSignInOverAwayDates(on: .group, as: "welcome") { app in
            app.buttons["welcome-sign-in"].tap()
            app.chooseSignIn()
            // An iPad's `section` looks once for the button that brings the sidebar out, and Welcome has none.
            XCTAssertTrue(app.navigationBars["This Sunday"].appears(within: 20), "signing in lands on This Sunday")
        }
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].appears(within: 20), "the app goes back to Welcome")
        shoot(app, "away-ended-welcome")
    }

    func testAJustMePlayersAwayDatesSheetOnHomeClosesWhenTheServerEndsTheSignIn() {
        let app = endTheSignInOverAwayDates(on: .home, as: "just-me-home", signIn: signInAsJustMe)
        findNoWayToAwayDates(in: app, as: "just-me-home")
    }

    func testAJustMePlayersAwayDatesSheetOnTheGroupsPageClosesWhenTheServerEndsTheSignIn() {
        let app = endTheSignInOverAwayDates(on: .group, as: "just-me-group", signIn: signInAsJustMe)
        findNoWayToAwayDates(in: app, as: "just-me-group")
    }

    private func signInAsJustMe(_ app: XCUIApplication) {
        app.openSettingsAsJustMe()
        let signIn = app.buttons["settings-sign-in"]
        app.reveal(signIn)
        signIn.tap()
        app.chooseSignIn()
        XCTAssertTrue(app.buttons["rename-group"].appears(within: 30), "signed in, Settings shows the leader's church")
        // An iPhone's Settings is a page over Home; an iPad's is a section of its own, which the next section replaces.
        let back = app.navigationBars["Settings"].buttons["BackButton"]
        if back.exists { back.tap() }
    }

    /// Someone with a church of their own signs in by `signIn`, opens Away dates from the Schedule on `page` and marks today away. The
    /// server ends the sign-in right after the tap, so sending the day finds out, or the app's next 30-second round when the day was
    /// quicker. A tap after the sign-in has ended could find the sheet already gone.
    private func endTheSignInOverAwayDates(on page: SchedulePage, as shot: String, signIn: (XCUIApplication) -> Void) -> XCUIApplication {
        let id = "ui-away-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertFalse(makeChurch(for: person).id.isEmpty)
        let app = launch(id, name: "Anna Visser")
        signIn(app)
        let tab = app.section(page == .home ? "Home" : "Groups")
        XCTAssertTrue(tab.appears(within: 30), "signing in opens the church")
        tab.tap()
        let schedule = app.buttons[page == .home ? "See schedule" : "Schedule"]
        XCTAssertTrue(schedule.appears(within: 20), "the page leads to the Schedule")
        app.reveal(schedule)
        schedule.tap()
        XCTAssertTrue(app.buttons["away-dates"].appears(within: 10), "the Schedule offers Away dates")
        app.buttons["away-dates"].tap()
        XCTAssertTrue(app.staticTexts["No away dates yet."].appears(within: 5), "the sheet opens with nothing marked")
        shoot(app, "away-open-\(shot)")
        app.buttons["away-add"].tap()
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204, "the server ends the sign-in")
        XCTAssertTrue(app.buttons["away-add"].waitForNonExistence(timeout: 60), "the Away dates sheet is still up with the sign-in ended")
        return app
    }

    private func findNoWayToAwayDates(in app: XCUIApplication, as shot: String) {
        for (section, own) in [("Home", app.navigationBars["Practice"]), ("Groups", app.buttons["Start a group"])] {
            XCTAssertTrue(app.section(section).appears(within: 10), "a Just me player keeps their tabs")
            app.section(section).tap()
            XCTAssertTrue(own.appears(within: 10), "\(section) shows a Just me player's own page")
            shoot(app, "away-ended-\(shot)-\(section)")
            for way in ["away-dates", "See schedule", "Schedule"] {
                XCTAssertFalse(app.buttons[way].exists, "\(section) still offers \(way) with nobody signed in")
            }
        }
    }
}
