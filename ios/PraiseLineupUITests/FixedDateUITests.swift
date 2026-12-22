import XCTest

/// PLS-828: the app a UI test launches reads a fixed Wednesday (11 November 2026), so a seeded Friday gig and the Sunday after it are the
/// same dates whatever day the suite runs on.
final class FixedDateUITests: UITestCase {
    func testSeededSundayFollowsTheFixedDate() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2", "-smallestTextSize", "14", "-myPart", "Drums",
                    "-appearance", "Light",
                ], freshRoot: true))
        // The gig is Friday 13 November; New Life's Sundays follow it: 15 and 22 November.
        let sunday = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sunday 15 November'")).firstMatch
        XCTAssertTrue(sunday.waitForExistence(timeout: 10), "The seeded Sunday is not 15 November: the app did not read the fixed date")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Friday 13 November'")).firstMatch.exists)
    }
}
