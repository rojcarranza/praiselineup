// the feed

import XCTest

/// Intent (PLS-7, the captain's words): "for posting Feed, let's make it generic to Post or Announcement? to make it generic to everyone.
/// Post can be devotion or prayer or anything and announcement", with "No Pray button and no expiry anywhere".
final class TeamFeedUITests: UITestCase {
    private func launch(_ route: String = "team", as identity: String? = nil) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14"] + (identity.map { ["-plIdentity", $0] } ?? []), freshRoot: true))
        return app
    }

    /// Types into New post and posts, returning once the words are in the feed.
    private func post(_ words: String, in app: XCUIApplication) {
        let text = app.textViews["post-text"].exists ? app.textViews["post-text"] : app.textFields["post-text"]
        XCTAssertTrue(app.standsAboveKeys(text, within: 3), "New post did not open with the keyboard")
        text.tap()
        text.typeText(words)
        app.buttons["Post to Sunday band"].tap()
        XCTAssertTrue(app.staticTexts[words].appears(within: 3), "the new post is in the feed")
    }

    func testALeadersNewPostIsAPostOrAnAnnouncementWithNoPrayButtonAndNoExpiry() {
        let app = launch()
        XCTAssertTrue(app.buttons["New post"].appears(within: 5))
        app.buttons["New post"].tap()
        XCTAssertTrue(app.buttons["Post"].appears(within: 3))
        XCTAssertTrue(app.buttons["Post"].isSelected, "a new post starts as a post")
        XCTAssertTrue(app.buttons["Announcement"].exists, "the leader can post an announcement")
        post("Please pray for my exam on Thursday.", in: app)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pray'")).firstMatch.exists, "a post has no Pray button")
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Expires' OR label == 'Kept'")).firstMatch.exists, "no post shows an expiry")
    }

    func testAMembersNewPostIsAlwaysAPost() {
        let app = launch(as: "member")
        XCTAssertTrue(app.buttons["New post"].appears(within: 5))
        app.buttons["New post"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["post-text"].firstMatch.appears(within: 3))
        XCTAssertFalse(app.buttons["Announcement"].exists, "announcements stay the leader's")
        post("A thought on this week's songs.", in: app)
    }

    /// Intent (the task's goal): a member asks the leaders for a song with a "Request a song" button, and the request shows in the feed as a song request.
    func testAMemberRequestsASongAndALeaderHasNoRequestButton() {
        let member = launch(as: "member")
        XCTAssertTrue(member.buttons["Request a song"].appears(within: 5))
        member.buttons["Request a song"].tap()
        let text = member.descendants(matching: .any)["request-song-text"].firstMatch
        XCTAssertTrue(text.appears(within: 3))
        XCTAssertFalse(member.buttons["Send request"].isEnabled, "an empty request cannot be sent")
        XCTAssertTrue(member.standsAboveKeys(text, within: 3), "Request a song did not come to rest above the keyboard")
        text.tap()
        text.typeText("Goodness of God, Bethel")
        member.buttons["Send request"].tap()
        XCTAssertTrue(member.staticTexts["Goodness of God, Bethel"].appears(within: 3), "the request is in the feed")
        XCTAssertTrue(member.staticTexts["SONG REQUEST"].exists || member.staticTexts["Song request"].exists, "and it reads as a song request")
        member.terminate()

        let leader = launch()
        XCTAssertTrue(leader.buttons["New post"].appears(within: 5))
        XCTAssertFalse(leader.buttons["Request a song"].exists, "a leader adds songs, so has no request button")
    }

    func testMembersListTheTeamWithTheInviteCode() {
        let app = launch("team-members")
        XCTAssertTrue(app.staticTexts["5 members"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Anna Visser"].exists)
        XCTAssertTrue(app.staticTexts["Invite with a link or the code RVS-4K2."].exists)
    }
}
