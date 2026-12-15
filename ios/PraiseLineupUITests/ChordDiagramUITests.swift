// Moved from ios/README.md, where this suite was described (README line 99):
//
// the click's bar hiding into the Click button and coming back, a drummer's tempo panel folding into its strip, chart
// lines breaking between words (Holy, Holy, Holy at the default size in lyrics-only mode and at the accessibility
// text sizes), a tapped chord on the ukulele and piano as well as the guitar, the instrument kept for the next chord
// and across a relaunch, the diagram strip following it, and the piano showing the chord a capo shape sounds as
// (`ChordDiagramUITests`)

import XCTest

/// Intent (PLS-332, the captain's pick from the market research): "Tapping a chord shows the keyboard or ukulele shape as well as guitar,
/// offline. Builds on PLS-297." Drives Amazing Grace's real chart: a chord tapped on the chart and in the diagram strip, the instrument picked
/// in the chord sheet, kept for the next chord and across a relaunch, and the piano showing the chord as it sounds under a capo.
final class ChordDiagramUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    /// `instrument` starts the run on that instrument; nil reads what this device remembers, which `reset`'s empty store forgets.
    private func launch(state: String = "", instrument: String? = "Guitar", reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
            + (reset ? ["-plResetStore"] : []) + (instrument.map { ["-diagramInstrument", $0] } ?? []) + (state.isEmpty ? [] : ["-plState", state])
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Taps a chord's name on the chart: each piece reads "chord <name> <syllable>", with the chord drawn above the syllable.
    private func tapChord(_ name: String, in app: XCUIApplication) {
        let piece = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "chord \(name) ")).firstMatch
        XCTAssertTrue(piece.waitForExistence(timeout: 10), "no \(name) on the chart")
        piece.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.2)).tap()
    }

    private func element(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func close(_ app: XCUIApplication) {
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Display"].waitForExistence(timeout: 5))
    }

    func testATappedChordShowsItsUkuleleShapeAndKeyboardAndTheChoiceIsKept() {
        var app = launch()
        tapChord("G7", in: app)
        let guitar = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'G7 chord diagram. '")).firstMatch
        XCTAssertTrue(guitar.waitForExistence(timeout: 5), "the chord sheet did not open on the guitar")
        XCTAssertTrue(guitar.label.contains("Starts at fret 1."), "the guitar diagram does not say its starting fret: \(guitar.label)")
        XCTAssertEqual(guitar.label.components(separatedBy: "; ").count, 6, "the guitar diagram does not have six strings")
        XCTAssertTrue(guitar.label.contains("finger"), "the guitar diagram does not say which finger plays a string: \(guitar.label)")
        shot(app, "sheet-guitar")

        app.buttons["Ukulele"].tap()
        let ukulele = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'G7 chord diagram. '")).firstMatch
        XCTAssertTrue(ukulele.waitForExistence(timeout: 5), "no ukulele diagram for G7")
        XCTAssertEqual(ukulele.label.components(separatedBy: "; ").count, 4, "the ukulele diagram does not have four strings")
        shot(app, "sheet-ukulele")

        app.buttons["Piano"].tap()
        XCTAssertTrue(element("G7 on piano: G, B, D, F", in: app).waitForExistence(timeout: 5), "no keyboard with G B D F for G7")
        XCTAssertTrue(app.staticTexts["G · B · D · F"].exists, "the keyboard's notes are not named under it")
        shot(app, "sheet-piano")

        // The next chord tapped opens on the piano too.
        close(app)
        tapChord("C", in: app)
        XCTAssertTrue(element("C on piano: C, E, G", in: app).waitForExistence(timeout: 5), "the next chord did not open on the piano")

        // And so does a chord after a relaunch, with no instrument named at launch.
        app.terminate()
        app = launch(instrument: nil, reset: false)
        tapChord("D", in: app)
        XCTAssertTrue(element("D on piano: D, F♯, A", in: app).waitForExistence(timeout: 5), "the piano was not kept across a relaunch")
    }

    func testTheStripFollowsTheInstrumentAndThePianoShowsTheChordAsItSoundsUnderACapo() {
        // Amazing Grace in A with capo 2: the chart shows G shapes, which sound as A.
        let app = launch(state: "key=A,capo=2,diagrams=1", instrument: "Piano")
        let strip = app.descendants(matching: .any)["chord-diagram-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no diagram strip")
        let first = app.buttons["A piano diagram"]
        XCTAssertTrue(first.waitForExistence(timeout: 5), "the strip does not show the G shape as the A it sounds on the piano")
        shot(app, "strip-piano-capo")
        first.tap()
        XCTAssertTrue(element("A on piano: A, C♯, E", in: app).waitForExistence(timeout: 5), "the sheet does not show the A that the G shape sounds")
        XCTAssertTrue(app.staticTexts["Capo 2: the G shape sounds as A."].exists, "the sheet does not say why the piano shows A")
        shot(app, "sheet-piano-capo")

        app.buttons["Ukulele"].tap()
        close(app)
        XCTAssertTrue(app.buttons["G ukulele diagram"].waitForExistence(timeout: 5), "the strip did not follow the ukulele picked in the sheet")
        shot(app, "strip-ukulele-capo")
    }
}
