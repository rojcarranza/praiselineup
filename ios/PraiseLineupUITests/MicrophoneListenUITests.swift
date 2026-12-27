// the Tuner and the key finder listening with the microphone allowed and the app still running
// (`MicrophoneListenUITests`, on request only)
//
// It answers Allow and listens through the Mac's microphone, so it runs only with `TEST_RUNNER_PL_LIVE_MICROPHONE=1`
// and skips otherwise; it resets the app's microphone answer before and after each test.

import XCTest

/// Intent (issue #412's goal): with the microphone allowed, the Tuner and the key finder listen and the app keeps running. The audio
/// engine calls each microphone tap on an audio thread of its own; a tap written inside a main-actor method took on main-actor
/// isolation, and Swift stopped the app at the first buffer.
///
/// These tests answer Allow, so they take sound from the Mac's microphone, which `TunerUITests` avoids, and a Mac in a dark wake (the
/// night run) may not deliver it. So they run only on request, with `TEST_RUNNER_PL_LIVE_MICROPHONE=1`; without it they skip, which is
/// not a pass. Each test resets the app's microphone answer before it starts and when it ends, so `TunerUITests` still finds it undecided.
final class MicrophoneListenUITests: UITestCase {
    private var app = XCUIApplication()

    override func setUpWithError() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["PL_LIVE_MICROPHONE"] == "1",
            "set TEST_RUNNER_PL_LIVE_MICROPHONE=1 to listen through the Mac's microphone")
        app.resetAuthorizationStatus(for: .microphone)
        addTeardownBlock { XCUIApplication().resetAuthorizationStatus(for: .microphone) }
    }

    /// The Tuner starts listening as its page opens and keeps listening, which takes the tap dozens of buffers.
    func testTunerListensWithTheMicrophoneAllowed() {
        app = launch(LaunchScenario(route: "tools-tuner", arguments: ["-myPart", "Chords", "-smallestTextSize", "14"], freshRoot: true))
        allowTheMicrophone()
        let status = app.descendants(matching: .any)["tuner-status"]
        XCTAssertTrue(status.appears(within: 5))
        let listening = NSPredicate(format: "label != %@", "Not listening")
        XCTAssertEqual(
            XCTWaiter.wait(for: [expectation(for: listening, evaluatedWith: status)], timeout: 5), .completed,
            "the Tuner listens once the microphone is allowed: \(status.label)")
        // Three seconds of buffers; the app stopping at any of them fails the inverted wait.
        let stopped = expectation(for: NSPredicate(format: "state != %d", XCUIApplication.State.runningForeground.rawValue), evaluatedWith: app)
        stopped.isInverted = true
        wait(for: [stopped], timeout: 3)
        shoot("tuner-listening")
        XCTAssertNotEqual(status.label, "Not listening", "the Tuner is still listening")
        app.buttons["Metronome"].tap()
        XCTAssertTrue(app.buttons["Start click"].appears(within: 3), "leaving the tuner returns to the metronome")
    }

    /// The key finder counts the seconds its tap has heard, so the count reaching three shows the tap ran on the audio thread.
    func testKeyFinderListensWithTheMicrophoneAllowed() {
        app = launch(
            LaunchScenario(
                route: "song-editor", state: "editor=sample", arguments: ["-myPart", "Chords", "-smallestTextSize", "14", "-showStarterSongs", "1"],
                freshRoot: true))
        let find = app.descendants(matching: .any)["editor-original-key-detect"].firstMatch
        for _ in 0..<6 where !(find.exists && find.isHittable) { app.swipeUp() }
        find.tap()
        let listen = app.descendants(matching: .any)["key-detect-listen"].firstMatch
        XCTAssertTrue(listen.appears(within: 5))
        listen.tap()
        allowTheMicrophone()
        XCTAssertTrue(app.staticTexts["Listening… 3 seconds"].appears(within: 10), "the key finder hears the microphone")
        shoot("key-finder-listening")
        XCTAssertEqual(app.state, .runningForeground)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["key-detect-listen"].firstMatch.appears(within: 3), "Cancel stops listening")
    }

    /// With `TEST_RUNNER_PL_SHOTS_DIR` set, keeps a picture of the screen for the change's evidence.
    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func allowTheMicrophone() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.appears(within: 5), "the app asks for the microphone")
        XCTAssertTrue(alert.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("microphone") })
        // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
        XCTAssertTrue(alert.buttons["Allow"].firstMatch.answersQuestion(within: 10), "the system takes Allow for an answer")
    }
}
