import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): "a new prayer request shows in the feed with its expiry date,
/// and Pray changes the count".
final class TeamFeedUITests: XCTestCase {
    private func launch(_ route: String = "team") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route, "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        return app
    }

    func testNewPrayerRequestShowsWithItsExpiryAndPrayCountsYou() {
        let app = launch()
        XCTAssertTrue(app.buttons["New post"].waitForExistence(timeout: 5))
        app.buttons["New post"].tap()
        let text = app.textViews["post-text"].exists ? app.textViews["post-text"] : app.textFields["post-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 3))
        text.tap()
        text.typeText("Please pray for my exam on Thursday.")
        app.buttons["Post to Sunday band"].tap()
        XCTAssertTrue(app.staticTexts["Please pray for my exam on Thursday."].waitForExistence(timeout: 3), "the new request is in the feed")
        let expiry = Calendar.current.date(byAdding: .day, value: 30, to: .now)!.formatted(.dateTime.day().month(.abbreviated))
        XCTAssertTrue(app.staticTexts["Expires \(expiry)"].exists, "it shows the day it expires, 30 days on")
        let mine = app.buttons["Pray"].firstMatch
        XCTAssertTrue(mine.exists, "nobody is praying yet")
        mine.tap()
        XCTAssertTrue(app.buttons["Praying · 1"].waitForExistence(timeout: 2), "Pray counts you")
        XCTAssertTrue(app.buttons["Pray · 5"].exists, "the sample request still shows five")
        app.buttons["Pray · 5"].tap()
        XCTAssertTrue(app.buttons["Praying · 6"].waitForExistence(timeout: 2))
        app.buttons["Praying · 6"].tap()
        XCTAssertTrue(app.buttons["Pray · 5"].waitForExistence(timeout: 2), "tapping again takes you off the count")
    }

    func testMembersListTheTeamWithTheInviteCode() {
        let app = launch("team-members")
        XCTAssertTrue(app.staticTexts["5 members"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Anna Visser"].exists)
        XCTAssertTrue(app.staticTexts["Invite with a link or the code RVS-4K2."].exists)
    }
}
