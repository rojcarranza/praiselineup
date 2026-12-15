// key change and click through the dock, the metronome's sound choice and volume in Tools and in the song screen's
// Sound sheet (`MetronomeSoundUITests`)

import XCTest

/// PLS-67 (captain): "update or add a new tone for the metronome so that I have options like I'm playing with the drums ...
/// also if you can increase the sound a bit". The sound choice and the volume slider in Tools, and the Sound button on the
/// song screen's metronome bar.
final class MetronomeSoundUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func selected(_ element: XCUIElement) -> Bool { element.isSelected }

    func testToolsMetronomeOffersThreeSoundsAndAVolumeSlider() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools", "-plResetStore", "-plSilentAudio"]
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
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"]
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
        // The bar hides 3 seconds after its last touch, the time in the sheet included, and the click plays on behind the
        // Click button, which then shows its tempo. Waiting for that state keeps the test the same however long the sheet
        // took: on a busy Mac the bar could already be gone when the sheet closed.
        XCTAssertTrue(app.buttons["Stop click"].waitForNonExistence(timeout: 6), "the bar did not hide after the sheet closed")
        XCTAssertTrue(app.buttons["Click, 72"].exists, "the metronome stopped when the sheet closed")
        // Back to the default for other tests: the Click button brings the bar back with its Sound button.
        app.buttons["Click, 72"].tap()
        app.buttons["Sound"].tap()
        app.buttons["Click"].firstMatch.tap()
        app.buttons["Close"].tap()
        app.terminate()
    }
}
