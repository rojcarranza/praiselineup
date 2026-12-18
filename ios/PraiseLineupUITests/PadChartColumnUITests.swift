import XCTest

/// Intent (task follow-up to PLS-1124): "On an iPad, when a leader takes the song whose chart is open beside a date's page out of the
/// setlist, the chart column stops showing that song."
final class PadChartColumnUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "the chart column beside the page is the iPad's")
    }

    func testTheChartColumnStopsShowingASongTakenOutOfTheSetlist() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "sunday", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "announce=0"]
        app.launch()
        let holy = app.descendants(matching: .any)["song-holy"].firstMatch
        XCTAssertTrue(holy.waitForExistence(timeout: 15), "This Sunday did not open")
        holy.tap()
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForNonExistence(timeout: 10), "the chart did not open beside This Sunday")
        app.buttons["Edit setlist"].tap()
        let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove Holy'")).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10), "the editor did not offer to remove Holy, Holy, Holy")
        remove.tap()
        XCTAssertTrue(app.staticTexts["Choose a song"].waitForExistence(timeout: 5), "the chart column kept showing a song taken out of the setlist")
    }
}
