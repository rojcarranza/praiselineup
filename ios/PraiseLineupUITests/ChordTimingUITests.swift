import XCTest

/// Intent (PLS-706 part 2): time each chord from the Listen recording's timed lyrics, behind the `chord-timing` switch, saving to the team's
/// chart only through Edit chart's For everyone and Save. Drives an imported chart of a real song against the real lrclib.net, so it runs on
/// request: set TEST_RUNNER_PL_LIVE_LRCLIB=1, and write each chart's recording pick into the simulator's defaults first (the test cannot write the
/// app's defaults): `xcrun simctl spawn <udid> defaults write com.rojcarranza.praiselineup spotifyTrack.cho-<title in lower-case letters> -data <hex of the
/// SpotifyTrack JSON>`, for the titles "Praise You Anywhere Timed", "... Far", "... Off" and "... Nothing" (each ending in the letters of PL_LIVE_SUFFIX; the Nothing pick is titled with a song LRCLIB does not have) (a chart at 100 BPM against the recording's 108). Skipped without it, which is not a pass.
final class ChordTimingUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    /// Each test's chart has a title of its own, so it is a new song in the store; the recording pick for each is written under its id.
    /// Letters added to every title (PL_LIVE_SUFFIX), so a run makes songs the store has not seen: a chart this test timed and saved keeps its typed
    /// beats, and a later run on the same simulator would find them and time nothing.
    private static let suffix = ProcessInfo.processInfo.environment["PL_LIVE_SUFFIX"] ?? ""

    private func chart(tempo: Int, title: String) -> String {
        """
        {title: \(title)}
        {key: B}
        {time: 4/4}
        {tempo: \(tempo)}
        {start_of_verse: Intro}
        [B] [–] [Ema9] [–]
        {end_of_verse}
        {start_of_verse: Verse 1}
        Sometimes you've gotta [B]dance
        Through the darkness, sing through the fire
        [Ema9]Praise when it don't make sense
        Sometimes you've gotta [G#m]stare
        Down the giant, [B/F#]worship from the lion's [Ema9]den
        {end_of_verse}
        {start_of_verse: Verse 2}
        Sometimes you've gotta [B]shout it
        From the mountain, louder in the valley
        [Ema9]Trusting that He's gonna get you there
        Sometimes you've gotta [G#m]welcome
        The wonder, [B/F#]wait for the answer
        [Ema9]Worship with your hands in the air
        I'll praise You anywhere
        {end_of_verse}
        """
    }

    private func launch(tempo: Int, title base: String, switchOn: Bool) throws -> XCUIApplication {
        let title = Self.suffix.isEmpty ? base : base + " " + Self.suffix
        try XCTSkipIf(ProcessInfo.processInfo.environment["PL_LIVE_LRCLIB"] != "1", "PL_LIVE_LRCLIB is not set; this journey reaches lrclib.net and only runs on request")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try chart(tempo: tempo, title: title).write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-cho-" + title.lowercased().filter(\.isLetter), "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-plImport", file.path, "-plImportSave"] + (switchOn ? ["-plSwitchesOn", "chord-timing"] : [])
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func openForEveryone(_ app: XCUIApplication) {
        let edit = app.buttons["song-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 20), "the imported chart did not open")
        edit.tap()
        let everyone = app.buttons["For everyone"]
        XCTAssertTrue(everyone.waitForExistence(timeout: 5), "the leader was not offered the team's chart")
        everyone.tap()
    }

    func testALeaderTimesTheChartFromTheRecordingAndSavesIt() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Timed", switchOn: true)
        openForEveryone(app)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        let time = app.buttons["time-from-recording"]
        XCTAssertTrue(time.waitForExistence(timeout: 5), "Edit chart has no Time chords from recording")
        shot(app, "before-timing")
        time.tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "after-timing")
        XCTAssertTrue(message.label.contains("Check them"), "the chart was not timed: \(message.label)")
        XCTAssertNotEqual(app.staticTexts["edit-status"].label, "No changes")
        app.buttons["edit-done"].tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Done did not offer Save")
        save.tap()
        XCTAssertTrue(app.buttons["song-edit"].waitForExistence(timeout: 10), "Save did not close Edit chart")
        shot(app, "saved")
    }

    func testAChartFarFromTheRecordingsTempoIsRefusedWithAPlainMessage() throws {
        let app = try launch(tempo: 100, title: "Praise You Anywhere Far", switchOn: true)
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "far-tempo")
        XCTAssertTrue(message.label.contains("Check the song's tempo"), message.label)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
    }

    func testTheButtonIsAbsentWhileTheSwitchIsOff() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Off", switchOn: false)
        openForEveryone(app)
        XCTAssertTrue(app.staticTexts["edit-status"].waitForExistence(timeout: 5))
        shot(app, "switch-off")
        XCTAssertFalse(app.buttons["time-from-recording"].exists, "the button shows with the switch off")
    }

    func testASongTheServiceHasNoTimedLyricsForSaysSoAndKeepsTheChart() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Nothing", switchOn: true)
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "no-lyrics")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
    }
}
