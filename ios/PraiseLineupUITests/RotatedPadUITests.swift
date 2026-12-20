import XCTest

/// Intent (task PREB-37's goal): "On an iPad rotated partway through a session, the chart's Key sheet opens with its content showing, and
/// after the song editor closes the dock returns to the bottom of the screen at full chart text size." Once an iPad has turned after
/// launch and a keyboard has been up, UIKit goes on reporting a keyboard that is not there. The iPhone never showed this, so iPad only.
final class RotatedPadUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "this journey is the iPad's")
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    /// Launched upright and turned on its side, then a leader types in PRD 7.5's Amazing Grace and saves: the new song's chart, keyboard gone.
    /// `-plDesignSystem 1` lists Settings' Design system row, a page only test runs reach, which the name card test opens.
    private func chartOfASongTypedAfterRotating() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", "library", "-plDesignSystem", "1", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "editor=sample",
        ]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 10), "the Library did not open")
        app.buttons["Add song"].tap()
        let type = app.descendants(matching: .any)["Type ChordPro"].firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 10), "Add song does not offer Type ChordPro")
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
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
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

        app.openTextEditor()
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
        func open(_ section: String, title: String?) {
            sidebar.staticTexts[section].tap()
            // Library opens on the person's own library, titled with its name, so it is known by its Add song button.
            let shown = title.map { app.navigationBars[$0] } ?? app.buttons["Add song"]
            if !shown.waitForExistence(timeout: 10) { problems.append("\(section) did not open") }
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
        push("Edit setlist", title: "Setlist editor")
        open("Tools", title: "Tools")
        open("Team", title: "Sunday band")
        open("Settings", title: "Settings")
        push("Notifications", title: "Notifications")
        push("Design system", title: "Design system")
        open("Library", title: nil)
        XCTAssertEqual(problems, [], "the keyboard that is not there still moved the sidebar or a column")
    }

    /// Intent (task PREB-47's goal): "On an iPad on its side, tapping the lineup editor's Script note brings the field above the on-screen
    /// keyboard, so a leader can see what they type." With no earlier keyboard, and in the state the tests above reach, where a keyboard has been up.
    func testTheScriptNoteRisesAboveTheKeyboardOnAnIPadLaunchedOnItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "lineup-editor", "-plDesignSystem", "1", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        typeInTheScriptNote(app)
    }

    func testTheScriptNoteRisesAboveTheKeyboardOnAnIPadRotatedAfterLaunch() {
        let app = chartOfASongTypedAfterRotating()
        app.collectionViews["Sidebar"].staticTexts["Sunday"].tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 10), "This Sunday did not open")
        app.buttons["Edit setlist"].tap()
        typeInTheScriptNote(app)
    }

    /// Intent (task PLS-659's goal): "Stage mode on the iPad fills the screen at a readable size." An iPad launched upright and turned, with the Script
    /// note's keyboard up and down once, reported a keyboard that was not there, and stage mode's footer ended 372 pt above the bottom of the screen.
    func testStageModeFillsTheScreenOnAnIPadTurnedAfterLaunchWithTheKeyboardUpAndDownOnce() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", "sunday", "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "announce=0",
        ]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 15), "This Sunday did not open")
        app.buttons["Edit setlist"].tap()
        let note = app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Pray after'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 15), "the lineup editor did not show the Script note")
        note.tap()
        let keyboard = app.otherElements.matching(identifier: "inputView").firstMatch
        let up = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in keyboard.exists && keyboard.frame.minY < app.frame.maxY }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [up], timeout: 10), .completed, "no on-screen keyboard came up for the Script note")
        app.buttons["BackButton"].tap()
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10), "did not return to This Sunday")
        app.buttons["Start stage mode"].tap()
        XCTAssertTrue(app.buttons["Hold to exit"].waitForExistence(timeout: 10), "stage mode did not open")
        let next = app.buttons["stage-next-song"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "stage mode showed no next song")
        let gapBelowTheFooter = app.frame.maxY - next.frame.maxY
        shoot("stage-mode-after-keyboard")
        XCTAssertLessThan(gapBelowTheFooter, 60, "stage mode's footer ends \(gapBelowTheFooter) pt above the bottom of the screen")
    }

    /// The field reads as only its caret's line once it holds the keyboard, so the words under its box stand for its bottom edge. The keyboard's
    /// own element leaves out the bar above its keys; `inputView` holds the bar too.
    private func typeInTheScriptNote(_ app: XCUIApplication) {
        let note = app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'Pray after'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 15), "the lineup editor did not show the Script note")
        note.tap()
        let keyboard = app.otherElements.matching(identifier: "inputView").firstMatch
        let label = app.staticTexts["Script note"]
        let below = app.staticTexts["Shown on This Sunday and in stage mode."]
        func comes(_ condition: @escaping () -> Bool) -> Bool {
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)], timeout: 10) == .completed
        }
        /// A simulator that takes itself to have a hardware keyboard holds this element below the screen, where every field clears it and proves nothing.
        func keysOnScreen() -> Bool { keyboard.exists && keyboard.frame.minY < app.frame.maxY }
        XCTAssertTrue(comes(keysOnScreen), "no on-screen keyboard came up for the Script note")
        /// The test's typed keys can take the keyboard down and bring it back, so each reading waits for it.
        func clearOfTheKeyboard() -> Bool { comes { keysOnScreen() && below.frame.maxY <= keyboard.frame.minY } }
        let rose = clearOfTheKeyboard()
        shoot("script-note-above-keyboard")
        XCTAssertTrue(rose, "the tap left the Script note ending at y \(below.frame.maxY), under the keyboard's top at y \(keyboard.frame.minY)")
        XCTAssertGreaterThanOrEqual(label.frame.minY, app.navigationBars["Setlist editor"].frame.maxY, "the Script note rose under the bar")
        note.typeText(" Keys alone on verse two.\nBand back in on the chorus.\nEnd on the last line.\nHold the final chord.")
        XCTAssertTrue("\(note.value ?? "")".hasSuffix("Hold the final chord."), "the typing did not reach the Script note: \(note.value ?? "")")
        let followed = clearOfTheKeyboard()
        shoot("script-note-typed-above-keyboard")
        XCTAssertTrue(followed, "typing left the Script note ending at y \(below.frame.maxY), under the keyboard's top at y \(keyboard.frame.minY)")
    }

    /// Intent (task PREB-48's goal): "On an iPad on its side, whether launched that way or turned, the New post sheet opens at the same place
    /// every time with its Keep after 30 days row in full above the Post button." The system's form sheet takes one of two top floors with the keyboard
    /// up, by whether the app has turned since launch; the second floor cuts the sheet off behind Post. Run alone on one simulator: a reading is a place.
    /// Task PRE-58's goal holds it to the same on the smallest iPad, "using a short-sheet layout such as Post in the title row". PLS-7 took the Keep row
    /// away ("No Pray button and no expiry anywhere"), so the field the words go in is now the last thing above Post, and it is the one held in full.
    private func newPostWithTheKeyboardUp(turnedAfterLaunch: Bool) -> (
        title: CGFloat, fieldTop: CGFloat, fieldBottom: CGFloat, postTop: CGFloat, postBottom: CGFloat, keyboardTop: CGFloat
    ) {
        XCUIDevice.shared.orientation = turnedAfterLaunch ? .portrait : .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "team", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        if turnedAfterLaunch { XCUIDevice.shared.orientation = .landscapeLeft }
        XCTAssertTrue(app.buttons["New post"].waitForExistence(timeout: 10), "the Team tab did not open")
        app.buttons["New post"].tap()
        let keyboard = app.otherElements.matching(identifier: "inputView").firstMatch
        let title = app.staticTexts["New post"]
        let field = app.descendants(matching: .any)["post-text"].firstMatch
        let post = app.buttons["Post to Sunday band"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "New post did not show its field")
        XCTAssertTrue(app.buttons["Announcement"].exists, "the leader's New post does not offer Announcement")
        func place() -> [CGFloat] { [title.frame.minY, field.frame.minY, field.frame.maxY, post.frame.minY, post.frame.maxY, keyboard.frame.minY] }
        /// Settled: the keyboard's keys are on screen and the sheet has stopped moving for a moment.
        var last = place()
        var steady = 0
        let settled = XCTWaiter.wait(
            for: [
                XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in
                        let now = place()
                        steady = now == last ? steady + 1 : 0
                        last = now
                        return keyboard.exists && keyboard.frame.minY < app.frame.maxY && steady >= 5
                    }, object: nil)
            ], timeout: 20)
        shoot("new-post-\(turnedAfterLaunch ? "turned" : "side")")
        XCTAssertEqual(settled, .completed, "no settled New post with the keyboard up")
        app.terminate()
        return (last[0], last[1], last[2], last[3], last[4], last[5])
    }

    func testNewPostOpensAtOnePlaceWithItsFieldInFullOnAnIPadOnItsSide() {
        let side = newPostWithTheKeyboardUp(turnedAfterLaunch: false)
        let turned = newPostWithTheKeyboardUp(turnedAfterLaunch: true)
        XCTAssertEqual(turned.title, side.title, accuracy: 1, "New post opened at y \(turned.title) after a turn and y \(side.title) on a launch on its side")
        for (way, place) in [("on its side", side), ("turned", turned)] {
            XCTAssertLessThanOrEqual(
                place.fieldBottom, place.keyboardTop - 8,
                "launched \(way), the field ends at y \(place.fieldBottom) behind the keyboard at y \(place.keyboardTop)")
            // The body's visible area ends 8 points above Post. Where a sheet has no room for Post under the field (the iPad mini), Post sits above it, in the title row.
            XCTAssertTrue(
                place.fieldBottom <= place.postTop - 8 || place.postBottom <= place.fieldTop,
                "launched \(way), the field at y \(place.fieldTop) to \(place.fieldBottom) is behind Post at y \(place.postTop) to \(place.postBottom)")
        }
    }

    /// Intent (task PRE-58's goal, as above): the sheet in full is for use, so with the keyboard still up a leader types and posts.
    func testAPostTypedWithTheKeyboardUpReachesTheFeedOnAnIPadOnItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "team", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        XCTAssertTrue(app.buttons["New post"].waitForExistence(timeout: 10), "the Team tab did not open")
        app.buttons["New post"].tap()
        let text = app.textViews["post-text"].exists ? app.textViews["post-text"] : app.textFields["post-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 10), "New post did not open")
        text.tap()
        text.typeText("Please pray for my exam on Thursday.")
        let keyboard = app.otherElements.matching(identifier: "inputView").firstMatch
        // The harness types through a hardware keyboard it attaches for the typing, and the iOS 27.0 simulator holds the keys below the screen until it
        // detaches (AccessibilityAuditTests' `type`), so a reading as the typing ends finds none. The keys are read once they stand on the screen again.
        let keysUp = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in keyboard.exists && keyboard.frame.minY < app.frame.maxY }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [keysUp], timeout: 15), .completed, "no on-screen keyboard came up for New post")
        let post = app.buttons["Post to Sunday band"]
        XCTAssertTrue(post.isHittable, "Post is out of reach at y \(post.frame.minY), with the keyboard at y \(keyboard.frame.minY)")
        post.tap()
        XCTAssertTrue(app.staticTexts["Please pray for my exam on Thursday."].waitForExistence(timeout: 5), "the post did not reach the feed")
    }

    /// The colour of a point of the app's screen, near enough to compare by eye. An iPad on its side still takes its picture upright,
    /// so the app's top is the picture's right and the app's left is the picture's top.
    private func colour(in picture: XCUIScreenshot, _ app: XCUIApplication, x: CGFloat, y: CGFloat) -> [Int] {
        let image = picture.image.cgImage!
        let scale = CGFloat(image.height) / app.frame.width
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(
            image,
            in: CGRect(x: -(app.frame.height - y) * scale, y: x * scale + 1 - CGFloat(image.height), width: CGFloat(image.width), height: CGFloat(image.height))
        )
        return pixel.prefix(3).map { Int($0) / 8 }
    }
}
