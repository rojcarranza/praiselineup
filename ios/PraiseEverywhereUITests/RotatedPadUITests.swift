import XCTest

/// Intent (task PREB-37's goal): "On an iPad rotated partway through a session, the chart's Key sheet opens with its content showing, and
/// after the song editor closes the dock returns to the bottom of the screen at full chart text size." Once an iPad has turned after
/// launch and a keyboard has been up, UIKit goes on reporting a keyboard that is not there. The iPhone never showed this, so iPad only.
final class RotatedPadUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "this journey is the iPad's")
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    /// Launched upright and turned on its side, then a leader types in PRD 7.5's Amazing Grace and saves: the new song's chart, keyboard gone.
    private func chartOfASongTypedAfterRotating() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "library", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-peState", "editor=sample"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 10), "the Library did not open")
        app.buttons["Add song"].tap()
        let type = app.descendants(matching: .any)["Type or paste"].firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 10), "Add song does not offer Type or paste")
        type.tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 15), "the song editor did not open")
        // At the end of the chart, so the line typed leaves the song as it was.
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.98)).tap()
        editor.typeText("\n")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 15), "the new song's chart did not open")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "the keyboard stayed up over the chart")
        return app
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testTheKeySheetShowsItsControlsOnAnIPadRotatedBeforeTyping() {
        let app = chartOfASongTypedAfterRotating()
        app.buttons["Key, G"].tap()
        let halfStepUp = app.buttons["½ step up"]
        let shown = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: halfStepUp)
        let result = XCTWaiter.wait(for: [shown], timeout: 5)
        shoot("key-sheet")
        XCTAssertEqual(result, .completed, "the Key sheet opened with no room for its controls")
        XCTAssertTrue(app.buttons["A"].isHittable, "the Key sheet opened with no room for its keys")
        halfStepUp.tap()
        XCTAssertTrue(app.buttons["Key, A♭"].waitForExistence(timeout: 5), "the half step did not reach the dock")
    }

    func testTheDockAndChartTextKeepTheirPlaceAfterTheEditorCloses() {
        let app = chartOfASongTypedAfterRotating()
        let dock = app.buttons["Key, G"]
        // Each chart segment reads "chord <name> <lyric>", and its height follows the fitted text size.
        let segment = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'chord G7 '")).firstMatch
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "the chart shows no G7")
        let segmentHeight = segment.frame.height

        app.buttons["Edit song"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 15), "the song editor did not open")
        app.buttons["Save"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 15), "the song editor did not close")
        XCTAssertTrue(dock.waitForExistence(timeout: 5), "the chart lost its dock")
        shoot("chart-after-editor")

        XCTAssertLessThan(app.frame.maxY - dock.frame.maxY, dock.frame.height, "the dock left the bottom of the screen")
        XCTAssertEqual(segment.frame.height, segmentHeight, accuracy: 1, "the chart's text changed size")
    }
}
