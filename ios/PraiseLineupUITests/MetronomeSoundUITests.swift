// Moved from ios/README.md, where this suite was described (README line 99):
//
// the segmented control's and the song dock's labels on one line at the iPad's largest text size, the song rows, Key
// sheet and feed with every word whole at the largest text size, read from pictures of them, the tempo panel's words
// whole at that size at the team's tempo and a practice tempo, stage mode's Hold to exit whole at that size in each
// part and still leaving, Welcome's headline, description and three buttons with every word whole at that size, each
// scrolled into view, the Settings light theme tiles' names with every word whole at every text size and in Dutch at
// the largest, read from pictures of them, and the tiles that share a row starting at the same height, the lineup
// editor's date and badge with every word whole at the iPhone's largest text size, the Notifications page's row that
// turns notifications on with every word whole at the same size, read from a picture of it, This Sunday's date, ready
// ring and song rows inside the iPad's column with every word whole at the largest text size, a team of any size
// inside This Sunday's column with the count's words whole at the default text size, This Sunday's Reference link
// with its word whole and enough of its address to recognise at the largest text size, the same page inside its
// margins at the largest text size with a song of more sections than a row names and its long title whole, the
// Schedule inside its width with its dates, buttons and names whole at the largest text size on an iPad and an
// iPhone, removing a service from the Edit sheet and a long-press menu with a confirmation, the leader's assign sheet
// with Save and notify team and its caption whole and a person picked in every role at the iPhone's largest text
// sizes, the lineup editor's song sheet with Save for this Sunday and its caption whole and the note in view with the
// keys up at the same sizes, and every control reached at the largest, the words typed in its note in view on an
// iPhone on its side with the keys up from the default text size to the second accessibility size, its caption
// readable on an iPad on its side with the keys up, launched that way and turned, at the three largest accessibility
// text sizes, the song page's title whole above a badge that wraps at the same size, the song page inside its margins
// at the same text size with the chart at its largest size and the Display sheet saying the size the chart draws
// there, Edit chart on an iPhone at every accessibility text size with its bottom row's Undo, Redo, Revert, unsaved
// status, Cancel move and Save whole and its help text clear of that row when it opens, and at the default and XXXL
// sizes inside the screen with Cancel move whole while a chord moves and the unsaved status whole after a change, a
// multi-line field's height and keyboard through a system text size change, the lineup editor's Script note above the
// keyboard on an iPad on its side, when tapped and as it grows, New post's field in full at one place on an iPad on
// its side (also on the iPad mini), key change and click through the dock, the metronome's sound choice and volume in
// Tools and in the song screen's Sound sheet (`MetronomeSoundUITests`)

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
