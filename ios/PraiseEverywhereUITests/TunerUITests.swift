import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): the tuner "asks for the microphone only when it opens".
/// Run with the permission reset (`xcrun simctl privacy <device> reset microphone com.rojcarranza.praiseeverywhere`), as
/// the gate does first: the question appears only once Tuner is tapped. It answers Don't allow, so no sound is taken
/// from the Mac, and checks the page says the microphone is off. With the permission already decided the question
/// does not appear and the page is checked as it stands.
final class TunerUITests: XCTestCase {
    func testMicrophoneIsAskedForWhenTheTunerOpensNotAtLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "tools", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 5), "Tools opens on the metronome")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "no microphone question on the metronome")
        app.buttons["Tuner"].tap()
        let alert = springboard.alerts.firstMatch
        let asked = alert.waitForExistence(timeout: 5)
        if asked {
            XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") }, "the question is about the microphone")
            alert.buttons["Don’t Allow"].exists ? alert.buttons["Don’t Allow"].tap() : alert.buttons["Don't Allow"].tap()
            XCTAssertTrue(app.staticTexts["Microphone is off"].waitForExistence(timeout: 3), "saying no leaves the page explaining itself")
            XCTAssertTrue(app.buttons["Open Settings"].exists)
        } else {
            let status = app.staticTexts["tuner-status"]
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Microphone is off"].exists || status.label == "Listening" || status.label.hasSuffix("tune") || status.label.hasSuffix("flat") || status.label.hasSuffix("sharp"), "the page shows where it stands: \(status.label)")
        }
        app.buttons["Metronome"].tap()
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 3), "leaving the tuner returns to the metronome")
    }

    /// The design's reading, shown without the microphone (`tuner=demo`): A, 8 cents flat, the A string lit.
    func testDemoReadingDrawsTheNoteNeedleAndString() {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "tools-tuner", "-peResetStore", "-peState", "tuner=demo", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        XCTAssertTrue(app.staticTexts["tuner-note"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["tuner-note"].label, "A2")
        XCTAssertEqual(app.staticTexts["tuner-status"].label, "8 cents flat")
        // The six string chips read as one element: "Nearest string A".
        XCTAssertTrue(app.otherElements["Nearest string A"].exists)
    }
}
