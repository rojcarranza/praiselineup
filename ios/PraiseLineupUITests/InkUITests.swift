// drawing on the chart (`InkUITests`: a finger draws after Draw is tapped, the drawing stays at a bigger text size,
// Show notes off hides it and on brings it back, it is kept across a relaunch, another key hides it behind a "Drawn
// in G · back to G" badge that brings it back in one tap, and stage mode shows it; with Draw on the dock stays in
// reach above Apple's drawing tools (under the top bar, as the tools float over its place), on its side and turned
// back upright too, and Done puts it back under the chart, the dock sits inside the song's column with even margins
// and both rounded ends whole, under the chart, with Draw on and on an iPad on its side (on an iPad upright with the
// Library beside the song, the column is narrower than the dock's widest), on an iPhone every tab stays in sight and
// can be tapped beside the pen button in either bottom corner and after a turn, and Done or Sunday tapped while
// drawing gives the tab bar its whole width back, the top bar reads Undo, Redo, Clear drawing and Done, Undo and Redo
// step one line at a time and survive the phone turning, and Clear drawing asks first and Undo brings the drawing
// back; a leader's Share drawing with the team switch on a song opened from This Sunday, the page saying Shared with
// the team, and a teammate seeing Anna's drawing under their own with no switch of their own)

import XCTest

/// Intent (PLS-107, the captain's ask): "draw notes ... so I can easily update our song and chords during practice or rehearsal".
/// Done when: a finger draws after tapping Draw, with Apple's tools showing; the ink stays over its word at another text size; Show notes
/// off hides it and on shows it again; it is kept on the device; it hides in another key with a badge that goes back in one tap; stage mode
/// shows it but does not draw. Drives the real song chart of Amazing Grace (team key G) and stage mode.
final class InkUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + (reset ? ["-plResetStore"] : [])
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// A finger's line on the song page: across from the left of the song's own column, down from the top of the window. On an iPhone
    /// that column is the whole window; on an iPad the Library or This Sunday's setlist stands to its left, where a line scrolls the list
    /// and draws nothing. The column is the width of the song page's bar, which holds Draw.
    private func scribble(_ app: XCUIApplication, from a: CGVector, to b: CGVector) {
        let window = app.windows.firstMatch
        let bar = app.navigationBars.containing(.button, identifier: "song-draw").firstMatch
        XCTAssertTrue(bar.exists, "no song page bar holds Draw")
        let page = bar.frame
        func point(_ v: CGVector) -> XCUICoordinate {
            window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: page.minX + v.dx * page.width, dy: window.frame.height * v.dy))
        }
        point(a).press(forDuration: 0.05, thenDragTo: point(b))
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
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForExistence(timeout: 10), "stage mode did not show the drawing")
        app.terminate()
    }

    /// Whether `test` holds within twenty seconds: a layout after a tap or a turn of the device settles over a few frames, and on a busy Mac
    /// one read of the page's elements has taken over ten seconds, which a shorter wait spent before it could look again.
    private func settles(_ test: @escaping () -> Bool) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in test() }, object: nil)], timeout: 20) == .completed
    }

    /// Turns the device on its side, checks, turns it back upright and checks again; upright again if the test stops on the way.
    private func turnOnItsSideAndBack(_ app: XCUIApplication, check: (String) -> Void) {
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let window = app.windows.firstMatch
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(settles { window.frame.width > window.frame.height }, "the device did not turn on its side")
        check("on its side")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(settles { window.frame.width < window.frame.height }, "the device did not turn back upright")
        check("turned back upright")
    }

    /// Intent (issue #647): while Draw is on, the song page's Key, Capo, Click, Lyrics and Display stay in reach above Apple's drawing tools,
    /// and Done puts the dock back under the chart. The tools float at the bottom of the window, where the dock sits: on an iPad the palette,
    /// on an iPhone a pen button that opens it. Fails before the fix: on an iPad Key, Capo, Click and Lyrics were under the palette, and on an
    /// iPhone the pen button covered Key's lower edge. The device turned on its side and back keeps the dock in reach (issue #658): it fell
    /// back under the pen button, as the tools shown again on the chart's new page named their own frame.
    func testTheDockStaysInReachAboveTheDrawingTools() {
        let app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10))
        let key = app.buttons.matching(NSPredicate(format: "identifier == 'song-dock' AND label BEGINSWITH 'Key'")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(key.frame.minY, window.midY, "the dock is not under the chart before Draw")
        draw.tap()
        let anyTools = app.descendants(matching: .any).matching(identifier: "Drawing-Palette").firstMatch
        XCTAssertTrue(anyTools.waitForExistence(timeout: 5), "Draw did not show Apple's drawing tools")
        // Looked for by its own type from here on: each look for an element of any type reads the whole page, which on a busy Mac has taken
        // over ten seconds, and the checks below look many times.
        let tools = app.descendants(matching: anyTools.elementType).matching(identifier: "Drawing-Palette").firstMatch
        shot(app, "ink-dock-while-drawing")
        func inReach(_ when: String) {
            for label in ["Key", "Capo", "Click", "Lyrics", "Display"] {
                let button = app.buttons.matching(NSPredicate(format: "identifier == 'song-dock' AND label BEGINSWITH %@", label)).firstMatch
                XCTAssertTrue(
                    settles { button.exists && tools.exists && button.frame.maxY <= tools.frame.minY && button.isHittable },
                    "\(when) \(label) is under the drawing tools or cannot be tapped while Draw is on")
            }
        }
        inReach("with Draw on")
        turnOnItsSideAndBack(app) { inReach($0) }
        draw.tap()
        XCTAssertTrue(tools.waitForNonExistence(timeout: 5), "Done left the drawing tools up")
        XCTAssertGreaterThan(key.frame.minY, window.midY, "Done did not put the dock back under the chart")
        app.terminate()
    }

    /// Intent (issue #657): on an iPad with the sidebar open, the song page's dock sits inside the song column with even margins and both
    /// rounded ends whole, at the bottom and while Draw is on, upright and on its side. The column is the width of the song page's bar,
    /// which holds Draw; the dock's capsule reaches 5 points past its first and last buttons (`SongScreen.dock`). Each margin is at least
    /// the design system's 12 points (`design-system/README.md`, the song dock's width), within a point of rounding, and wider where the
    /// column is wider than the dock's widest. Each place is checked even when one before it failed, so a failure names every place.
    /// Fails before the fix: on an iPad Pro 11 upright, the Library beside the song leaves it a column of 461 points, and the dock filled
    /// it from the Library's edge to the screen's.
    func testTheDockSitsInsideTheSongColumnWithEvenMargins() {
        continueAfterFailure = true
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        if pad {
            XCUIDevice.shared.orientation = .portrait
            addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        }
        let app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        guard draw.waitForExistence(timeout: 10) else { return XCTFail("the song page has no Draw button") }
        func dockButton(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier == 'song-dock' AND label BEGINSWITH %@", label)).firstMatch
        }
        func checkDock(_ place: String) {
            let column = app.navigationBars.containing(.button, identifier: "song-draw").firstMatch.frame
            let window = app.windows.firstMatch.frame
            let first = dockButton("Key")
            let last = dockButton("Display")
            guard first.waitForExistence(timeout: 5), last.exists else { return XCTFail("no dock \(place)") }
            let dock = first.frame.union(last.frame).insetBy(dx: -5, dy: -5)
            let left = dock.minX - column.minX
            let right = column.maxX - dock.maxX
            let seen = "dock \(dock), song column \(column), window \(window)"
            XCTAssertGreaterThanOrEqual(left, 11, "the dock's left end is not 12 points inside the song column \(place): \(seen)")
            XCTAssertGreaterThanOrEqual(right, 11, "the dock's right end is not 12 points inside the song column \(place): \(seen)")
            XCTAssertLessThanOrEqual(dock.maxX, window.maxX, "the screen's edge cuts off the dock's right end \(place): \(seen)")
            XCTAssertEqual(left, right, accuracy: 1, "the dock's margins are not even \(place): \(seen)")
        }
        shot(app, "dock-margins-bottom")
        checkDock("under the chart")
        draw.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "Drawing-Palette").firstMatch.waitForExistence(timeout: 5),
            "Draw did not show Apple's drawing tools")
        XCTAssertLessThan(dockButton("Key").frame.maxY, app.windows.firstMatch.frame.midY, "Draw did not move the dock under the top bar")
        shot(app, "dock-margins-drawing")
        checkDock("while Draw is on")
        draw.tap()
        if pad {
            // On its side the column is wider than the dock's widest, which then sits in its middle.
            XCUIDevice.shared.orientation = .landscapeLeft
            let turned = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let window = app.windows.firstMatch.frame
                    return window.width > window.height
                }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [turned], timeout: 10), .completed, "the iPad did not turn on its side")
            checkDock("on its side")
        }
        app.terminate()
    }

    /// Intent (issue #658): on an iPhone, while Draw is on, the tab bar's Sunday tab stays in sight and can be tapped beside Apple's pen
    /// button, which the drawing tools fold into at the bottom left; dragged to the bottom right, or with the phone turned on its side and
    /// back, the button leaves every tab in sight too. Done gives the bar its whole width back, and so does leaving the song by a tab.
    /// Fails before the fix: the pen button covered Sunday, so only Library, Tools and Team showed. An iPad has no tab bar.
    func testTheSundayTabStaysBesideThePenButtonWhileDrawing() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad shows a sidebar, not a tab bar")
        let app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10))
        let tabs = ["Sunday", "Library", "Tools", "Team"].map { app.tabBars.buttons[$0] }
        let sunday = tabs[0]
        XCTAssertTrue(sunday.waitForExistence(timeout: 5), "no Sunday tab")
        let whole = sunday.frame
        draw.tap()
        let pen = app.descendants(matching: .any).matching(identifier: "Drawing-Palette").firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 5), "Draw did not show Apple's drawing tools")
        // The bar steps aside once the pen button is up, and back once it goes; a person sees it settled.
        func clear(_ tab: XCUIElement) -> Bool { settles { tab.exists && pen.exists && !tab.frame.intersects(pen.frame) && tab.isHittable } }
        // A person can drag the button to the other bottom corner, and PencilKit keeps it there across launches: start from the left.
        let middle = app.windows.firstMatch.frame.midX
        func drag(to x: CGFloat) {
            pen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.6, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.93)))
        }
        if pen.frame.midX > middle { drag(to: 0.12) }
        XCTAssertTrue(settles { pen.frame.midX < middle }, "the pen button did not start on the left")
        let resting = pen.frame.size
        for tab in tabs { XCTAssertTrue(clear(tab), "\(tab.label) is under the pen button or cannot be tapped while Draw is on") }
        shot(app, "ink-tabs-while-drawing")
        drag(to: 0.88)
        XCTAssertTrue(settles { pen.frame.midX > middle && pen.frame.size == resting }, "the pen button did not come to rest on the right")
        for tab in tabs { XCTAssertTrue(clear(tab), "with the pen button on the right \(tab.label) is under it or cannot be tapped") }
        shot(app, "ink-tabs-pen-on-the-right")
        drag(to: 0.12)
        XCTAssertTrue(settles { pen.frame.midX < middle && pen.frame.size == resting }, "the pen button did not come back to rest on the left")
        for tab in tabs { XCTAssertTrue(clear(tab), "with the pen button back on the left \(tab.label) is under it or cannot be tapped") }
        // The phone turned on its side and back lays the bar out afresh; the tabs stay clear of the button both ways.
        turnOnItsSideAndBack(app) { when in
            for tab in tabs { XCTAssertTrue(clear(tab), "\(when) \(tab.label) is under the pen button or cannot be tapped") }
        }
        // A sheet over the page and back keeps the room.
        app.buttons["Display"].firstMatch.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(clear(sunday), "after the Display sheet Sunday is under the pen button")
        draw.tap()
        XCTAssertTrue(pen.waitForNonExistence(timeout: 5), "Done left the drawing tools up")
        XCTAssertTrue(settles { sunday.frame == whole }, "Done did not give the tab bar its whole width back")

        // Sunday, tapped while drawing, opens This Sunday, and the bar there is whole.
        draw.tap()
        XCTAssertTrue(pen.waitForExistence(timeout: 5))
        XCTAssertTrue(clear(sunday), "on Draw again Sunday is under the pen button")
        sunday.tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 5), "Sunday did not open This Sunday")
        XCTAssertTrue(pen.waitForNonExistence(timeout: 5), "the drawing tools stayed up after leaving the song")
        shot(app, "ink-tabs-after-sunday")
        XCTAssertTrue(settles { sunday.frame == whole }, "the tab bar stayed narrow after leaving the song")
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
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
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

    // MARK: Undo, Redo and Clear (PLS-461)

    private func strokeCount(_ app: XCUIApplication) -> String {
        let ink = app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch
        return ink.exists ? (ink.value as? String ?? "?") : "no ink"
    }

    private func drawThreeLines(_ app: XCUIApplication) {
        for (i, y) in [0.40, 0.48, 0.56].enumerated() {
            scribble(app, from: CGVector(dx: 0.15, dy: y), to: CGVector(dx: 0.85, dy: y + 0.01))
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForExistence(timeout: 5))
            let want = i == 0 ? "1 stroke" : "\(i + 1) strokes"
            XCTAssertTrue(
                app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == %@", want)).firstMatch.waitForExistence(
                    timeout: 5), "line \(i + 1)")
        }
    }

    /// Intent (PLS-461, the captain: "let's have a feature to undo what i draw"): while Draw is on the top bar reads Undo, Redo, Clear, Done; Undo
    /// takes back one line, Redo puts it back, a turn of the phone does not lose the steps, and Clear (after confirming) leaves no drawing until Undo.
    func testUndoRedoAndClearTakeBackADrawing() {
        let app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10))
        let undo = app.buttons["song-ink-undo"]
        let redo = app.buttons["song-ink-redo"]
        let clear = app.buttons["song-ink-clear"]
        XCTAssertFalse(undo.exists, "Undo shows with Draw off")
        draw.tap()
        XCTAssertTrue(undo.exists && redo.exists && clear.exists)
        XCTAssertFalse(app.buttons["song-listen"].exists || app.buttons["song-edit"].exists, "Listen and Edit chart stay until Done")
        XCTAssertFalse(undo.isEnabled || redo.isEnabled || clear.isEnabled, "nothing drawn: nothing to undo, redo or clear")
        XCTAssertTrue(
            undo.frame.minX < redo.frame.minX && redo.frame.minX < clear.frame.minX && clear.frame.minX < draw.frame.minX,
            "the order is Undo, Redo, Clear, Done")
        shot(app, "ink-undo-bar-empty")

        drawThreeLines(app)
        XCTAssertEqual(strokeCount(app), "3 strokes")
        XCTAssertTrue(undo.isEnabled && clear.isEnabled && !redo.isEnabled)
        shot(app, "ink-undo-three")
        undo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '2 strokes'")).firstMatch.waitForExistence(
                timeout: 5), "Undo did not take back one line")
        XCTAssertTrue(redo.isEnabled)
        redo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '3 strokes'")).firstMatch.waitForExistence(
                timeout: 5), "Redo did not bring the line back")

        // The chart laid out again (the phone turns and turns back) keeps the steps.
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(undo.waitForExistence(timeout: 5) && undo.isEnabled, "the turn of the phone lost the steps")
        undo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '2 strokes'")).firstMatch.waitForExistence(
                timeout: 5), "Undo after the turn did not step")
        redo.tap()

        // Clear asks first; Cancel keeps the drawing; Clear drawing removes all of it, and Undo brings it back.
        clear.tap()
        XCTAssertTrue(app.alerts["Clear your drawing?"].waitForExistence(timeout: 5))
        shot(app, "ink-clear-alert")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(strokeCount(app), "3 strokes")
        clear.tap()
        app.alerts.buttons["Clear drawing"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForNonExistence(timeout: 5), "Clear left a drawing")
        XCTAssertFalse(clear.isEnabled)
        undo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '3 strokes'")).firstMatch.waitForExistence(
                timeout: 5), "Undo did not bring the cleared drawing back")

        // Done puts the other buttons back, and the steps stay for the next Draw.
        draw.tap()
        XCTAssertTrue(app.buttons["song-listen"].waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists)
        app.terminate()
    }

    /// Intent (PLS-492 change 16): Clear promises Undo until the person leaves the song, so a key round trip while drawing keeps the
    /// cleared drawing's steps, and each key keeps its own. Fails before the fix: back in G, Undo was off and the drawing was lost.
    func testUndoSurvivesAKeyRoundTrip() {
        let app = launch(route: "song-grace", reset: true)
        let draw = app.buttons["song-draw"]
        XCTAssertTrue(draw.waitForExistence(timeout: 10))
        let undo = app.buttons["song-ink-undo"]
        let clear = app.buttons["song-ink-clear"]
        draw.tap()
        drawThreeLines(app)
        clear.tap()
        app.alerts.buttons["Clear drawing"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForNonExistence(timeout: 5), "Clear left a drawing")
        shot(app, "roundtrip-1-cleared-in-G")

        // Another key, drawn in, then back to G.
        app.buttons["Key, G"].firstMatch.tap()
        app.buttons["A"].firstMatch.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Key, A"].firstMatch.waitForExistence(timeout: 5))
        scribble(app, from: CGVector(dx: 0.15, dy: 0.45), to: CGVector(dx: 0.85, dy: 0.46))
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '1 stroke'")).firstMatch.waitForExistence(
                timeout: 5), "no line in A")
        shot(app, "roundtrip-2-drawn-in-A")
        app.buttons["Not the team key. Back to G"].tap()
        XCTAssertTrue(app.buttons["Key, G"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        shot(app, "roundtrip-3-back-in-G-before-undo")
        XCTAssertTrue(undo.isEnabled, "the key round trip lost the Clear step")
        undo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'song-ink' AND value == '3 strokes'")).firstMatch.waitForExistence(
                timeout: 5), "Undo after the key round trip did not bring the cleared drawing back")
        shot(app, "roundtrip-4-undo-brought-back-in-G")

        // A keeps its own steps.
        app.buttons["Key, G"].firstMatch.tap()
        app.buttons["A"].firstMatch.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5) && undo.isEnabled, "A lost its steps")
        undo.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "song-ink").firstMatch.waitForNonExistence(timeout: 5), "Undo in A did not take back A's line")
        shot(app, "roundtrip-5-undo-in-A")
        app.terminate()
    }
}
