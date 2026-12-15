// Moved from ios/README.md, where this suite was described (README line 358):
//
// The tuner's microphone question is checked by `TunerUITests`, which resets the app's microphone answer itself
// (`resetAuthorizationStatus(for: .microphone)`) before it launches the app, so it always finds the permission
// undecided.
//
// The test answers Don't allow, so no sound is taken from the Mac.
//
// A system question a UI test leaves on screen is answered by XCTest's own interruption handler in the next test that
// meets it, with its default button: for the microphone question that is Allow, and with the microphone allowed the
// Tuner opens the input, which a Mac in a dark wake answers by aborting the app 9 seconds later (above).
//
// In the nightly run of 6 December 2026 a first-run test left the question up after it opened the Tuner, the next
// test allowed the microphone that way, and `TunerUITests`, which then expected the permission undecided without
// resetting it, opened the input and the app aborted on both devices.
//
// So a UI test that opens the Tuner without the demo reading answers the question before it ends.
//
// The suite also checks, with the demo reading and no microphone, that Tools stays on the Tuner after a trip to the
// Library, through an iPad's sidebar as an iPhone's tabs. `MicrophoneListenUITests` answers Allow and listens through
// the Mac's microphone, so it runs only with `TEST_RUNNER_PL_LIVE_MICROPHONE=1` and skips otherwise; it resets the
// app's microphone answer before and after each test.

import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): the tuner "asks for the microphone only when it opens".
/// The question appears only once Tuner is tapped. The test answers Don't allow, so no sound is taken from the Mac, and checks the page
/// says the microphone is off.
final class TunerUITests: UITestCase {
    func testMicrophoneIsAskedForWhenTheTunerOpensNotAtLaunch() {
        let app = XCUIApplication()
        // The test starts with the microphone undecided whatever ran before it on this simulator. A question another test leaves on
        // screen is answered Allow by XCTest's own interruption handler in the next test that meets it, and with the microphone allowed the
        // Tuner opens the input: on a Mac in a dark wake the simulator's audio unit then aborts the app 9 seconds later (ios/README.md), as
        // it did on both devices in the nightly run of 6 December 2026.
        app.resetAuthorizationStatus(for: .microphone)
        app.launchArguments = ["-plRoute", "tools", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 5), "Tools opens on the metronome")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "no microphone question on the metronome")
        app.buttons["Tuner"].tap()
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "opening the Tuner asks for the microphone")
        XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") }, "the question is about the microphone")
        // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
        alert.buttons.matching(NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow"])).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Microphone is off"].waitForExistence(timeout: 3), "saying no leaves the page explaining itself")
        XCTAssertTrue(app.buttons["Open Settings"].exists)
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
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].waitForNonExistence(timeout: 5), "the Library did not open")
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
