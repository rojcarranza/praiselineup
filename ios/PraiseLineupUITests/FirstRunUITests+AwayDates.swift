import XCTest

/// Intent: "Away dates added or edited while the server has ended the sign-in are still there after signing in again, or no screen can
/// change them then." The Away dates sheet is open as the server ends the sign-in: it goes, and no page left on the phone opens it again,
/// for someone who began by signing in (Welcome) and for someone who began as Just me (their own tabs). `AwayDatesTests` checks the list
/// kept for signing in again. Against the local server, as the rest of FirstRunUITests; deleting the account is how a test ends a session.
extension FirstRunUITests {
    func testAnOpenAwayDatesSheetClosesWhenTheServerEndsTheSignIn() {
        let (app, person) = openAwayDates(as: "welcome") { app in
            app.buttons["welcome-sign-in"].tap()
            app.chooseSignIn()
        }
        endTheSignIn(of: person, in: app)
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].appears(within: 20), "the app goes back to Welcome")
        shoot(app, "away-ended-welcome")
    }

    func testAJustMePlayersOpenAwayDatesSheetClosesWhenTheServerEndsTheSignIn() {
        let (app, person) = openAwayDates(as: "just-me") { app in
            app.buttons["Get started"].tap()
            app.buttons["choice-just-me"].tap()
            app.buttons["instrument-skip"].tap()
            XCTAssertTrue(app.navigationBars["Practice"].appears(within: 10), "Just me opens Practice")
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
            let signIn = app.buttons["settings-sign-in"]
            XCTAssertTrue(signIn.appears(within: 10), "Settings offers Sign in")
            signIn.tap()
            app.chooseSignIn()
        }
        endTheSignIn(of: person, in: app)
        shoot(app, "away-ended-just-me")
        for section in ["Home", "Groups"] {
            XCTAssertTrue(app.section(section).appears(within: 10), "a Just me player keeps the tabs")
            app.section(section).tap()
            shoot(app, "away-ended-just-me-\(section)")
            XCTAssertFalse(app.buttons["away-dates"].appears(within: 1), "\(section) offers Away dates with no one signed in")
        }
    }

    /// Someone with a church of their own signs in by `signIn`, opens Away dates from the church's Schedule and marks today away.
    private func openAwayDates(as start: String, signIn: (XCUIApplication) -> Void) -> (XCUIApplication, Session) {
        let id = "ui-away-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertFalse(makeChurch(for: person).id.isEmpty)
        let app = launch(id, name: "Anna Visser")
        signIn(app)
        XCTAssertTrue(app.section("Groups").appears(within: 30))
        app.section("Groups").tap()
        XCTAssertTrue(app.buttons["Schedule"].appears(within: 20), "with one group, Groups opens that group's page")
        app.buttons["Schedule"].tap()
        XCTAssertTrue(app.buttons["away-dates"].appears(within: 10), "the Schedule offers Away dates")
        app.buttons["away-dates"].tap()
        app.buttons["away-add"].tap()
        XCTAssertTrue(app.staticTexts["No away dates yet."].waitForNonExistence(timeout: 5), "today joins the list")
        shoot(app, "away-open-\(start)")
        return (app, person)
    }

    /// The server ends the sign-in while the sheet is up; taking today off the list is the request that finds out.
    private func endTheSignIn(of person: Session, in app: XCUIApplication) {
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204, "the server ends the sign-in")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'away-remove-'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["away-add"].waitForNonExistence(timeout: 40), "the Away dates sheet is still up with the sign-in ended")
    }
}
