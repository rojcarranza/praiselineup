import XCTest

/// Intent (PLS-214 piece 3, the captain's "Follow the design"): Welcome shows "Make a joyful noise." under the lockup and no Psalm 33:3;
/// the full verse is at the foot of a church group's Team feed.
final class TaglineAndVerseUITests: UITestCase {
    func testWelcomeShowsTheTaglineAndNoPsalm() {
        let app = XCUIApplication()
        app.launchArguments = ["-plResetStore", "-plRoute", "welcome", "-appearance", "Dark"]
        app.launch()
        XCTAssertTrue(app.staticTexts["welcome-tagline"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["welcome-tagline"].label, "Make a joyful noise.")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Psalm 33:3'")).firstMatch.exists)
    }

    func testChurchTeamFeedEndsWithTheFullVerse() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "team", "-plResetStore", "-myPart", "Chords"]
        app.launch()
        let verse = app.staticTexts["team-feed-verse"]
        for _ in 0..<6 where !verse.exists { app.swipeUp() }
        XCTAssertTrue(verse.waitForExistence(timeout: 8))
        XCTAssertTrue(verse.label.contains("Sing to him a new song; play skillfully, and shout for joy."))
        XCTAssertTrue(verse.label.hasSuffix("Psalm 33:3"))
    }
}
