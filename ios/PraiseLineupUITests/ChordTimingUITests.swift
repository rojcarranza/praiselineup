import XCTest

/// Intent (PLS-706 part 2): time each chord from the Listen recording's timed lyrics, behind the `chord-timing` switch, saving to the team's
/// chart only through Edit chart's For everyone and Save. Drives an imported chart of a real song against the real lrclib.net, so the tests that
/// reach it run on request: set TEST_RUNNER_PL_LIVE_LRCLIB=1 and nothing else (the recording pick of each chart is passed as a launch argument).
/// A skip is not a pass. The switch-off test needs no network and runs in every UI run.
final class ChordTimingUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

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

    /// A hymn with an intro row, that starts its verses 4 bars in; `chorusFirst` writes the chorus before the verse the recording sings first,
    /// `verseTwo` writes the second verse after the chorus, and `order` is a play order already saved in the chart.
    private func hymn(tempo: Int, title: String, chorusFirst: Bool = false, verseTwo: Bool = false, order: String? = nil) -> String {
        let verse = """
        {start_of_verse: Verse 1}
        [D]Great is Thy faith[G]fulness, O God my [D]Father
        There is no [A]shadow of turning with [D]Thee
        [D]Thou changest not, Thy [G]compassions they [A]fail not
        [D]As Thou hast been [A]Thou for[D]ever will be
        {end_of_verse}
        """
        let secondVerse = """
        {start_of_verse: Verse 2}
        [D]Pardon for sin and a [G]peace that en[D]dureth
        [D]Thine own dear [A]presence to cheer and to [D]guide
        [D]Strength for today and [G]bright hope for to[A]morrow
        [G]Blessings all mine, with ten thousand [D]beside
        {end_of_verse}
        """
        let chorus = """
        {start_of_chorus: Chorus}
        [G]Great is Thy faithfulness
        [D]Great is Thy faithfulness
        [A]Morning by morning new [D]mercies I see
        [G]All I have needed Thy [D]hand hath pro[A]vided
        [G]Great is Thy faith[D]fulness, Lord, un[A]to [D]me
        {end_of_chorus}
        """
        return """
        {title: \(title)}
        {key: D}
        {time: 4/4}
        {tempo: \(tempo)}
        \(order.map { "{x_order: \($0)}\n" } ?? ""){start_of_verse: Intro}
        | [D] | [G] |
        {end_of_verse}

        """ + ((chorusFirst ? [chorus, verse] : [verse, chorus]) + (verseTwo ? [secondVerse] : [])).joined(separator: "\n")
    }

    /// `recording` is the pick written into the app's defaults for this chart (a Spotify pick saved with a length); `live` marks a test that
    /// reaches lrclib.net.
    private func launch(tempo: Int, title: String, recording: (title: String, artist: String, seconds: Int) = ("Praise You Anywhere", "Brandon Lake", 216),
                        switchOn: Bool, live: Bool = true, timed: Bool = false, hymn isHymn: Bool = false, chorusFirst: Bool = false, verseTwo: Bool = false, order: String? = nil,
                        extra: [String] = []) throws -> XCUIApplication {
        if live { try XCTSkipIf(ProcessInfo.processInfo.environment["PL_LIVE_LRCLIB"] != "1", "PL_LIVE_LRCLIB is not set; this journey reaches lrclib.net and only runs on request") }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try (timed ? timedChart(title: title) : isHymn ? hymn(tempo: tempo, title: title, chorusFirst: chorusFirst, verseTwo: verseTwo, order: order) : chart(tempo: tempo, title: title)).write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let songID = "cho-" + title.lowercased().filter(\.isLetter)
        let pick = #"{"uri":"spotify:track:placeholder","title":"\#(recording.title)","artist":"\#(recording.artist)","duration":\#(recording.seconds)}"#
        // A launch argument's value is read as a property list, where <hex> is data: the app finds the pick as it finds one saved from Listen.
        let hex = Data(pick.utf8).map { String(format: "%02x", $0) }.joined()
        let app = XCUIApplication()
        // Each launch starts from an empty store: one left by an earlier run keeps a chart this test timed and saved, with its typed beats, so the
        // song would time nothing, and one left by another suite can make this person a member, who is not offered For everyone.
        app.launchArguments = ["-plRoute", "song-" + songID, "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-spotifyTrack." + songID, "<\(hex)>",
                               "-plImport", file.path, "-plImportSave"] + (switchOn ? ["-plSwitchesOn", "chord-timing"] : []) + extra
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
        XCTAssertTrue(time.waitForExistence(timeout: 5), "Edit chart has no Time chords")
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
        // Time again on the chart just saved: every chord has beats, and the message does not blame the recording or the tempo.
        app.buttons["song-edit"].tap()
        app.buttons["For everyone"].tap()
        app.buttons["time-from-recording"].tap()
        let again = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(again.waitForExistence(timeout: 30), "no answer to the second press")
        shot(app, "timed-again")
        XCTAssertTrue(again.label.contains("already has beats"), again.label)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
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

    /// Intent (PLS-706 part 3): the recording's play order is written into the chart as a line other apps skip, and the chart's look does not change.
    /// The hymn's recording starts its first verse 4 bars in, so the intro row is played twice: Time chords adds the order as one step with the
    /// beats, and Save keeps it in the team's chart. (The recording sings the chorus again after a second verse, which this chart does not hold:
    /// the next test writes that verse.)
    func testARecordingsIntroIsPlayedTwiceWithoutChangingTheChartsLook() throws {
        let app = try launch(tempo: 118, title: "Great Is Thy Faithfulness Order", recording: ("Great Is Thy Faithfulness", "Steven Curtis Chapman", 168), switchOn: true, hymn: true)
        openForEveryone(app)
        let repeats = app.descendants(matching: .any).matching(identifier: "chart-repeat")
        XCTAssertEqual(repeats.count, 0, "the chart starts with no again line")
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "order-timed")
        XCTAssertTrue(message.label.contains("repeats: 1"), "the play order was not written: \(message.label)")
        XCTAssertEqual(repeats.count, 0, "the play order drew an again line into the chart")
        app.buttons["edit-done"].tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Done did not offer Save")
        save.tap()
        XCTAssertTrue(app.buttons["song-edit"].waitForExistence(timeout: 10), "Save did not close Edit chart")
        shot(app, "order-saved")
        XCTAssertEqual(repeats.count, 0, "the saved chart shows an again line")
        // The saved chart text holds the order line, so the click and the band play the intro twice.
        app.buttons["song-edit"].tap()
        app.buttons["Edit as text"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Edit as text did not open")
        let text = editor.value as? String ?? ""
        XCTAssertTrue(text.contains("{x_order: Intro; Intro; "), "the saved chart has no play order: \(text.prefix(300))")
    }

    /// PLS-776: the hymn's chart with its second verse written after the chorus. The recording sings that verse a half bar off the bar grid of the
    /// first verse and the chorus, and Time chords times the chart all the same, writing the recording's order: Intro twice, the verse, the chorus,
    /// Verse 2 and the chorus again. Save keeps the order in the team's chart.
    func testAChartWithTheSecondVerseIsTimedInTheRecordingsOrder() throws {
        let app = try launch(tempo: 118, title: "Great Is Thy Faithfulness Second Verse", recording: ("Great Is Thy Faithfulness", "Steven Curtis Chapman", 168),
                             switchOn: true, hymn: true, verseTwo: true)
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "second-verse-timed")
        XCTAssertTrue(message.label.contains("repeats: 2"), "the chart was not timed with the intro and the chorus played again: \(message.label)")
        app.buttons["edit-done"].tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Done did not offer Save")
        save.tap()
        XCTAssertTrue(app.buttons["song-edit"].waitForExistence(timeout: 10), "Save did not close Edit chart")
        app.buttons["song-edit"].tap()
        app.buttons["Edit as text"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Edit as text did not open")
        let text = editor.value as? String ?? ""
        shot(app, "second-verse-text")
        XCTAssertTrue(text.contains("{x_order: Intro; Intro; Verse 1; Chorus; Verse 2; Chorus}"), "the saved chart does not play the recording's order: \(text.prefix(300))")
    }

    /// PLS-775: the hymn's chart writes the chorus before the verse the recording sings first. Time chords writes the recording's order with the
    /// beats, Intro twice, then the verse, then the chorus, so the click and the band play the verse first, and the chart is still drawn chorus first.
    func testAChartWrittenInAnotherOrderIsPlayedInTheRecordingsOrder() throws {
        let app = try launch(tempo: 118, title: "Great Is Thy Faithfulness Chorus First", recording: ("Great Is Thy Faithfulness", "Steven Curtis Chapman", 168),
                             switchOn: true, hymn: true, chorusFirst: true)
        openForEveryone(app)
        let names = app.descendants(matching: .any).matching(identifier: "chart-section-name")
        XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 10), "the chart shows no section names")
        shot(app, "reorder-before")
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "reorder-timed")
        XCTAssertTrue(message.label.contains("added its play order"), "the play order was not written: \(message.label)")
        XCTAssertEqual(names.allElementsBoundByIndex.map(\.label), ["Intro", "Chorus", "Verse 1"], "the chart is drawn as it is written")
        app.buttons["edit-done"].tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Done did not offer Save")
        save.tap()
        XCTAssertTrue(app.buttons["song-edit"].waitForExistence(timeout: 10), "Save did not close Edit chart")
        shot(app, "reorder-saved")
        XCTAssertEqual(names.allElementsBoundByIndex.map(\.label), ["Intro", "Chorus", "Verse 1"], "the saved chart is drawn as it is written")
        app.buttons["song-edit"].tap()
        app.buttons["Edit as text"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Edit as text did not open")
        let text = editor.value as? String ?? ""
        shot(app, "reorder-text")
        XCTAssertTrue(text.contains("{x_order: Intro; Intro; Verse 1; Chorus}"), "the saved chart does not play the recording's order: \(text.prefix(300))")
    }

    /// PLS-779: the chorus-first hymn's saved play order `Verse 1; Chorus` leaves out the intro row added after it was written, so the click plays the
    /// chart as written. Time chords reads the recording's order again and writes it over the old line: Intro twice, then the verse, then the chorus.
    func testAPlayOrderTheChartNoLongerFitsIsReplacedByTheRecordings() throws {
        let app = try launch(tempo: 118, title: "Great Is Thy Faithfulness Stale Order", recording: ("Great Is Thy Faithfulness", "Steven Curtis Chapman", 168),
                             switchOn: true, hymn: true, chorusFirst: true, order: "Verse 1; Chorus")
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "stale-order-timed")
        XCTAssertTrue(message.label.contains("added its play order"), "the recording's play order was not written: \(message.label)")
        app.buttons["edit-done"].tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Done did not offer Save")
        save.tap()
        XCTAssertTrue(app.buttons["song-edit"].waitForExistence(timeout: 10), "Save did not close Edit chart")
        app.buttons["song-edit"].tap()
        app.buttons["Edit as text"].tap()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Edit as text did not open")
        let text = editor.value as? String ?? ""
        shot(app, "stale-order-text")
        XCTAssertTrue(text.contains("{x_order: Intro; Intro; Verse 1; Chorus}"), "the saved chart does not play the recording's order: \(text.prefix(300))")
        XCTAssertFalse(text.contains("{x_order: Verse 1; Chorus}"), "the old order is still in the chart")
    }

    /// PLS-767 part 2: a chart 100 BPM against the recording's 108 (the tempo ReccoBeats gives it) is within a quarter of it, so it is timed at the
    /// recording's tempo, not refused, and no far-tempo note shows.
    func testAChartNearTheRecordingsTempoIsTimedAtTheRecordingsTempo() throws {
        let app = try launch(tempo: 100, title: "Praise You Anywhere Near", switchOn: true)
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "near-tempo")
        XCTAssertTrue(message.label.contains("Check them"), "the chart was not timed at the recording's tempo: \(message.label)")
        XCTAssertNotEqual(app.staticTexts["edit-status"].label, "No changes")
        XCTAssertFalse(app.staticTexts["far-tempo-message"].exists, "a near chart shows the far-tempo note")
    }

    /// PLS-767 part 2: a chart 150 BPM against the recording's 108 is more than a quarter from 54, 108 and 216, so Edit chart shows both tempos
    /// before anything is tapped, Time chords leaves the chart untimed with the same two tempos, and the standing note comes back once the answer clears.
    func testAChartFarFromTheRecordingsTempoShowsBothTempos() throws {
        let app = try launch(tempo: 150, title: "Praise You Anywhere Far", switchOn: true)
        openForEveryone(app)
        let far = app.staticTexts["far-tempo-message"]
        XCTAssertTrue(far.waitForExistence(timeout: 30), "Edit chart does not say the chart's tempo is far from the recording's")
        shot(app, "far-tempo-standing")
        XCTAssertTrue(far.label.contains("150 BPM") && far.label.contains("about 108 BPM"), far.label)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "far-tempo")
        XCTAssertTrue(message.label.contains("150 BPM") && message.label.contains("about 108 BPM"), message.label)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: message)
        wait(for: [gone], timeout: 14)
        XCTAssertTrue(app.buttons["time-from-recording"].isEnabled, "Time chords is not offered again after the answer cleared")
        XCTAssertTrue(far.waitForExistence(timeout: 5), "the standing far-tempo note did not come back after the answer cleared")
        shot(app, "far-tempo-cleared")
    }

    func testTheButtonIsAbsentWhileTheSwitchIsOff() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Off", switchOn: false, live: false)
        openForEveryone(app)
        XCTAssertTrue(app.staticTexts["edit-status"].waitForExistence(timeout: 5))
        shot(app, "switch-off")
        XCTAssertFalse(app.buttons["time-from-recording"].exists, "the button shows with the switch off")
    }

    /// At the largest text size the three buttons do not fit on one row, so Time chords falls to a row of its own with its whole title,
    /// inside the screen, and every button stays on the screen and can be tapped. There they sit under the help text and scroll with the
    /// chart, so the page is first moved until Time chords, the lowest, stands above the bar. Needs no network and runs in every UI run.
    func testAtTheLargestTextSizeTimeChordsKeepsItsWholeTitleOnScreen() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Large", switchOn: true, live: false,
                             extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openForEveryone(app)
        let time = app.buttons["time-from-recording"]
        XCTAssertTrue(time.waitForExistence(timeout: 5), "Edit chart has no Time chords")
        app.revealAboveTheBar(time)
        shot(app, "largest-text")
        let screen = app.windows.firstMatch.frame
        for button in [time, app.buttons["Versions"], app.buttons["Edit as text"]] {
            XCTAssertTrue(button.isHittable, "\(button.label) cannot be tapped")
            XCTAssertTrue(screen.contains(button.frame), "\(button.label) runs off the screen: \(button.frame)")
        }
        XCTAssertEqual(time.label, "Time chords")
        XCTAssertGreaterThan(time.frame.minY, app.buttons["Versions"].frame.maxY - 1, "Time chords did not fall to a row of its own")
    }

    func testASongTheServiceHasNoTimedLyricsForSaysSoAndKeepsTheChart() throws {
        let app = try launch(tempo: 109, title: "Praise You Anywhere Nothing", recording: ("Zzqx Unsung Hymn", "Nobody", 200), switchOn: true)
        openForEveryone(app)
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "no-lyrics")
        XCTAssertTrue(message.label.contains("No timed lyrics were found"), message.label)
        XCTAssertEqual(app.staticTexts["edit-status"].label, "No changes")
    }

    /// Intent (s7): a Spotify pick saved before picks kept their length is timed once Spotify is connected. It asserts only the timed message;
    /// the run's caller reads the pick back from the app's defaults to see that it gained its length.
    /// Needs a person to sign in to Spotify in the Simulator (the first launch waits up to thirty minutes for it): run with TEST_RUNNER_PL_LIVE_SPOTIFY=1.
    func testASavedSpotifyPickWithoutALengthIsTimedWithSpotifyConnected() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["PL_LIVE_SPOTIFY"] != "1", "PL_LIVE_SPOTIFY is not set; this journey needs a Spotify sign-in typed by a person")
        let title = "Praise You Anywhere Spotify " + String((0..<6).map { _ in "abcdefghijklmnopqrstuvwxyz".randomElement()! })
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).cho")
        try chart(tempo: 109, title: title).write(to: file, atomically: true, encoding: .utf8)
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
        app.buttons["time-from-recording"].tap()
        let message = app.staticTexts["time-from-recording-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30), "no answer from the recording lookup")
        shot(app, "spotify-length")
        XCTAssertTrue(message.label.contains("Check them"), "the chart was not timed: \(message.label)")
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
