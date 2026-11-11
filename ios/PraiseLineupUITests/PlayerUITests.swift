import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): "the player changes key and tempo without stopping playback".
/// The offline test proves the sound; this shows the page: play stays on through both steppers and time keeps moving.
final class PlayerUITests: UITestCase {
    func testKeyAndTempoChangeWhilePlaying() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools-player", "-plResetStore", "-plState", "audio=demo", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        let file = app.staticTexts["player-file"]
        XCTAssertTrue(file.waitForExistence(timeout: 5), "the demo recording is loaded")
        XCTAssertEqual(file.label, "be thou my vision demo", "the file name is read without its extension and hyphens")
        XCTAssertTrue(app.staticTexts["Stays on this iPhone. Never uploaded."].exists || app.staticTexts["Stays on this iPad. Never uploaded."].exists)
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 3), "playing")
        let increase = app.buttons.matching(identifier: "Increase")
        increase.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["+1"].waitForExistence(timeout: 2), "key up a semitone")
        XCTAssertTrue(app.buttons["Pause"].exists, "still playing after the key change")
        increase.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["101"].waitForExistence(timeout: 2), "tempo at 101 percent")
        XCTAssertTrue(app.buttons["Pause"].exists, "still playing after the tempo change")
        let time = app.staticTexts["player-time"]
        let first = time.label
        XCTAssertTrue(time.waitForNonExistence(timeout: 0.1) || true)
        let moved = NSPredicate(format: "label != %@", first)
        expectation(for: moved, evaluatedWith: time)
        waitForExpectations(timeout: 4)
        app.buttons["Loop A to B"].tap()
        XCTAssertTrue(app.buttons["Looping A to B"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Pause"].exists, "the loop starts without stopping")
    }
}
