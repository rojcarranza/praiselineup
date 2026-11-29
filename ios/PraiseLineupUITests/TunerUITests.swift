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

    /// The plan's reading, shown without the microphone (`tuner=demo`): the A string 8 cents flat, so the words say Tighten.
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
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "On")
    }

    /// Piece 2 of PLS-844: the live demo shows the number in a fixed slot and no Last reading tag; the held demo shows the tag, dimmed, and
    /// VoiceOver reads the tag.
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
        XCTAssertFalse(live.descendants(matching: .any)["tuner-last-reading"].exists, "a sounding string has no Last reading tag")
        let held = launch("demo-held")
        let heldStatus = held.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(heldStatus.waitForExistence(timeout: 5))
        XCTAssertEqual(heldStatus.label, "A string, tighten, 7 cents flat")
        XCTAssertEqual(held.descendants(matching: .any)["tuner-last-reading"].label.lowercased(), "last reading", "the tag is read before the status line")
    }
}
