import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): the tuner "asks for the microphone only when it opens".
/// Run with the permission reset (`xcrun simctl privacy <device> reset microphone com.rojcarranza.praiselineup`), as
/// the gate does first: the question appears only once Tuner is tapped. It answers Don't allow, so no sound is taken
/// from the Mac, and checks the page says the microphone is off. With the permission already decided the question
/// does not appear and the page is checked as it stands.
final class TunerUITests: UITestCase {
    func testMicrophoneIsAskedForWhenTheTunerOpensNotAtLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 5), "Tools opens on the metronome")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "no microphone question on the metronome")
        app.buttons["Tuner"].tap()
        let alert = springboard.alerts.firstMatch
        let asked = alert.waitForExistence(timeout: 5)
        if asked {
            XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") }, "the question is about the microphone")
            // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
            alert.buttons.matching(NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow"])).firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Microphone is off"].waitForExistence(timeout: 3), "saying no leaves the page explaining itself")
            XCTAssertTrue(app.buttons["Open Settings"].exists)
        } else {
            let status = app.descendants(matching: .any)["tuner-status"]
            XCTAssertTrue(status.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Microphone is off"].exists || status.label == "Play a string" || status.label.contains("string,"), "the page shows where it stands: \(status.label)")
        }
        app.buttons["Metronome"].tap()
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 3), "leaving the tuner returns to the metronome")
    }

    /// The plan's reading, shown without the microphone (`tuner=demo`): the A string 12 cents flat, so the words say Tighten.
    func testDemoReadingSaysWhichWayToTurnAndLocksOnTap() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "tools-tuner", "-plResetStore", "-plState", "tuner=demo", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["tuner-note"].label, "A2")
        XCTAssertTrue(app.staticTexts["Tighten"].exists, "a flat string says Tighten")
        XCTAssertTrue(app.staticTexts["12 cents flat"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["tuner-status"].label, "A string, tighten, 12 cents flat")
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "On")
        app.buttons["tuner-string-0"].tap()
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "Off", "tapping a string locks it")
        XCTAssertEqual(app.buttons["tuner-string-0"].value as? String, "Locked")
        app.buttons["tuner-auto"].tap()
        app.buttons["tuner-auto-item"].tap()
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "On", "Auto is a menu: its Auto item goes back to listening for any string")
    }

    /// Intent (issue #998): Tools opens again on the Tuner a person picked after they leave for another section and come back, through an
    /// iPad's sidebar as through an iPhone's tabs. The iPad's detail column builds Tools again on each sidebar pick, and the page went back
    /// to the metronome. `tuner=demo` keeps the microphone out of it.
    func testToolsStaysOnTheTunerAfterATripToTheLibrary() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", "tools", "-plResetStore", "-plState", "tuner=demo", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14",
        ]
        app.launch()
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 5), "Tools opens on the metronome")
        app.buttons["Tuner"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].waitForExistence(timeout: 5), "the Tuner did not open")
        app.section("Library").tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 5), "the Library did not open")
        app.section("Tools").tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].waitForExistence(timeout: 5), "Tools went back to the metronome")
        XCTAssertTrue(app.buttons["Tuner"].isSelected, "the Tuner is not the picked side")
        XCTAssertFalse(app.buttons["Start click"].exists, "the metronome shows under the Tuner")
    }

    /// Piece 2 of PLS-844: the live demo shows the number in a fixed slot and no Last reading tag; the held demo's status line, which VoiceOver reads, starts with Last reading.
    func testHeldDemoSaysLastReadingAndLiveDoesNot() {
        func launch(_ state: String) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = ["-plRoute", "tools-tuner", "-plResetStore", "-plState", "tuner=\(state)", "-myPart", "Chords", "-smallestTextSize", "14"]
            app.launch()
            return app
        }
        let live = launch("demo")
        let status = live.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertEqual(status.label, "A string, tighten, 12 cents flat")
        let held = launch("demo-held")
        let heldStatus = held.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(heldStatus.waitForExistence(timeout: 5))
        XCTAssertEqual(heldStatus.label, "Last reading: A string, tighten, 7 cents flat", "VoiceOver says it is an old reading")
    }
}
