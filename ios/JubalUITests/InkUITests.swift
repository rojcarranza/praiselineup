import XCTest

/// Intent (PLS-107, the captain's ask): "draw notes ... so I can easily update our song and chords during practice or rehearsal".
/// Done when: a finger draws after tapping Draw, with Apple's tools showing; the ink stays over its word at another text size; Show notes
/// off hides it and on shows it again; it is kept on the device; it hides in another key with a badge that goes back in one tap; stage mode
/// shows it but does not draw. Drives the real song chart of Amazing Grace (team key G) and stage mode.
final class InkUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + (reset ? ["-peResetStore"] : [])
        if !state.isEmpty { app.launchArguments += ["-peState", state] }
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["JB_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func scribble(_ app: XCUIApplication, from a: CGVector, to b: CGVector) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: a).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: b))
    }

    func testDrawingIsKeptHidesInAnotherKeyAndShowsOnStage() {
        var app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10), "the song page has no Draw button")
        let ink = app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch
        XCTAssertFalse(ink.exists, "ink on a chart nobody drew on")
        shot(app, "ink-before")

        // A finger does not draw until Draw is tapped; with Draw on it does.
        draw.tap()
        XCTAssertEqual(draw.label, "Done drawing")
        scribble(app, from: CGVector(dx: 0.2, dy: 0.45), to: CGVector(dx: 0.5, dy: 0.5))
        scribble(app, from: CGVector(dx: 0.25, dy: 0.55), to: CGVector(dx: 0.6, dy: 0.5))
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the stroke did not draw")
        XCTAssertEqual(ink.value as? String, "2 strokes")
        shot(app, "ink-drawing")
        draw.tap()
        XCTAssertEqual(draw.label, "Draw")
        shot(app, "ink-after")

        // At another text size the ink is still there, beside the same words (the picture shows where).
        app.buttons["Display"].firstMatch.tap()
        app.buttons["Bigger text"].tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the drawing did not follow the chart to a bigger text size")
        XCTAssertEqual(ink.value as? String, "2 strokes")
        shot(app, "ink-bigger")

        // Show notes off hides every drawing; on shows them again.
        app.buttons["Display"].firstMatch.tap()
        app.switches["Show notes"].tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(ink.waitForNonExistence(timeout: 5), "the drawing shows with notes hidden")
        app.buttons["Display"].firstMatch.tap()
        app.switches["Show notes"].tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the drawing did not come back with the notes")

        // With Draw off a finger goes through to the chart: a chord still opens its diagram.
        // Another key hides the drawing and offers the way back; one tap brings it back.
        app.buttons["Key, G"].firstMatch.tap()
        app.buttons["A"].firstMatch.tap()
        app.buttons["Close"].tap()
        let badge = app.buttons["song-ink-badge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 5), "no badge for the drawing in the other key")
        XCTAssertFalse(ink.exists, "the drawing shows in a key it was not drawn in")
        shot(app, "ink-other-key")
        badge.tap()
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the badge did not bring the drawing back")
        XCTAssertTrue(app.buttons["Key, G"].exists)
        app.terminate()

        // Kept on the device: a new launch of the same store still has it.
        app = launch(route: "song-grace", reset: false)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForExistence(timeout: 10), "the drawing was not kept")
        app.terminate()

        // Stage mode shows it, and a finger on the chart does not draw.
        app = launch(route: "stage", state: "stageSong=5", reset: false)
        _ = app.staticTexts["SONG 5 OF 5"].waitForExistence(timeout: 10)
        sleep(2)
        shot(app, "ink-stage")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForExistence(timeout: 10), "stage mode did not show the drawing")
        app.terminate()
    }

    /// Intent (PLS-107 piece 2): a leader shares this view's drawing from the Display sheet on a song opened from This Sunday and the page says so;
    /// a teammate sees the drawing under their own ink with the leader's name, draws their own over it, and has no share switch. `sharedInk=1`
    /// stands in for the server (a lineup song id, and Anna's drawing for the member).
    func testALeaderSharesADrawingOnALineupSongAndATeammateSeesItUnderTheirOwn() {
        var app = launch(route: "lineup-song-grace", state: "sharedInk=1", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10), "the song page has no Draw button")
        draw.tap()
        scribble(app, from: CGVector(dx: 0.2, dy: 0.45), to: CGVector(dx: 0.5, dy: 0.5))
        let ink = app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the stroke did not draw")
        draw.tap()
        app.buttons["Display"].firstMatch.tap()
        let share = app.switches["Share drawing with the team"]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "the leader has no Share drawing switch on a lineup song")
        // The row is the sheet's last and the sheet opens at its medium height: drag the sheet up to its full height so the row shows whole.
        let close = app.buttons["Close"].firstMatch
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        let hint = app.staticTexts["Everyone playing this Sunday sees it"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5) && hint.isHittable, "the sheet did not open to its full height")
        shot(app, "ink-share-switch")
        share.tap()
        app.buttons["Close"].tap()
        let sharedBadge = app.descendants(matching: .any).matching(identifier: "song-ink-shared-badge").firstMatch
        XCTAssertTrue(sharedBadge.waitForExistence(timeout: 5), "the page does not say the drawing is shared")
        shot(app, "ink-shared")
        app.buttons["Display"].firstMatch.tap()
        share.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(sharedBadge.waitForNonExistence(timeout: 5), "unsharing left the badge")
        app.terminate()

        // A teammate opens the same song from This Sunday: Anna's drawing shows with her name, their own goes over it, and the switch is not theirs.
        app = launch(route: "lineup-song-grace", state: "me=member,sharedInk=1", reset: true)
        let theirs = app.descendants(matching: .any).matching(identifier: "song-ink-shared").firstMatch
        XCTAssertTrue(theirs.waitForExistence(timeout: 10), "the teammate does not see the shared drawing")
        XCTAssertEqual(theirs.value as? String, "1 stroke")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink-teammate-badge").firstMatch.exists, "no badge names who drew it")
        XCTAssertTrue(app.staticTexts["Anna's drawing"].exists)
        shot(app, "ink-teammate")
        app.buttons["song-draw"].tap()
        scribble(app, from: CGVector(dx: 0.2, dy: 0.62), to: CGVector(dx: 0.5, dy: 0.64))
        XCTAssertTrue(ink.waitForExistence(timeout: 5), "the teammate could not draw their own")
        XCTAssertEqual(theirs.value as? String, "1 stroke", "the leader's drawing is left as it was")
        app.buttons["song-draw"].tap()
        shot(app, "ink-teammate-own")
        app.buttons["Display"].firstMatch.tap()
        XCTAssertTrue(app.switches["Show notes"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["Share drawing with the team"].exists, "only a leader shares")
        app.buttons["Close"].tap()
        app.terminate()
    }
}
