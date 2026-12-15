// Moved from ios/README.md, where this suite was described (README line 99):
//
// the Band choice in that sheet for a song with chords, its style and switches kept for the song, a drummer's band
// starting without drums (`BandUITests`, and the audit of the open choice in `AccessibilityAuditTests`)

import XCTest

/// PLS-489 (captain: approve and build the backing band, made in code, played by the click): the song page's Sound sheet offers a Band choice for a
/// song with chords in time (Amazing Grace, 3/4, carries beats; Come Thou Fount carries none), kept for the song, with a switch for each player.
final class BandUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ route: String = "song-grace", part: String = "Chords", sheet: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-plSilentAudio", "-myPart", part, "-smallestTextSize", "14"] + (sheet ? ["-plState", "sheet=sound"] : []) + extra
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
    }

    private func isOn(_ element: XCUIElement) -> Bool { (element.value as? String) == "1" }

    func testTheSoundSheetOffersABandForASongWithBeatsAndKeepsTheChoice() {
        let app = launch()
        let band = app.switches["band-switch"]
        XCTAssertTrue(band.waitForExistence(timeout: 10), "the Sound sheet has no Band choice")
        XCTAssertFalse(isOn(band), "the band starts off")
        XCTAssertFalse(app.switches["band-drums"].exists, "the players show once the band is on")
        shot(app, "band-off")
        band.tap()
        XCTAssertTrue(isOn(band))
        XCTAssertTrue(app.staticTexts["Waltz"].waitForExistence(timeout: 5), "3/4 plays a waltz")
        let drums = app.switches["band-drums"], bass = app.switches["band-bass"], pad = app.switches["band-pad"]
        XCTAssertTrue(drums.exists && bass.exists && pad.exists, "the band has no switch for each player")
        XCTAssertTrue(isOn(drums) && isOn(bass) && isOn(pad), "a band starts with every player")
        drums.tap()
        XCTAssertFalse(isOn(drums))
        shot(app, "band-on")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Click"].waitForExistence(timeout: 5))
        // The band plays with the click and the choice is kept for the song.
        app.buttons["Click"].tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5), "the click did not start with the band on")
        app.buttons["Sound"].tap()
        XCTAssertTrue(app.switches["band-switch"].waitForExistence(timeout: 5))
        XCTAssertTrue(isOn(app.switches["band-switch"]), "the band choice was not kept")
        XCTAssertFalse(isOn(app.switches["band-drums"]), "the player choice was not kept")
        XCTAssertTrue(app.buttons["Stop click"].exists, "changing the band stopped the click")
        // Put the song back to the default.
        app.switches["band-switch"].tap()
        XCTAssertFalse(app.switches["band-drums"].exists)
        app.terminate()
    }

    func testADrummersBandStartsWithoutDrums() {
        // A drummer has no tempo bar: the Sound button on the drum panel is the way to the Band choice.
        let app = launch(part: "Drums", sheet: false)
        let sound = app.buttons["Sound"]
        XCTAssertTrue(sound.waitForExistence(timeout: 10), "the drum panel has no Sound button")
        sound.tap()
        let band = app.switches["band-switch"]
        XCTAssertTrue(band.waitForExistence(timeout: 10))
        band.tap()
        XCTAssertTrue(app.switches["band-bass"].waitForExistence(timeout: 5))
        XCTAssertFalse(isOn(app.switches["band-drums"]), "a drummer's band started with drums")
        XCTAssertTrue(isOn(app.switches["band-bass"]) && isOn(app.switches["band-pad"]))
        app.terminate()
    }
}
