import XCTest

/// Intent (the captain's plan, PRD 6.3 and Q16): while the click plays, the chord being played lights up and the chart follows it, using the
/// beats per chord the song carries. Amazing Grace (3/4, 72 bpm) comes with beats; the lit chord is read by VoiceOver as "playing now".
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
        let app = launch(state: "playing=1,practice=36")
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 10), "the click did not start")
        // One bar of count-in at 36 bpm is 5 s; then the first chord, G, is lit for three beats (5 s).
        let first = lit(app)
        XCTAssertTrue(first.waitForExistence(timeout: 12), "no chord lit once the count-in ended")
        XCTAssertTrue(first.label.hasPrefix("chord G, playing now"), first.label)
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
        let app = launch("song-well", state: "playing=1,practice=36")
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
}
