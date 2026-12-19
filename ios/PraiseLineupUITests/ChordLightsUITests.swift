import XCTest

/// Intent (the captain's plan, PRD 6.3 and Q16): while the click plays, the chord being played lights up and the chart follows it, using the
/// beats per chord the song carries. Amazing Grace (3/4, 72 bpm) comes with beats; the lit chord is read by VoiceOver as "playing now".
/// The captain's ruling since (PLS-706 part 5): a song whose chords all have beats the chart holds lights by itself, as Amazing Grace does; one
/// whose beats the app only guesses does not light until the person turns the light on, and a person's own choice stays.
final class ChordLightsUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ route: String = "song-grace", state: String? = "playing=1") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"]
            + (state.map { ["-plState", $0] } ?? [])
        app.launch()
        return app
    }

    private func lit(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
    }

    func testTheChordBeingPlayedLightsAfterTheCountIn() {
        // A practice tempo of 36 bpm, half the song's, keeps each chord lit for 5 s: on a busy Mac one look at the screen's
        // elements can take over 3 s, longer than a chord lasts at 72 bpm, and the test would read the chord after it.
        let app = launch(state: "playing=1,practice=36,autoScroll=1")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        // One bar of count-in at 36 bpm is 5 s; then the first chord, G, is lit for three beats (5 s).
        // The wait itself matches the chord G label: reading the label after a wait for any lit chord resolves the element again, and on a
        // loaded Mac that second look came after G's 5 s and read G7 (the nightly's iPad run).
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'chord G, playing now'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 12), "chord G was not lit once the count-in ended")
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("chord-lit.png"))
        }
        // It moves on: after the first chord's three beats (5 s) the one lit is G7.
        let next = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'chord G7, playing now'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10), "the light did not move to the next chord")
        // Stopping the click puts every light out. The bar hides 3 s after the count-in, so the dock's Click brings it back
        // (or, while the bar shows, stops the click itself).
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click'")).firstMatch.tap()
        if app.buttons["Stop click"].waitForExistence(timeout: 2) { app.buttons["Stop click"].tap() }
        XCTAssertTrue(app.buttons["Stop click"].waitForNonExistence(timeout: 5), "the click did not stop")
        XCTAssertTrue(lit(app).waitForNonExistence(timeout: 5), "a chord stayed lit after the click stopped")
        app.terminate()
    }

    /// PLS-489 piece 2: a song with no beats entered (the starter songs have none) lights its chords from beats guessed from the words.
    func testSongWithoutBeatsEnteredLightsItsChordsFromTheGuess() {
        let app = launch("song-well", state: "playing=1,practice=36,autoScroll=1")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10))
        let first = lit(app)
        let appeared = first.waitForExistence(timeout: 14)
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            let name = ProcessInfo.processInfo.environment["PL_SHOT_NAME"] ?? "guess-lit"
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
        }
        XCTAssertTrue(appeared, "a song with no beats entered lit no chord")
        app.terminate()
    }

    /// PLS-706 part 4: the band went to another section than the chart's order says, so the person taps that section's name and the light
    /// catches up to it at the next bar. Amazing Grace's chart plays Verse 1 for 36 beats (12 bars of 3/4) before Verse 2: at 36 bpm that is
    /// a minute, so a chord lit inside Verse 2 within 15 s of the tap can only come from the catch-up.
    func testTappingASectionNameMovesTheLightThere() {
        let app = launch(state: "playing=1,practice=36,autoScroll=1")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        XCTAssertTrue(lit(app).waitForExistence(timeout: 12), "no chord lit once the count-in ended")
        let verse2 = app.chartHeading("Verse 2")
        XCTAssertTrue(verse2.waitForExistence(timeout: 2), "Verse 2's name is not on the chart")
        // On an iPhone the chart pages in two columns, Verse 2 beside Verse 1 on the right; on an upright iPad the chart's first column
        // holds Verse 2 under Verse 1. Either way a light in Verse 1 sits before Verse 2's name.
        let start = lit(app).frame, name = verse2.frame
        XCTAssertTrue(start.maxX < name.minX || start.maxY <= name.minY, "the light did not start in Verse 1: it is at \(start), Verse 2's name at \(name)")
        verse2.tap()
        let deadline = Date().addingTimeInterval(15)
        var inVerse2 = false
        while Date() < deadline, !inVerse2 {
            let light = lit(app), heading = app.chartHeading("Verse 2")
            if light.exists, heading.exists {
                inVerse2 = light.frame.minY > heading.frame.maxY && light.frame.minX >= heading.frame.minX - 8
            }
            if !inVerse2 { Thread.sleep(forTimeInterval: 0.5) }
        }
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("caught-up-verse-2.png"))
        }
        XCTAssertTrue(inVerse2, "the light did not move to Verse 2 after its name was tapped")
        // The tap moved only the light: the click still plays and no note sheet opened over the chart.
        XCTAssertTrue(app.buttons["Stop click"].exists || app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click'")).firstMatch.exists)
        XCTAssertFalse(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'ote'")).firstMatch.exists, "a note sheet opened")
        app.terminate()
    }

    /// With the light switched off no chord lights, so a section's name keeps its note tap and the light stays out.
    func testSectionNameTapWithAutoScrollOffMovesNoLight() {
        let app = launch(state: "playing=1,practice=36,autoScroll=0")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        let verse2 = app.chartHeading("Verse 2")
        XCTAssertTrue(verse2.waitForExistence(timeout: 2))
        verse2.tap()
        let appeared = lit(app).waitForExistence(timeout: 8)
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("section-tap-auto-scroll-off.png"))
        }
        XCTAssertFalse(appeared, "a chord lit after a section tap with Auto-scroll off")
        app.terminate()
    }

    /// A song whose every chord line has beats lights its chords with nobody turning anything on (PLS-706 part 5).
    func testATimedSongLightsItsChordsByItself() {
        let app = launch(state: "playing=1,practice=36")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        let first = lit(app)
        XCTAssertTrue(first.waitForExistence(timeout: 12), "a song with beats on every chord line lit no chord by default")
        XCTAssertTrue(first.label.hasPrefix("chord G, playing now"), first.label)
        app.terminate()
    }

    /// A song whose beats are only guessed from its words does not light by default: the guess does not match how the band plays it.
    func testASongWithGuessedBeatsDoesNotLightByDefault() {
        let app = launch("song-well", state: "playing=1,practice=36")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        XCTAssertFalse(lit(app).waitForExistence(timeout: 14), "a chord lit on a song with guessed beats")
        app.terminate()
    }

    /// With the light switched off, as a person can on any song, no chord lights while the click plays; turning it on lights the chord sounding.
    func testNoChordLightsWhileTheLightIsOffUntilItIsOn() {
        let app = launch(state: "playing=1,practice=36,autoScroll=0")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        // The count-in (5 s) and the first chord's three beats (5 s) pass with nothing lit.
        let appeared = lit(app).waitForExistence(timeout: 12)
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("auto-scroll-off.png"))
        }
        XCTAssertFalse(appeared, "a chord lit while the light was off")
        // The bar has hidden by now: the dock's Click brings it back, and Auto-scroll on it lights the chord sounding.
        if !app.buttons["Auto-scroll"].exists { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click'")).firstMatch.tap() }
        XCTAssertTrue(app.buttons["Auto-scroll"].waitForExistence(timeout: 2), "the metronome bar did not come back")
        app.buttons["Auto-scroll"].tap()
        XCTAssertTrue(lit(app).waitForExistence(timeout: 10), "no chord lit once Auto-scroll was on")
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("auto-scroll-on.png"))
        }
        app.terminate()
    }
}
