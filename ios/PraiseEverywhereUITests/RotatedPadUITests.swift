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

    /// Intent (task PREB-38's goal): "On an iPad rotated after launch, once a keyboard has been up, the sidebar's name card stays at the
    /// bottom of the sidebar and the sidebar and list column backgrounds reach the bottom of the screen on every section."
    func testTheNameCardAndColumnBackgroundsReachTheBottomOnEverySection() {
        let app = chartOfASongTypedAfterRotating()
        let sidebar = app.collectionViews["Sidebar"]
        let card = app.buttons["Settings, Anna Visser"]
        var problems: [String] = []

        /// A column's background keeps one colour from the middle of the screen to its bottom edge; where it stopped short, another colour showed below.
        func check(_ name: String) {
            shoot("section-\(name)")
            if app.frame.maxY - card.frame.maxY > card.frame.height { problems.append("\(name): the name card rose to y \(card.frame.minY)") }
            let picture = XCUIScreen.main.screenshot()
            let columns = [("sidebar", sidebar.frame.minX + 6), ("list column", sidebar.frame.maxX + 6)]
            for (column, x) in columns where colour(in: picture, app, x: x, y: app.frame.midY - 200) != colour(in: picture, app, x: x, y: app.frame.maxY - 3) {
                problems.append("\(name): the \(column)'s background stopped short of the bottom")
            }
        }
        func open(_ section: String, title: String) {
            sidebar.staticTexts[section].tap()
            if !app.navigationBars[title].waitForExistence(timeout: 10) { problems.append("\(section) did not open") }
            check(section)
        }
        func push(_ button: String, title: String) {
            // A Settings row reads its title, then whatever else it shows: "Notifications, Off".
            app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", button, "\(button), ")).firstMatch.tap()
            if !app.navigationBars[title].waitForExistence(timeout: 10) { problems.append("\(title) did not open") }
            check(title)
            app.buttons["BackButton"].tap()
        }

        open("Sunday", title: "This Sunday")
        push("Edit team", title: "Schedule")
        push("Edit lineup", title: "Lineup editor")
        open("Tools", title: "Tools")
        open("Team", title: "Sunday band")
        open("Settings", title: "Settings")
        push("Notifications", title: "Notifications")
        push("Design system", title: "Design system")
        open("Library", title: "Library")
        XCTAssertEqual(problems, [], "the keyboard that is not there still moved the sidebar or a column")
    }

    /// The colour of a point of the app's screen, near enough to compare by eye. An iPad on its side still takes its picture upright,
    /// so the app's top is the picture's right and the app's left is the picture's top.
    private func colour(in picture: XCUIScreenshot, _ app: XCUIApplication, x: CGFloat, y: CGFloat) -> [Int] {
        let image = picture.image.cgImage!
        let scale = CGFloat(image.height) / app.frame.width
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: -(app.frame.height - y) * scale, y: x * scale + 1 - CGFloat(image.height), width: CGFloat(image.width), height: CGFloat(image.height)))
        return pixel.prefix(3).map { Int($0) / 8 }
    }
}
