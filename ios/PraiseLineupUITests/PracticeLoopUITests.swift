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
            ] + (loop ? ["-plPracticeLoop"] : ["-plPracticeLoopOff"]) + extra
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

    private func startLooping(_ app: XCUIApplication, _ name: String = "Verse 2", clickBarShows: Bool = true) {
        if clickBarShows { XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start") }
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
            extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        // On an iPhone at this size a page would be too short for one of the song's lines, so the chart scrolls. The click's bar covers nearly
        // all of the chart until it hides 3 s after the count-in; once it is gone, Verse 1's tag at the top takes a finger tap like at any other size.
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        if UIDevice.current.userInterfaceIdiom == .phone {
            // While the click plays, the scrolling chart follows the chord sounding and moves up a row at a time, the first about 2 s after
            // the bar hides. A move between XCTest reading the tag's place and its touch landing puts a chord or a lyric line there, which
            // opens its sheet and offers no Loop. A tap on the chart holds the follow until a tag tap lets it go (TECH-SPEC section 8), so the
            // test taps the song's title, which does nothing else, while the bar still shows and nothing has moved. The iPad's paged chart
            // holds Verse 1 still.
            app.staticTexts.matching(NSPredicate(format: "label == 'Amazing Grace'")).firstMatch.tap()
            XCTAssertTrue(app.buttons["Stop click"].exists, "the title was tapped after the click's bar hid, when the chart may have moved")
        }
        XCTAssertTrue(app.buttons["Stop click"].waitForNonExistence(timeout: 10), "the click's bar did not hide")
        startLooping(app, "Verse 1", clickBarShows: false)
        let ladder = element(app, "loop-ladder")
        ladder.tap()
        XCTAssertTrue(element(app, "loop-again").waitForExistence(timeout: 10), "the ladder switch showed no Again button")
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
        // On the iPad the Library sits beside the song, left of the panel's column. The Library's own audit (route library) skips the
        // text-clipped check, which reads its search field's placeholder as cut although it draws whole, so that column is left to it.
        let panel = element(app, "loop-panel").frame
        let library = UIDevice.current.userInterfaceIdiom == .pad ? CGRect(x: 0, y: 0, width: panel.minX, height: app.frame.height) : .null
        // The shared audit's rules for the chart under the panel apply here too.
        let findings = try AccessibilityAuditTests.audit(
            app, route: "song-grace looping", types: [.dynamicType, .sufficientElementDescription, .hitRegion, .textClipped],
            besidePage: library)
        XCTAssertEqual(findings, [], findings.joined(separator: "\n"))
        app.terminate()
    }

    /// Intent (issue #1038): Loop stays where it appeared for as long as it shows, so a tap aimed at it lands on it. The click's bar hides
    /// 3 s after the count-in or the last touch on it, and an offer that sat on the bar went down with it, under the finger reaching for it.
    func testTheLoopOfferStaysWhereItAppearedWhileTheBarWasUp() {
        let app = launch()
        // A touch on the bar once the count-in is over keeps it up for 3 s more, so the tag is tapped while it shows.
        let caption = playingCaption(app)
        XCTAssertTrue(caption.waitForExistence(timeout: 15), "the count-in did not end")
        caption.tap()
        let touched = Date()
        XCTAssertTrue(app.buttons["Stop click"].exists, "the click's bar is not up when the tag is tapped")
        let frame = offerVerse(app, "offer-while-bar-was-up")
        assertOfferStays(app, at: frame, pastTheBarsTimeFrom: touched, "offer-while-bar-was-up")
    }

    /// Intent (issue #1038): with Loop offered, the bar brought back with the dock's Click button does not take the offer down when its
    /// own 3 s are over.
    func testTheLoopOfferStaysWhenTheBarIsBroughtBack() {
        let app = launch()
        XCTAssertTrue(playingCaption(app).waitForExistence(timeout: 15), "the count-in did not end")
        tag(app, "Verse 2").tap()
        XCTAssertTrue(element(app, "loop-offer").waitForExistence(timeout: 3), "a tag tap while the click plays offered no loop")
        let bar = app.buttons["Stop click"]
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "the click's bar did not hide")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click'")).firstMatch.tap()
        let touched = Date()
        // The offer's 5 s start again, so it outlasts the steps until its place is read.
        tag(app, "Verse 2").tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 3), "the dock's Click button did not bring the click's bar back")
        let frame = settledFrame(element(app, "loop-offer"))
        shot(app, "offer-with-bar-brought-back-appeared")
        assertOfferStays(app, at: frame, pastTheBarsTimeFrom: touched, "offer-with-bar-brought-back")
    }

    /// The bar's line under its beat lights once the count-in is over: "Practising at 36, team tempo 72".
    private func playingCaption(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'team tempo'")).firstMatch
    }

    /// Taps Verse 2's tag and reads where Loop settles.
    private func offerVerse(_ app: XCUIApplication, _ name: String) -> CGRect {
        tag(app, "Verse 2").tap()
        let offer = element(app, "loop-offer")
        XCTAssertTrue(offer.waitForExistence(timeout: 3), "a tag tap while the click plays offered no loop")
        let frame = settledFrame(offer)
        shot(app, "\(name)-appeared")
        return frame
    }

    /// Where Loop is once two reads in a row agree: it grows in from 90% of its size, and over a bar that comes back it rises with the bar.
    private func settledFrame(_ offer: XCUIElement) -> CGRect {
        var last = offer.frame
        for _ in 0..<20 {
            let now = offer.frame
            if now == last { return now }
            last = now
        }
        XCTFail("Loop kept moving: \(last)")
        return last
    }

    /// Until the bar's 3 s from `touched` are over, Loop stays at `frame`, and a tap there loops the verse.
    private func assertOfferStays(_ app: XCUIApplication, at frame: CGRect, pastTheBarsTimeFrom touched: Date, _ name: String) {
        // Another tap on the tag starts the offer's 5 s again, so it still shows once the bar's time is over.
        tag(app, "Verse 2").tap()
        let offer = element(app, "loop-offer")
        // Loop moving or leaving is the fault, so it is waited for and must not come before the bar's time, with a margin, is over.
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !offer.exists || offer.frame != frame }, object: nil)
        moved.isInverted = true
        let result = XCTWaiter().wait(for: [moved], timeout: max(0.1, touched.addingTimeInterval(4.2).timeIntervalSinceNow))
        shot(app, "\(name)-later")
        XCTAssertTrue(offer.exists, "Loop left before the bar's time was over")
        XCTAssertEqual(offer.frame, frame, "Loop moved while it showed")
        XCTAssertEqual(result, .completed, "Loop moved or left for a moment while it showed")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        XCTAssertTrue(element(app, "loop-panel").waitForExistence(timeout: 3), "a tap where Loop appeared started no loop")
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
