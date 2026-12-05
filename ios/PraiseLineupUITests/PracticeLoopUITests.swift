import XCTest

/// Intent (PLS-751, the plan the captain approved): while the song page's click plays, a tap on a section's tag offers Loop for it; looping
/// shows a panel, and the tempo ladder starts at 80% of the song's tempo and climbs 2 BPM after each pass; Again keeps the tempo for one
/// more pass; the close button ends the loop. With the feature switch off the tag tap only moves the light, as before.
/// Amazing Grace (3/4, 72 BPM) carries beats: Verse 2 is 36 beats. The saved practice tempo of 36 lies under the ladder's slowest start
/// (40), so the ladder starts at 80% of 72, which is 58, and a pass at 58 BPM lasts about 37 s.
final class PracticeLoopUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(loop: Bool = true, state: String = "playing=1,practice=36,autoScroll=1", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            [
                "-plRoute", "song-grace", "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14",
                "-plState", state,
            ] + (loop ? ["-plPracticeLoop"] : []) + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func tag(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'chart-section-name' AND label CONTAINS %@", name)).firstMatch
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func startLooping(_ app: XCUIApplication, _ name: String = "Verse 2") {
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        let tag = tag(app, name)
        XCTAssertTrue(tag.waitForExistence(timeout: 5), "\(name)'s tag is not on the chart")
        tag.tap()
        let offer = element(app, "loop-offer")
        let offered = offer.waitForExistence(timeout: 3)
        if !offered { shot(app, "no-offer-\(name)") }
        XCTAssertTrue(offered, "a tag tap while the click plays offered no loop: \(tag.label) \(tag.frame) hittable \(tag.isHittable)")
        XCTAssertEqual(offer.label, "Loop \(name)")
        shot(app, "loop-offer")
        offer.tap()
        XCTAssertTrue(element(app, "loop-panel").waitForExistence(timeout: 3), "Loop showed no loop panel")
        // The panel grows in over the dock; a tap before it settles lands where its switch is not yet.
        let ladder = element(app, "loop-ladder")
        XCTAssertTrue(ladder.waitForExistence(timeout: 3))
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: ladder)
        XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 3), .completed, "the loop panel's ladder switch never came into reach")
    }

    func testATagTapOffersLoopAndTheLadderClimbsAPassAtATime() {
        let app = launch()
        startLooping(app)
        XCTAssertTrue(element(app, "loop-head").label.hasPrefix("Looping Verse 2, pass 1"), element(app, "loop-head").label)
        shot(app, "loop-panel")
        element(app, "loop-ladder").tap()
        let tempo = element(app, "loop-tempo")
        XCTAssertTrue(tempo.waitForExistence(timeout: 3), "the ladder showed no tempo")
        XCTAssertEqual(tempo.label, "58 BPM, climbing to 72", "the ladder starts at 80% of the song's 72 BPM")
        let again = element(app, "loop-again")
        XCTAssertEqual(again.label, "Again: play 58 once more")
        shot(app, "loop-ladder")
        // A pass of Verse 2 at 58 BPM is about 37 s; the loop starts at the next bar, so the climb comes within 50 s.
        let climbed = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'loop-tempo' AND label BEGINSWITH '60 BPM'")).firstMatch
        XCTAssertTrue(climbed.waitForExistence(timeout: 50), "the tempo did not rise 2 BPM after a pass: \(tempo.label)")
        XCTAssertTrue(element(app, "loop-head").label.hasPrefix("Looping Verse 2, pass 2"), element(app, "loop-head").label)
        shot(app, "loop-climbed")
        again.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'loop-again' AND label == 'Again, on: 60 plays once more'"))
                .firstMatch.waitForExistence(timeout: 3), "Again did not hold the tempo")
        shot(app, "loop-again-held")
        element(app, "loop-close").tap()
        XCTAssertTrue(element(app, "loop-panel").waitForNonExistence(timeout: 3), "closing left the loop panel up")
        XCTAssertTrue(
            app.buttons["Stop click"].exists || app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click'")).firstMatch.exists,
            "closing the loop stopped the click")
        app.terminate()
    }

    func testTheLadderSettingsChangeTheStart() {
        let app = launch()
        startLooping(app)
        element(app, "loop-ladder").tap()
        XCTAssertTrue(element(app, "loop-ladder-settings").waitForExistence(timeout: 3))
        element(app, "loop-ladder-settings").tap()
        let start = element(app, "ladder-start")
        XCTAssertTrue(start.waitForExistence(timeout: 3), "Ladder settings opened no sheet")
        shot(app, "ladder-settings")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 3))
        app.terminate()
    }

    func testTheLoopPanelAtTheLargestTextSize() {
        let app = launch(
            state: "playing=1,practice=36,autoScroll=1,loop=1,ladder=1",
            extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        // At this size the chart pages, and a tap on a section's tag there does not reach the page's section tap, so the light does not
        // move either; the launch state starts the loop with the ladder on.
        XCTAssertTrue(element(app, "loop-again").waitForExistence(timeout: 10), "the launch state started no loop")
        XCTAssertTrue(element(app, "loop-close").isHittable, "the close button is off the screen at the largest text size")
        shot(app, "loop-ladder-largest-text")
        // Past half the page the panel scrolls; Again is reached in it.
        let again = element(app, "loop-again")
        for _ in 0..<4 where !again.isHittable { element(app, "loop-tempo").swipeUp(velocity: .slow) }
        again.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'loop-again' AND label BEGINSWITH 'Again, on'"))
                .firstMatch.waitForExistence(timeout: 3), "Again could not be pressed at the largest text size")
        shot(app, "loop-again-largest-text")
        app.terminate()
    }

    func testTheLoopPanelPassesTheAccessibilityAudit() throws {
        let app = launch()
        startLooping(app)
        element(app, "loop-ladder").tap()
        XCTAssertTrue(element(app, "loop-again").waitForExistence(timeout: 3))
        // The shared audit's rules for the chart under the panel apply here too.
        let findings = try AccessibilityAuditTests.audit(
            app, route: "song-grace looping", types: [.dynamicType, .sufficientElementDescription, .hitRegion, .textClipped])
        XCTAssertEqual(findings, [], findings.joined(separator: "\n"))
        app.terminate()
    }

    /// The switch off: a tag tap moves the light as before and offers nothing.
    func testWithTheSwitchOffATagTapOffersNoLoop() {
        let app = launch(loop: false)
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        let tag = app.staticTexts["Verse 2"].firstMatch
        XCTAssertTrue(tag.waitForExistence(timeout: 5))
        tag.tap()
        let offered = element(app, "loop-offer").waitForExistence(timeout: 3)
        shot(app, "switch-off-tag-tap")
        XCTAssertFalse(offered, "Loop was offered with the switch off")
        app.terminate()
    }
}
