// The tuner's microphone question is checked by `TunerUITests`, which resets the app's microphone answer itself
// (`resetAuthorizationStatus(for: .microphone)`) before it launches the app, so it always finds the permission
// undecided.
//
// The test answers Don't allow, so no sound is taken from the Mac.
//
// A system question a UI test leaves on screen is answered by XCTest's own interruption handler in the next test that
// meets it, with its default button: for the microphone question that is Allow, and with the microphone allowed the
// Tuner opens the input, which a Mac in a dark wake answers by aborting the app 9 seconds later (see the dark wake
// note in `ios/README.md`).
//
// In the nightly run of 6 December 2026 a first-run test left the question up after it opened the Tuner, the next
// test allowed the microphone that way, and `TunerUITests`, which then expected the permission undecided without
// resetting it, opened the input and the app aborted on both devices.
//
// So a UI test that opens the Tuner without the demo reading answers the question before it ends.
//
// The suite also checks, with the demo reading and no microphone, that Tools stays on the Tuner after a trip to the
// Library, through an iPad's sidebar as an iPhone's tabs.

import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): the tuner "asks for the microphone only when it opens".
/// The question appears only once Tuner is tapped. The test answers Don't allow, so no sound is taken from the Mac, and checks the page
/// says the microphone is off.
final class TunerUITests: UITestCase {
    func testMicrophoneIsAskedForWhenTheTunerOpensNotAtLaunch() {
        // The test starts with the microphone undecided whatever ran before it on this simulator. A question another test leaves on
        // screen is answered Allow by XCTest's own interruption handler in the next test that meets it, and with the microphone allowed the
        // Tuner opens the input: on a Mac in a dark wake the simulator's audio unit then aborts the app 9 seconds later (ios/README.md), as
        // it did on both devices in the nightly run of 6 December 2026.
        XCUIApplication().resetAuthorizationStatus(for: .microphone)
        let app = launch(LaunchScenario(route: "tools", arguments: ["-myPart", "Chords", "-smallestTextSize", "14"], freshRoot: true))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.buttons["Start click"].appears(within: 5), "Tools opens on the metronome")
        XCTAssertFalse(springboard.alerts.firstMatch.appears(within: 2), "no microphone question on the metronome")
        app.buttons["Tuner"].tap()
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.appears(within: 5), "opening the Tuner asks for the microphone")
        XCTAssertTrue(
            alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") },
            "the question is about the microphone")
        // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
        let refuse = alert.buttons.matching(NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow"])).firstMatch
        XCTAssertTrue(refuse.answersQuestion(within: 10), "the system takes Don't Allow for an answer")
        XCTAssertTrue(app.staticTexts["Microphone is off"].appears(within: 3), "saying no leaves the page explaining itself")
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        app.buttons["Metronome"].tap()
        XCTAssertTrue(app.buttons["Start click"].appears(within: 3), "leaving the tuner returns to the metronome")
    }

    /// The plan's reading, shown without the microphone (`tuner=demo`): the A string 12 cents flat, so the words say Tighten.
    func testDemoReadingSaysWhichWayToTurnAndLocksOnTap() {
        let app = launch(
            LaunchScenario(arguments: ["-plRoute", "tools-tuner", "-plState", "tuner=demo", "-myPart", "Chords", "-smallestTextSize", "14"], freshRoot: true))
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].appears(within: 5))
        XCTAssertEqual(app.descendants(matching: .any)["tuner-note"].label, "A2")
        XCTAssertTrue(app.staticTexts["Tighten"].exists, "a flat string says Tighten")
        XCTAssertTrue(app.staticTexts["12 cents flat"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["tuner-status"].label, "A string, tighten, 12 cents flat")
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "Auto")
        app.buttons["tuner-string-0"].tap()
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "Low E", "tapping a string locks it, and the mode button names it")
        XCTAssertEqual(app.buttons["tuner-string-0"].value as? String, "Locked")
        app.buttons["tuner-auto"].tap()
        app.buttons["tuner-auto-item"].tap()
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "Auto", "Auto is a menu: its Auto item goes back to listening for any string")
    }

    /// Launches the tuner on one of its demos (`TunerDemo`), which need no microphone.
    private func launchTuner(_ state: String, plays: String? = nil) -> XCUIApplication {
        launch(
            LaunchScenario(
                route: "tools-tuner", state: "tuner=\(state)",
                arguments: ["-myPart", "Chords", "-smallestTextSize", "14", "-plSilentAudio"] + (plays.map { ["-myPartPlays", $0] } ?? []), freshRoot: true))
    }

    /// Waits until the element's label is `label`.
    private func reads(_ element: XCUIElement, _ label: String, within timeout: TimeInterval = 20) -> Bool {
        let gets = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        return XCTWaiter().wait(for: [gets], timeout: timeout) == .completed
    }

    /// Intent (the owner's ask: see that a string is done, "so i know when to move to other string to tune"; design `TunerFinish`): after a
    /// picked string has held in tune, the page keeps its tick, calls the next string without one, says what VoiceOver says, and picks it by itself.
    /// `demo-one` plays the low E and stays on the call.
    func testAFinishedStringKeepsItsTickAndThePageCallsTheNextOne() {
        let app = launchTuner("demo-one")
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(reads(status, "Now play the A string, 1 of 6 strings done"), "the page calls the A: \(status.label)")
        XCTAssertEqual(app.buttons["tuner-string-0"].label, "low E string, in tune", "the low E keeps a tick")
        XCTAssertEqual(app.buttons["tuner-string-1"].label, "A string, next")
        XCTAssertEqual(app.buttons["tuner-auto"].value as? String, "A", "the mode button goes on to the A by itself")
    }

    /// Intent (the goal's "until all strings are done"): from the low E, picked once, every string follows without another tap.
    func testEveryStringFollowsTheOneBeforeUntilAllAreDone() {
        let app = launchTuner("demo-run")
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(reads(status, "All 6 strings in tune, Strum them once to check them together", within: 60), "all six get done: \(status.label)")
        for (string, name) in ["low E", "A", "D", "G", "B", "high E"].enumerated() {
            XCTAssertEqual(app.buttons["tuner-string-\(string)"].label, "\(name) string, in tune")
        }
    }

    /// Intent (the goal's "VoiceOver says Low E in tune, next, the A string"): the large tick's words, read as one element.
    func testTheLargeTickSaysTheStringIsInTuneAndNamesTheNext() {
        let app = launchTuner("demo-finish")
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(status.appears(within: 5))
        XCTAssertEqual(status.label, "Low E in tune, next, the A string")
        XCTAssertEqual(app.buttons["tuner-string-1"].label, "A string, next")
        XCTAssertFalse(app.descendants(matching: .any)["tuner-note"].exists, "the reading under the tick is hidden from VoiceOver")
    }

    /// Intent (the goal's "A speaker button beside Auto turns the sound off and is remembered on the device"; VoiceOver's words from the design
    /// `TunerFinish`).
    func testTheSpeakerButtonTurnsTheSoundOffAndIsRemembered() {
        let sound = launchTuner("demo").buttons["tuner-sound"]
        XCTAssertTrue(sound.appears(within: 5))
        XCTAssertEqual(sound.label, "Tuner sound")
        XCTAssertEqual(sound.value as? String, "On", "a new install starts with the sound on")
        sound.tap()
        XCTAssertEqual(sound.value as? String, "Off")
        let again = launch(LaunchScenario(route: "tools-tuner", state: "tuner=demo", arguments: ["-plSilentAudio"], freshRoot: false)).buttons["tuner-sound"]
        XCTAssertTrue(again.appears(within: 5))
        XCTAssertEqual(again.value as? String, "Off", "the next launch keeps it off")
        again.tap()
        XCTAssertEqual(again.value as? String, "On")
    }

    /// Intent (the goal's "until all strings are done"): the last string ends the round, and the page offers the strum check.
    func testTheLastStringEndsTheRoundAndOffersTheStrumCheck() {
        let app = launchTuner("demo-last")
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(reads(status, "All 6 strings in tune, Strum them once to check them together"), "the page says all are done: \(status.label)")
        app.buttons["tuner-strum-check"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-strum-results"].appears(within: 5), "the strum check opens")
        app.buttons["tuner-auto"].tap()
        XCTAssertEqual(app.buttons["tuner-string-0"].label, "low E string, in tune", "the ticks are still there after it")
    }

    /// Intent (the goal's "A tick goes only when that string later reads more than 6 cents off for half a second").
    func testATickGoesWhenItsStringSlipsOutOfTune() {
        let app = launchTuner("demo-slip")
        let low = app.buttons["tuner-string-0"]
        XCTAssertTrue(reads(app.descendants(matching: .any)["tuner-status"], "Now play the A string, 1 of 6 strings done"))
        XCTAssertEqual(low.label, "low E string, in tune", "the low E has its tick")
        low.tap()
        XCTAssertTrue(reads(low, "low E string"), "played again it reads 9 cents sharp for longer than half a second, and the tick goes: \(low.label)")
    }

    /// Intent (issue #998): Tools opens again on the Tuner a person picked after they leave for another section and come back, through an
    /// iPad's sidebar as through an iPhone's tabs. The iPad's detail column builds Tools again on each sidebar pick, and the page went back
    /// to the metronome. `tuner=demo` keeps the microphone out of it.
    func testToolsStaysOnTheTunerAfterATripToTheLibrary() {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "tools", "-plState", "tuner=demo", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14",
                ], freshRoot: true))
        XCTAssertTrue(app.buttons["Start click"].appears(within: 5), "Tools opens on the metronome")
        app.buttons["Tuner"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].appears(within: 5), "the Tuner did not open")
        app.section("Library").tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].waitForNonExistence(timeout: 5), "the Library did not open")
        app.section("Tools").tap()
        XCTAssertTrue(app.descendants(matching: .any)["tuner-note"].appears(within: 5), "Tools went back to the metronome")
        XCTAssertTrue(app.buttons["Tuner"].isSelected, "the Tuner is not the picked side")
        XCTAssertFalse(app.buttons["Start click"].exists, "the metronome shows under the Tuner")
    }

    /// Piece 2 of PLS-844: the live demo shows the number in a fixed slot and no Last reading tag; the held demo's status line, which VoiceOver reads, starts with Last reading.
    func testHeldDemoSaysLastReadingAndLiveDoesNot() {
        let live = launchTuner("demo")
        let status = live.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(status.appears(within: 5))
        XCTAssertEqual(status.label, "A string, tighten, 12 cents flat")
        let held = launchTuner("demo-held")
        let heldStatus = held.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(heldStatus.appears(within: 5))
        XCTAssertEqual(heldStatus.label, "Last reading: A string, tighten, 7 cents flat", "VoiceOver says it is an old reading")
    }
}
