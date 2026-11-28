import XCTest

/// Intent (PLS-767 part 3): each phone times a song by itself from the Listen recording's timed lyrics and the recording's tempo, behind the
/// `chord-timing` switch, with no button and nothing written into the team's chart. Drives an imported chart of a real song against the real
/// lrclib.net and reccobeats.com, so the tests that reach them run on request: set TEST_RUNNER_PL_LIVE_LRCLIB=1 and nothing else (the recording
/// pick of each chart is passed as a launch argument). A skip is not a pass. The test with no Time chords button needs no network and runs in every UI run.
final class ChordTimingUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    /// The chart as a person writes it with no beats, its lines broken where the recording's timed lyrics break them, so the phone's own timing can
    /// reach three in four of its chord lines: a line split differently from the recording's is left guessed, and the light stays off.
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
        Sometimes you've gotta [B]dance through the darkness
        Sing through the fire
        [Ema9]Praise when it don't make sense
        Sometimes you've gotta [G#m]stare down the giant
        [B/F#]Worship from the lion's [Ema9]den
        {end_of_verse}
        {start_of_verse: Verse 2}
        Sometimes you've gotta [B]shout it from the mountain
        Louder in the valley
        [Ema9]Trusting that He's gonna get you there
        Sometimes you've gotta [G#m]welcome the wonder
        [B/F#]Wait for the answer
        [Ema9]Worship with your hands in the air
        I'll praise You anywhere
        {end_of_verse}
        {start_of_chorus: Chorus}
        [B]Praise, give Him praise, give Him praise
        In my highest grace, give Him [Ema9]praise, give Him praise
        [G#m]In my highest, He is worthy
        Yes, He is worthy of [B/F#]all of the praise
        {end_of_chorus}
        {start_of_verse: Verse 3}
        Sometimes you've gotta [B]praise in the prison
        Cry out to heaven
        [Ema9]Shout it 'til the doors swing wide
        {end_of_verse}
        {start_of_verse: Outro}
        [G#m] [–] [B/F#] [–] [Ema9] [–] [B] [–]
        {end_of_verse}
        """
    }

    /// The same song with every chord line's beats typed in, as a chart timed from the recording and saved holds them, and running on to a third verse so
    /// the demo player's 74 s into the recording falls inside it. The beats are worked out from the recording's timed lyrics at about 108 BPM. The
    /// third verse's last chord ends about 10 s after 74 s, about when the timed lyrics arrive, so a chord row of 18 s follows it: the light,
    /// which goes on at the song's tempo after the last sung line, still has chords to move through however long lrclib.net takes to answer.
    private func timedChart(title: String) -> String {
        """
        {title: \(title)}
        {key: B}
        {time: 4/4}
        {tempo: 108}
        {start_of_verse: Intro}
        [B] [–] [Ema9] [–]
        {x_beats: 12 12}
        {end_of_verse}
        {start_of_verse: Verse 1}
        Sometimes you've gotta [B]dance
        {x_beats: 10}
        Through the darkness, sing through the fire
        [Ema9]Praise when it don't make sense
        {x_beats: 6}
        Sometimes you've gotta [G#m]stare
        {x_beats: 6}
        Down the giant, [B/F#]worship from the lion's [Ema9]den
        {x_beats: 4 6}
        {end_of_verse}
        {start_of_verse: Verse 2}
        Sometimes you've gotta [B]shout it
        {x_beats: 10}
        From the mountain, louder in the valley
        [Ema9]Trusting that He's gonna get you there
        {x_beats: 6}
        Sometimes you've gotta [G#m]welcome
        {x_beats: 6}
        The wonder, [B/F#]wait for the answer
        {x_beats: 4}
        [Ema9]Worship with your hands in the air
        {x_beats: 8}
        I'll praise You anywhere
        {end_of_verse}
        {start_of_chorus: Chorus}
        [B]Praise, give Him praise, give Him praise
        {x_beats: 10}
        In my highest grace, give Him [Ema9]praise, give Him praise
        {x_beats: 4}
        [G#m]In my highest, He is worthy
        {x_beats: 14}
        Yes, He is worthy of [B/F#]all of the praise
        {x_beats: 8}
        {end_of_chorus}
        {start_of_verse: Verse 3}
        Sometimes you've gotta [B]praise in the prison
        {x_beats: 8}
        Cry out to heaven
        [Ema9]Shout it 'til the doors swing wide
        {x_beats: 8}
        {end_of_verse}
        {start_of_verse: Outro}
        [G#m] [–] [B/F#] [–] [Ema9] [–] [B] [–]
        {x_beats: 8 8 8 8}
        {end_of_verse}
        """
    }

    /// `recording` is the pick written into the app's defaults for this chart (a Spotify pick saved with a length); `live` marks a test that
    /// reaches lrclib.net.
    private func launch(tempo: Int, title: String, recording: (title: String, artist: String, seconds: Int) = ("Praise You Anywhere", "Brandon Lake", 216),
                        switchOn: Bool, live: Bool = true, timed: Bool = false, route: Bool = true, extra: [String] = []) throws -> XCUIApplication {
        if live { try XCTSkipIf(ProcessInfo.processInfo.environment["PL_LIVE_LRCLIB"] != "1", "PL_LIVE_LRCLIB is not set; this journey reaches lrclib.net and only runs on request") }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try (timed ? timedChart(title: title) : chart(tempo: tempo, title: title)).write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let songID = "cho-" + title.lowercased().filter(\.isLetter)
        let pick = #"{"uri":"spotify:track:placeholder","title":"\#(recording.title)","artist":"\#(recording.artist)","duration":\#(recording.seconds)}"#
        // A launch argument's value is read as a property list, where <hex> is data: the app finds the pick as it finds one saved from Listen.
        let hex = Data(pick.utf8).map { String(format: "%02x", $0) }.joined()
        let app = XCUIApplication()
        // Each launch starts from an empty store: one left by an earlier run keeps a chart this test saved with typed beats, so the
        // song would time nothing, and one left by another suite can make this person a member, who is not offered For everyone.
        app.launchArguments = (route ? ["-plRoute", "song-" + songID] : []) + ["-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-spotifyTrack." + songID, "<\(hex)>",
                               "-plImport", file.path, "-plImportSave"] + (switchOn ? ["-plSwitchesOn", "chord-timing"] : []) + extra
        app.launch()
        return app
    }

    /// PLS-767 part 3, ahead of time: with this Sunday's lineup holding an imported chart whose recording was picked, the app times it without the
    /// song being opened. The readout (a debug-build element) names what each song's timing came to; a not-timed answer fails the test, and the
    /// song's page is never opened. Real lrclib.net and reccobeats.com.
    func testTheNextLineupsSongIsTimedWithoutBeingOpened() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Ahead", switchOn: true, route: false, extra: ["-plRoute", "sunday", "-plImportLineup", "-plTimingReadout"])
        let readout = app.otherElements["chord-timing-readout"]
        XCTAssertTrue(readout.waitForExistence(timeout: 20), "the debug readout is missing")
        let timed = NSPredicate(format: "label CONTAINS 'cho-praiseyouanywhereahead=timed'")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: timed, object: readout)], timeout: 60)
        print("TIMING-READOUT:", readout.label)
        XCTAssertEqual(result, .completed, "the lineup's song was not timed ahead: \(readout.label)")
        XCTAssertFalse(app.buttons["song-edit"].exists, "the lineup's song was opened")
    }

    /// Waits until the debug readout's label satisfies `predicate`, and returns the label (what it said last when the wait ran out).
    private func waitForReadout(_ app: XCUIApplication, timeout: TimeInterval = 60, _ predicate: @escaping (String) -> Bool) -> (String, Bool) {
        let readout = app.otherElements["chord-timing-readout"]
        guard readout.waitForExistence(timeout: 20) else { return ("", false) }
        let met = NSPredicate { _, _ in predicate(readout.label) }
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: met, object: nil)], timeout: timeout)
        return (readout.label, result == .completed)
    }

    /// PLS-767 part 3, offline (scenario offline-uses-store): a launch that kept a song's timing, started again with both services failing as with no
    /// network, still has the song timed: the phone's own store answers and nothing is asked. Real lrclib.net and reccobeats.com on the first launch.
    func testASongTimedEarlierIsTimedFromThePhonesStoreWithNoNetwork() throws {
        let store = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        addTeardownBlock { try? FileManager.default.removeItem(at: store) }
        let lineup = ["-plRoute", "sunday", "-plImportLineup", "-plTimingReadout", "-plTimingStore", store.path]
        let first = try launch(tempo: 109, title: "Praise You Anywhere Offline", switchOn: true, route: false, extra: lineup)
        let (online, timedOnline) = waitForReadout(first) { $0.contains("cho-praiseyouanywhereoffline=timed") }
        XCTAssertTrue(timedOnline, "the song was not timed with the services reachable: \(online)")
        first.terminate()
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.path), "the phone kept nothing")
        let second = try launch(tempo: 109, title: "Praise You Anywhere Offline", switchOn: true, route: false, extra: lineup + ["-plTimingServices", "offline"])
        let (offline, timedOffline) = waitForReadout(second, timeout: 30) { $0.contains("cho-praiseyouanywhereoffline=timed") }
        print("TIMING-READOUT-OFFLINE:", offline)
        XCTAssertTrue(timedOffline, "the song was not timed from the phone's store with no network: \(offline)")
        XCTAssertFalse(second.buttons["song-edit"].exists, "the song was opened")
    }

    /// PLS-767 part 3 (scenario edit-times-again): a leader changes the team's chart in Edit chart and saves; the phone times the song again for the
    /// chart as it is now, which the readout shows as another chart and a timed answer. Real lrclib.net and reccobeats.com.
    func testAChartChangedAndSavedIsTimedAgain() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Edited", switchOn: true, extra: ["-plTimingReadout"])
        let (before, timed) = waitForReadout(app) { $0.contains("cho-praiseyouanywhereedited=timed") }
        XCTAssertTrue(timed, "the song was not timed when it showed: \(before)")
        let chartsBefore = before.components(separatedBy: "|charts:").last ?? ""
        openForEveryone(app)
        let chord = app.staticTexts["chord G♯m"].firstMatch
        XCTAssertTrue(chord.waitForExistence(timeout: 5), "no G♯m on the chart")
        chord.tap()
        XCTAssertTrue(app.buttons["Remove chord"].waitForExistence(timeout: 5), "the chord menu did not open")
        app.buttons["Remove chord"].tap()
        app.buttons["Save"].firstMatch.tap()
        XCTAssertEqual(app.staticTexts["edit-status"].label, "Saved as version 1")
        app.buttons["edit-done"].tap()
        let (after, timedAgain) = waitForReadout(app) { $0.contains("cho-praiseyouanywhereedited=timed") && !$0.hasSuffix(chartsBefore) }
        print("TIMING-READOUT-EDITED:", after)
        XCTAssertTrue(timedAgain, "the song was not timed again after its chart changed: \(after)")
    }

    /// PLS-767 part 1 (scenario tempo-failure-changes-nothing): with the tempo service failing, the song is still timed, at its own tempo, its light
    /// follows the recording, and Edit chart reports no far tempo and no change to the chart. Real lrclib.net; the tempo call fails by launch argument.
    func testAFailingTempoServiceStillTimesTheChartAndChangesNothing() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Tempoless", switchOn: true, extra: ["-plState", "spotify=demo", "-plTimingReadout", "-plTimingServices", "tempoFails"])
        let (label, timed) = waitForReadout(app) { $0.contains("cho-praiseyouanywheretempoless=timed") }
        XCTAssertTrue(timed, "the song was not timed with the tempo service failing: \(label)")
        let lit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 60), "no chord lit on a chart timed at its own tempo")
        shot(app, "tempo-failure-light")
        openForEveryone(app)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        XCTAssertFalse(app.staticTexts["far-tempo-message"].exists, "a far-tempo note shows with no tempo")
        shot(app, "tempo-failure-edit")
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

    /// PLS-706 part 5: on a chart whose chords all have beats, the recording that plays in Listen (the demo player, 74 s into it, moving on)
    /// lights the chord it is on with nothing switched on, and the strip's Chord light button puts the light out. The timed lyrics come from
    /// the real lrclib.net.
    func testTheLightFollowsTheRecordingThatPlaysInListen() throws {
        let app = try launch(tempo: 108, title: "Praise You Anywhere Follows", switchOn: true, timed: true, extra: ["-plState", "spotify=demo"])
        let lit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
        let appeared = lit.waitForExistence(timeout: 40)
        if !appeared { shot(app, "no-light") }
        XCTAssertTrue(appeared, "no chord lit while the recording played on a timed chart")
        let first = lit.label
        shot(app, "light-follows-recording")
        let moved = NSPredicate { _, _ in lit.exists && lit.label != first }
        wait(for: [expectation(for: moved, evaluatedWith: nil)], timeout: 40)
        let button = app.buttons["strip-light"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the strip has no Chord light button")
        XCTAssertEqual(button.label, "Chord light on")
        button.tap()
        XCTAssertTrue(lit.waitForNonExistence(timeout: 5), "a chord stayed lit after the light was switched off")
        XCTAssertEqual(app.buttons["strip-light"].label, "Chord light off")
        shot(app, "light-off")
    }

    /// PLS-767 part 3: a chart with no beats typed in and a recording picked in Listen times itself. The demo player plays 74 s into the recording,
    /// and the chord light follows it with nothing typed, saved or tapped: the phone looked up the timed lyrics and the recording's tempo when the song showed.
    func testASongWithNoBeatsTypedIsTimedByItselfAndItsLightFollowsTheRecording() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Itself", switchOn: true, extra: ["-plState", "spotify=demo"])
        let lit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
        let appeared = lit.waitForExistence(timeout: 60)
        if !appeared { shot(app, "no-light-itself") }
        XCTAssertTrue(appeared, "no chord lit while the recording played on a chart the phone should have timed by itself")
        shot(app, "light-follows-by-itself")
        XCTAssertFalse(app.buttons["time-from-recording"].exists, "Time chords is still offered")
    }

    /// PLS-767 parts 2 and 3: a chart 100 BPM against the recording's 108 is within a quarter of it, so it is timed at the recording's tempo (its
    /// light follows the recording) and no far-tempo note shows.
    func testAChartNearTheRecordingsTempoIsTimedByItselfAtTheRecordingsTempo() throws {
        let app = try launch(tempo: 100, title: "Praise You Anywhere Near", switchOn: true, extra: ["-plState", "spotify=demo"])
        let lit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
        XCTAssertTrue(lit.waitForExistence(timeout: 60), "a chart near the recording's tempo was not timed")
        openForEveryone(app)
        shot(app, "near-tempo")
        XCTAssertFalse(app.staticTexts["far-tempo-message"].exists, "a near chart shows the far-tempo note")
    }

    /// The captain's far_tempo answer (PLS-767): a chart 150 BPM against the recording's 108 is more than a quarter from 54, 108 and 216, so the
    /// song is left unlit and Edit chart tells a person who may change the chart both tempos.
    func testAChartFarFromTheRecordingsTempoStaysUnlitAndShowsBothTempos() throws {
        let app = try launch(tempo: 150, title: "Praise You Anywhere Far", switchOn: true, extra: ["-plState", "spotify=demo"])
        openForEveryone(app)
        let far = app.staticTexts["far-tempo-message"]
        XCTAssertTrue(far.waitForExistence(timeout: 60), "Edit chart does not say the chart's tempo is far from the recording's")
        shot(app, "far-tempo-standing")
        XCTAssertTrue(far.label.contains("150 BPM") && far.label.contains("about 108 BPM"), far.label)
        XCTAssertFalse(app.buttons["time-from-recording"].exists, "Time chords is still offered")
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        let lit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', playing now'")).firstMatch
        XCTAssertFalse(lit.exists, "a chord is lit on a chart that was not timed")
    }

    /// PLS-767: Edit chart has no Time chords button, with the switch on or off, as every phone times a song by itself. Needs no network.
    func testEditChartHasNoTimeChordsButton() throws {
        for on in [false, true] {
            let app = try launch(tempo: 109, title: "Praise You Anywhere Off \(on)", switchOn: on, live: false)
            openForEveryone(app)
            XCTAssertTrue(app.staticTexts["edit-status"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Edit as text"].exists, "Versions and Edit as text are gone with the switch \(on ? "on" : "off")")
            shot(app, "no-button-\(on ? "on" : "off")")
            XCTAssertFalse(app.buttons["time-from-recording"].exists, "the button shows with the switch \(on ? "on" : "off")")
            app.terminate()
        }
    }

    /// Intent (s7): a Spotify pick saved before picks kept their length is looked up with its length once Spotify is connected. The chart's tempo is
    /// far from the recording's, so the far-tempo note proves the phone found the recording's tempo; the run's caller reads the pick back from the
    /// app's defaults to see that it gained its length.
    /// Needs a person to sign in to Spotify in the Simulator (the first launch waits up to thirty minutes for it): run with TEST_RUNNER_PL_LIVE_SPOTIFY=1.
    func testASavedSpotifyPickWithoutALengthIsTimedWithSpotifyConnected() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["PL_LIVE_SPOTIFY"] != "1", "PL_LIVE_SPOTIFY is not set; this journey needs a Spotify sign-in typed by a person")
        let title = "Praise You Anywhere Spotify " + String((0..<6).map { _ in "abcdefghijklmnopqrstuvwxyz".randomElement()! })
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try chart(tempo: 150, title: title).write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let songID = "cho-" + title.lowercased().filter(\.isLetter)
        // The pick has no "duration", as a pick saved before lengths were kept.
        let pick = #"{"uri":"spotify:track:49eWQJW55W758DAqrGwVlg","title":"Praise You Anywhere","artist":"Brandon Lake"}"#
        let hex = Data(pick.utf8).map { String(format: "%02x", $0) }.joined()
        let base = ["-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-spotifyTrack." + songID, "<\(hex)>", "-plSwitchesOn", "chord-timing"]

        let first = XCUIApplication()
        first.launchArguments = base + ["-plRoute", "settings", "-plImport", file.path, "-plImportSave"]
        first.launch()
        let connect = first.buttons["spotify-connect"].exists ? first.buttons["spotify-connect"] : first.descendants(matching: .any)["spotify-connect"]
        if connect.waitForExistence(timeout: 20) { connect.tap() }
        Self.signIn(first)
        let signInSeconds: TimeInterval = ProcessInfo.processInfo.environment["PL_SPOTIFY_PASSWORD"] != nil ? 300 : 1800
        XCTAssertTrue(first.descendants(matching: .any)["spotify-connected"].waitForExistence(timeout: signInSeconds), "Spotify was not signed in within \(Int(signInSeconds)) seconds")
        first.terminate()

        let app = XCUIApplication()
        app.launchArguments = base + ["-plRoute", "song-" + songID]
        app.launch()
        openForEveryone(app)
        let far = app.staticTexts["far-tempo-message"]
        XCTAssertTrue(far.waitForExistence(timeout: 60), "the phone found no tempo for the recording")
        shot(app, "spotify-length")
        // The pick is under spotifyTrack.<song id> in the app's defaults.
        print("PL_S7_SONG_ID=\(songID)")
    }

    /// Answers the system's sign-in question. With PL_SPOTIFY_EMAIL and PL_SPOTIFY_PASSWORD set it signs in through "Continue with Facebook" itself;
    /// without them a person signs in.
    /// Each step photographs the page into PL_SHOTS_DIR as signin-<n>.png.
    private static func signIn(_ app: XCUIApplication) {
        let env = ProcessInfo.processInfo.environment
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let proceed = springboard.alerts.buttons["Continue"]
        if proceed.waitForExistence(timeout: 20) { proceed.tap() }
        let sheet = XCUIApplication(bundleIdentifier: "com.apple.SafariViewService")
        let dir = env["PL_SHOTS_DIR"]
        func photo(_ name: String) {
            guard let dir else { return }
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? sheet.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir + "/\(name).png"))
            try? sheet.debugDescription.write(toFile: dir + "/\(name).txt", atomically: true, encoding: .utf8)
        }
        guard let email = env["PL_SPOTIFY_EMAIL"], let password = env["PL_SPOTIFY_PASSWORD"] else { return }
        let facebook = sheet.links["Continue with Facebook"]
        guard facebook.waitForExistence(timeout: 30) else { photo("signin-1-no-facebook"); return }
        facebook.tap()
        let emailField = sheet.textFields.firstMatch
        guard emailField.waitForExistence(timeout: 30) else { photo("signin-2-no-email-field"); return }
        photo("signin-2-facebook")
        emailField.tap(); emailField.typeText(email)
        let passwordField = sheet.secureTextFields.firstMatch
        guard passwordField.waitForExistence(timeout: 10) else { photo("signin-3-no-password-field"); return }
        // Pasted, not typed: XCTest writes typeText's text into its log, and a password must not reach a log.
        UIPasteboard.general.string = password
        passwordField.tap()
        passwordField.press(forDuration: 1.2)
        let paste = sheet.menuItems["Paste"]
        guard paste.waitForExistence(timeout: 5) else {
            UIPasteboard.general.string = ""
            photo("signin-4-no-paste")
            XCTFail("the Paste item did not appear on the password field")
            return
        }
        paste.tap()
        let allowPaste = springboard.alerts.buttons["Allow Paste"]
        if allowPaste.waitForExistence(timeout: 3) { allowPaste.tap() }
        UIPasteboard.general.string = ""
        let logIn = sheet.buttons["Log in"]
        if logIn.waitForExistence(timeout: 5) { logIn.tap() }
        // Facebook and Spotify may each ask to continue or agree; tap what they offer until the app shows it is connected.
        let offers = ["Continue as", "Continue", "Agree", "Allow", "Accept", "Log in"]
        for round in 0..<30 {
            if app.descendants(matching: .any)["spotify-connected"].exists { return }
            sleep(5)
            if round % 3 == 0 { photo("signin-4-round-\(round)") }
            for offer in offers {
                let button = sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", offer)).firstMatch
                if button.exists && button.isHittable { button.tap(); break }
            }
        }
    }
}
