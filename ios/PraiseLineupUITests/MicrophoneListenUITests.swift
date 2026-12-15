// Moved from ios/README.md, where this suite was described (README line 358, 99):
//
// This Sunday's ready ring, Mark ready on a song opened from This Sunday and never on one opened from the Library,
// and the leader's assign sheet, stage mode (offline opening time, taps never leave, hold exits, arrow keys, the Pad
// button off until tapped, naming the key the header shows on every lineup song and off after a second tap or leaving
// stage mode, the locked drummer panel, a drummer reaching every button on an iPhone at the largest text size,
// upright and on its side, and the whole page on its side at the ordinary text sizes, a singer reaching the whole
// chart there by finger, tap and pedal, the chart above the footer with the song's details whole at every
// accessibility text size, a drummer's title whole there however long, upright and on its side, and the page filling
// the screen's width in each part from the smallest text size to the largest), first run (live against the test
// server with its test sign-in: create a church, join by code, members, hand-over and Delete my account, how This
// Sunday and the Schedule name the leader, and a session the server ends on This Sunday going back to Welcome;
// skipped when the server is unreachable), the feed, the tuner's microphone question, the Tuner and the key finder
// listening with the microphone allowed and the app still running (`MicrophoneListenUITests`, on request only)
//
// Also described together with `TunerUITests`: see the comment at the top of `TunerUITests.swift`.

import XCTest

/// Intent (issue #412's goal): with the microphone allowed, the Tuner and the key finder listen and the app keeps running. The audio
/// engine calls each microphone tap on an audio thread of its own; a tap written inside a main-actor method took on main-actor
/// isolation, and Swift stopped the app at the first buffer.
///
/// These tests answer Allow, so they take sound from the Mac's microphone, which `TunerUITests` avoids, and a Mac in a dark wake (the
/// night run) may not deliver it. So they run only on request, with `TEST_RUNNER_PL_LIVE_MICROPHONE=1`; without it they skip, which is
/// not a pass. Each test resets the app's microphone answer before it starts and when it ends, so `TunerUITests` still finds it undecided.
final class MicrophoneListenUITests: UITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PL_LIVE_MICROPHONE"] == "1",
                          "set TEST_RUNNER_PL_LIVE_MICROPHONE=1 to listen through the Mac's microphone")
        app.resetAuthorizationStatus(for: .microphone)
        addTeardownBlock { [app] in app.resetAuthorizationStatus(for: .microphone) }
    }

    /// The Tuner starts listening as its page opens and keeps listening, which takes the tap dozens of buffers.
    func testTunerListensWithTheMicrophoneAllowed() {
        app.launchArguments = ["-plRoute", "tools-tuner", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"]
        app.launch()
        allowTheMicrophone()
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let listening = NSPredicate(format: "label != %@", "Not listening")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: listening, evaluatedWith: status)], timeout: 5), .completed,
                       "the Tuner listens once the microphone is allowed: \(status.label)")
        // Three seconds of buffers; the app stopping at any of them fails the inverted wait.
        let stopped = expectation(for: NSPredicate(format: "state != %d", XCUIApplication.State.runningForeground.rawValue), evaluatedWith: app)
        stopped.isInverted = true
        wait(for: [stopped], timeout: 3)
        shoot("tuner-listening")
        XCTAssertNotEqual(status.label, "Not listening", "the Tuner is still listening")
        app.buttons["Metronome"].tap()
        XCTAssertTrue(app.buttons["Start click"].waitForExistence(timeout: 3), "leaving the tuner returns to the metronome")
    }

    /// The key finder counts the seconds its tap has heard, so the count reaching three shows the tap ran on the audio thread.
    func testKeyFinderListensWithTheMicrophoneAllowed() {
        app.launchArguments = ["-plRoute", "song-editor", "-plState", "editor=sample", "-plResetStore", "-myPart", "Chords",
                               "-smallestTextSize", "14", "-showStarterSongs", "1"]
        app.launch()
        let find = app.descendants(matching: .any)["editor-original-key-detect"].firstMatch
        for _ in 0..<6 where !(find.exists && find.isHittable) { app.swipeUp() }
        find.tap()
        let listen = app.descendants(matching: .any)["key-detect-listen"].firstMatch
        XCTAssertTrue(listen.waitForExistence(timeout: 5))
        listen.tap()
        allowTheMicrophone()
        XCTAssertTrue(app.staticTexts["Listening… 3 seconds"].waitForExistence(timeout: 10), "the key finder hears the microphone")
        shoot("key-finder-listening")
        XCTAssertEqual(app.state, .runningForeground)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["key-detect-listen"].firstMatch.waitForExistence(timeout: 3), "Cancel stops listening")
    }

    /// With `TEST_RUNNER_PL_SHOTS_DIR` set, keeps a picture of the screen for the change's evidence.
    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func allowTheMicrophone() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "the app asks for the microphone")
        XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") })
        // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
        alert.buttons["Allow"].firstMatch.tap()
    }
}
