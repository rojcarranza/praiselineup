import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): "joining with a 6-character code lands on This Sunday".
/// First run shows Welcome; Sign in with Apple goes on to Join (a stand-in until sign-in arrives); any six characters
/// join the sample church; Create a church makes you its leader.
final class FirstRunUITests: XCTestCase {
    private func launch(_ route: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14"] + (route.map { ["-peRoute", $0] } ?? [])
        app.launch()
        return app
    }

    func testFirstLaunchShowsWelcomeAndJoiningLandsOnThisSunday() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Practise this Sunday's lineup, together."].waitForExistence(timeout: 5), "a fresh app opens on Welcome")
        app.buttons["Sign in with Apple"].tap()
        XCTAssertTrue(app.staticTexts["Join your team"].waitForExistence(timeout: 3))
        let join = app.buttons["Join"]
        XCTAssertTrue(join.exists); XCTAssertFalse(join.isEnabled, "Join waits for six characters")
        let field = app.textFields["invite-code"]
        field.tap()
        field.typeText("rvs4k")
        XCTAssertFalse(join.isEnabled, "five characters are not enough")
        field.typeText("2")
        XCTAssertEqual(field.value as? String, "RVS-4K2", "the code takes the design's shape as you type")
        XCTAssertTrue(app.staticTexts["Riverside Church · Sunday band"].exists)
        XCTAssertTrue(join.isEnabled)
        join.tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 5), "joining lands on This Sunday")
        app.buttons["Settings, Daniel Bakker"].tap()
        XCTAssertTrue(app.staticTexts["Riverside Church · Member"].waitForExistence(timeout: 3), "you joined as a member")
    }

    func testCreateAChurchMakesYouTheLeaderOnThisSunday() {
        let app = launch("welcome")
        app.buttons["Create a church instead"].tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Settings, Anna Visser"].exists, "you are the leader")
    }
}
