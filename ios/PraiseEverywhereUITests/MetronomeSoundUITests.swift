import XCTest

/// PLS-67 (captain): "update or add a new tone for the metronome so that I have options like I'm playing with the drums ...
/// also if you can increase the sound a bit". The sound choice and the volume slider in Tools, and the Sound button on the
/// song screen's metronome bar.
final class MetronomeSoundUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func selected(_ element: XCUIElement) -> Bool { element.isSelected }

    func testToolsMetronomeOffersThreeSoundsAndAVolumeSlider() {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "tools", "-peResetStore", "-peSilentAudio"]
        app.launch()
        let click = app.buttons["Click"], drums = app.buttons["Drum beat"], soft = app.buttons["Soft drum beat"]
        XCTAssertTrue(click.waitForExistence(timeout: 10), "the metronome did not offer the Click sound")
        XCTAssertTrue(drums.exists && soft.exists, "the metronome did not offer both drum beats")
        click.tap()
        XCTAssertTrue(selected(click))

        soft.tap()
        XCTAssertTrue(selected(soft), "Soft drum beat was not picked")
        XCTAssertFalse(selected(click))
        let slider = app.sliders["Metronome volume"]
        XCTAssertTrue(slider.exists, "no volume slider beside the sound choice")
        slider.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(slider.value as? String, "100 percent", "the slider did not move")

        // The click plays in the chosen sound: starting and stopping works with a drum beat.
        app.buttons["Start click"].tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5))
        drums.tap()
        XCTAssertTrue(selected(drums))
        XCTAssertTrue(app.buttons["Stop click"].exists, "changing the sound stopped the metronome")
        app.buttons["Stop click"].tap()
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 5))

        // Put the phone's choice back so other tests start from the default.
        click.tap()
        slider.adjust(toNormalizedSliderPosition: 0.78)
        app.terminate()
    }

    func testSongMetronomeBarOpensTheSoundSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "song-grace", "-peResetStore", "-peSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        XCTAssertTrue(app.buttons["Key, G"].waitForExistence(timeout: 10))
        app.buttons["Click"].tap()
        let sound = app.buttons["Sound"]
        XCTAssertTrue(sound.waitForExistence(timeout: 5), "the metronome bar has no Sound button")
        sound.tap()
        XCTAssertTrue(app.staticTexts["Metronome sound"].waitForExistence(timeout: 5), "the Sound button did not open the sheet")
        let drums = app.buttons["Drum beat"]
        XCTAssertTrue(drums.exists)
        drums.tap()
        XCTAssertTrue(selected(drums))
        XCTAssertTrue(app.sliders["Metronome volume"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5), "the metronome stopped when the sheet closed")
        // Back to the default for other tests.
        app.buttons["Sound"].tap()
        app.buttons["Click"].firstMatch.tap()
        app.buttons["Close"].tap()
        app.terminate()
    }
}
