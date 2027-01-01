// stage mode (offline opening time, taps never leave, hold exits, arrow keys, the Pad button off until tapped, naming
// the key the header shows on every lineup song and off after a second tap or leaving stage mode, the locked drummer
// panel, a drummer reaching every button on an iPhone at the largest text size, upright and on its side, and the
// whole page on its side at the ordinary text sizes, a singer reaching the whole chart there by finger, tap and
// pedal, the chart above the footer with the song's details whole at every accessibility text size, a drummer's title
// whole there however long, upright and on its side, the page filling the screen's width in each part from the
// smallest text size to the largest, and a set a link starts over an open sheet: a form, which is back after it, and a
// page's own, which closes)

import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "with networking off, every lineup song opens in stage mode in under
/// 1 second", "a tap never leaves stage mode; holding Hold to exit for about a second does", "arrow and page keys, which
/// Bluetooth pedals send, move through the lineup", and the drummer's tempo panel is locked on stage (design StageScreen).
/// Drives the real stage mode of the sample lineup (Holy, Holy, Holy first, Amazing Grace last).
final class StageModeUITests: UITestCase {
    private static let titles = ["Holy, Holy, Holy", "Come Thou Fount", "Be Thou My Vision", "It Is Well with My Soul", "Amazing Grace"]

    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", extra: [String] = []) -> XCUIApplication {
        var arguments: [String] =
            ["-plRoute", route, "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + extra
        if !state.isEmpty { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
        return app
    }

    /// The stage header's overline, which the overline style uppercases.
    private func position(_ app: XCUIApplication, _ k: Int) -> XCUIElement { app.staticTexts["SONG \(k) OF 5"] }

    /// The app measures each song from the tap or key that asked for it to its chart being fitted, and with `-plTiming 1`
    /// reports it as the position's value ("123 ms"); the test harness's own latency never counts.
    private func assertOpened(_ app: XCUIApplication, song k: Int) {
        let value = position(app, k).value as? String ?? ""
        let millis = Int(value.split(separator: " ").first ?? "")
        XCTAssertNotNil(millis, "song \(k) reported no opening time (\(value))")
        XCTAssertLessThan(millis ?? .max, 1000, "song \(k) took \(value) to open")
        print("STAGE-OPEN song \(k) \(value)")
    }

    func testEveryLineupSongOpensOfflineInUnderASecond() {
        let app = launch(route: "sunday", state: "offline=1", extra: ["-plTiming", "1"])
        XCTAssertTrue(app.staticTexts["Offline"].appears(within: 10), "the offline banner did not show")
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.appears(within: 10))
        start.tap()
        XCTAssertTrue(position(app, 1).appears(within: 5), "stage mode did not open")
        assertOpened(app, song: 1)
        XCTAssertTrue(app.staticTexts[Self.titles[0]].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Offline ready"].firstMatch.exists)
        let next = app.buttons["stage-next"]
        for k in 2...5 {
            // A song over one page takes a tap per page first.
            var taps = 0
            repeat {
                next.tap()
                taps += 1
            } while !position(app, k).appears(within: 1) && taps < 4
            XCTAssertTrue(position(app, k).exists, "song \(k) did not open after \(taps) taps")
            assertOpened(app, song: k)
            XCTAssertTrue(app.staticTexts[Self.titles[k - 1]].firstMatch.exists, "song \(k) did not show its title")
        }
        app.terminate()
    }

    func testATapNeverLeavesStageModeAndAHoldDoes() {
        let app = launch(route: "stage")
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
        XCTAssertTrue(position(app, 1).exists)
        app.buttons["stage-next"].tap()
        app.buttons["stage-previous"].tap()
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Stage note'")).firstMatch.tap()
        app.staticTexts["Offline ready"].firstMatch.tap()
        hold.tap()
        hold.press(forDuration: 0.3)
        XCTAssertTrue(hold.exists, "a tap or a short press left stage mode")
        for _ in 0..<12 { app.buttons["stage-next"].tap() }
        XCTAssertTrue(position(app, 5).appears(within: 5), "twelve taps did not reach the last song")
        app.buttons["stage-next"].tap()
        XCTAssertTrue(hold.exists, "a tap past the last song left stage mode")
        XCTAssertTrue(position(app, 5).exists)
        for _ in 0..<12 { app.buttons["stage-previous"].tap() }
        XCTAssertTrue(position(app, 1).appears(within: 5))
        XCTAssertTrue(hold.exists, "a tap before the first song left stage mode")

        hold.press(forDuration: 1.3)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 5), "holding Hold to exit did not leave stage mode")
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 5), "This Sunday did not come back")
        app.terminate()
    }

    /// Intent (PLS-585 part 2): Auto takes two columns on stage too, and stage keeps a song set to 1 or 2 columns. Holy, Holy, Holy's section
    /// names stand at the head of their columns, so the places they start at count the columns the page draws.
    func testStageDrawsTwoColumnsOnAutoAndFollowsASongSetToOneOrTwo() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad's Auto takes three columns on stage")
        for (state, columns) in [("offline=1", 2), ("offline=1,columns=2", 2), ("offline=1,columns=1", 1)] {
            let app = launch(route: "stage", state: state)
            XCTAssertTrue(position(app, 1).appears(within: 10), "stage mode did not open for \(state)")
            XCTAssertTrue(app.staticTexts.matching(identifier: "chart-section-name").firstMatch.appears(within: 5))
            let starts = Set(app.staticTexts.matching(identifier: "chart-section-name").allElementsBoundByIndex.map { Int($0.frame.minX.rounded()) })
            XCTAssertEqual(starts.count, columns, "stage drew \(starts.count) columns for \(state), at \(starts.sorted())")
            app.terminate()
        }
    }

    /// PLS-400, Stage run: a request for stage mode with no songs to play (a widget, Siri, Stage Focus) never opens a page with no way out.
    func testARequestWithNoSongsDoesNotOpenStageMode() {
        let app = launch(route: "stage", state: "justMe=1")
        XCTAssertTrue(
            app.tabBars.firstMatch.appears(within: 10) || app.buttons["Start stage mode"].appears(within: 10)
                || app.staticTexts["Practice"].appears(within: 10),
            "the app did not open")
        XCTAssertFalse(app.otherElements["stage-mode"].appears(within: 3), "stage mode opened with no songs to play")
        XCTAssertFalse(app.buttons["Hold to exit"].exists, "a page with no songs opened stage mode")
        XCTAssertTrue(app.staticTexts["No setlist yet"].exists, "the Practice page says there is no setlist yet")
    }

    /// Intent (issue #1689, and Change 24's stage-cover-hidden): a set a link, a widget or Siri starts over an open sheet shows, and the sheet,
    /// one that holds work, is back after the set.
    func testASetStartedOverAnOpenSheetShows() throws {
        let app = launch(route: "schedule")
        let edit = app.buttons["Edit Sunday 1 November"].firstMatch
        XCTAssertTrue(edit.appears(within: 10), "the Schedule did not open")
        edit.tap()
        let save = app.buttons["Save and notify team"]
        XCTAssertTrue(save.appears(within: 5), "the assign sheet did not open")
        try openStageModesLink()
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 15), "the link did not open stage mode over the sheet")
        XCTAssertTrue(hold.isHittable, "the sheet is over the set")
        hold.press(forDuration: 1.3)
        XCTAssertTrue(save.appears(within: 10), "the assign sheet did not come back after the set")
    }

    /// Intent (issue #1689): the same over a sheet a page opened over itself, which closes for the set. On an iPad it stayed up instead, and the
    /// set played with nothing shown.
    func testASetStartedOverAPagesOwnSheetShows() throws {
        let app = launch(route: "song-grace", state: "sheet=key")
        let close = app.buttons["Close"]
        XCTAssertTrue(close.appears(within: 10), "the Key sheet did not open")
        try openStageModesLink()
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 15), "the link did not open stage mode over the page's own sheet")
        XCTAssertTrue(hold.isHittable, "the sheet is over the set")
        hold.press(forDuration: 1.3)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 10), "the set did not close")
        XCTAssertFalse(close.exists, "the sheet the set closed is in the way after it")
    }

    /// Captain's ask: play only the first part of a song, then go straight to the next without paging through the rest.
    func testNextLabelOpensTheNextSongFromTheFirstPage() {
        let app = launch(route: "stage")
        XCTAssertTrue(app.buttons["Hold to exit"].appears(within: 10), "stage mode did not open")
        XCTAssertTrue(position(app, 1).exists)
        let next = app.buttons["stage-next-song"]
        XCTAssertTrue(next.exists, "the Next label is not a button")
        XCTAssertTrue(next.label.contains(Self.titles[1]))
        next.tap()
        XCTAssertTrue(position(app, 2).appears(within: 5), "one tap did not open song 2")
        XCTAssertTrue(app.buttons["Hold to exit"].exists)
        app.terminate()
    }

    /// Captain's pick (PLS-329): "A soft pad, made on the device, follows each setlist song's key and fades across on a song change." The
    /// pad waits for a tap, plays in the key the stage's header shows, follows that key song by song through the lineup, and a second
    /// tap or leaving stage mode turns it off. PadTests reads the sound itself and the fade across.
    func testPadFollowsEachSongsKeyThroughTheLineup() {
        let app = launch(route: "stage")
        defer { app.terminate() }
        // Only the stage's own controls count: on the iPad the song page stays under the cover.
        var stage = app.descendants(matching: .any)["stage-mode"]
        var pad = stage.buttons["stage-pad"]
        XCTAssertTrue(pad.appears(within: 10), "stage mode has no Pad button")
        XCTAssertEqual(pad.value as? String, "Off", "the pad started by itself")
        pad.tap()
        var keys: [String] = []
        for k in 1...Self.titles.count {
            XCTAssertTrue(position(app, k).appears(within: 5), "song \(k) did not open")
            let key = shownKey(stage)
            keys.append(key)
            XCTAssertTrue(reads(pad, "Playing in \(key)"), "on song \(k), in \(key), the pad reads \(pad.value ?? "nothing")")
            if k < Self.titles.count { stage.buttons["stage-next-song"].tap() }
        }
        XCTAssertGreaterThan(Set(keys).count, 1, "every lineup song is in one key, so the pad never had to follow: \(keys)")
        pad.tap()
        XCTAssertTrue(reads(pad, "Off"), "a second tap did not turn the pad off")
        pad.tap()
        XCTAssertTrue(reads(pad, "Playing in \(keys[keys.count - 1])"), "a third tap did not turn it on again")

        let hold = app.buttons["Hold to exit"]
        hold.press(forDuration: 1.3)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 5), "holding Hold to exit did not leave stage mode")
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.appears(within: 5), "This Sunday did not come back")
        start.tap()
        stage = app.descendants(matching: .any)["stage-mode"]
        pad = stage.buttons["stage-pad"]
        XCTAssertTrue(pad.appears(within: 10), "stage mode did not open again")
        XCTAssertTrue(reads(pad, "Off"), "the pad played on after stage mode ended")
    }

    /// Spotify's Developer Policy III.7 (binding existing apps from January 7, 2027): a Spotify recording never sounds mixed with the app's own
    /// audio. The pad lets other apps play along, so on stage the pad starting pauses the recording that plays, and the recording starting
    /// again fades the pad out. Amazing Grace, the sample lineup's fifth song, plays the demo recording.
    func testThePadPausesTheRecordingAndTheRecordingFadesThePad() {
        let app = launch(route: "stage", state: "stageSong=5,spotify=demo")
        defer { app.terminate() }
        let stage = app.descendants(matching: .any)["stage-mode"]
        let pad = stage.buttons["stage-pad"]
        let play = stage.buttons["stage-play"]
        XCTAssertTrue(play.appears(within: 10), "stage mode has no recording control")
        // On an iPad the launch also shows This Sunday's first song under stage mode, which pauses the demo recording as any other song's page
        // does; Play starts it again, as a person would.
        if play.label == "Play recording" { play.tap() }
        let sounding = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pause recording'"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [sounding], timeout: 5), .completed, "the demo recording is not playing: \(play.label)")
        XCTAssertTrue(reads(pad, "Off"), "the pad started by itself")
        pad.tap()
        XCTAssertTrue(reads(pad, "Playing in \(shownKey(stage))"), "the pad did not start: \(pad.value ?? "nothing")")
        let paused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Play recording'"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 5), .completed, "the recording played on under the pad: \(play.label)")
        play.tap()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pause recording'"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 5), .completed, "Play did not start the recording again: \(play.label)")
        XCTAssertTrue(reads(pad, "Off"), "the pad played on under the recording")
    }

    /// The key in the stage header, as its label reads: "Key D, 4/4, 92 beats per minute".
    private func shownKey(_ stage: XCUIElement) -> String {
        let header = stage.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Key '")).firstMatch
        XCTAssertTrue(header.appears(within: 5), "the stage header names no key")
        return String(header.label.dropFirst(4).prefix { $0 != "," })
    }

    private func reads(_ element: XCUIElement, _ value: String) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    /// The iPhone Duo's simulator runtimes, iOS 27.1 and its own iOS 27.2, deliver no typeKey press to the app at all: the stage's key catcher,
    /// first responder in the key window, never sees a press, and a key typed into a text field lands nowhere while typeText
    /// still does. The keys are driven on the other runtimes (the iPhone 18 Pro and the iPad); every key's mapping is in
    /// StageSessionTests either way.
    private func skipWhereNoKeyArrives() throws {
        let simulator = ProcessInfo.processInfo.environment
        try XCTSkipIf(
            simulator["SIMULATOR_RUNTIME_VERSION"] == "27.1" || simulator["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4",
            "the iPhone Duo's simulator runtimes deliver no key press from the harness to the app")
    }

    func testPedalKeysMoveThroughTheLineup() throws {
        try skipWhereNoKeyArrives()
        let app = launch(route: "stage")
        XCTAssertTrue(app.buttons["Hold to exit"].appears(within: 10), "stage mode did not open")
        XCTAssertTrue(position(app, 1).exists)
        func press(_ key: XCUIKeyboardKey, until k: Int) {
            app.press(key, until: "song \(k) shows") { self.position(app, k).appears(within: 3) }
        }
        // The simulator never receives a page key from the test harness (no press arrives in the app), so the page keys are covered
        // by StageSessionTests at the mapping; the arrows and space go through the real responder here.
        press(.rightArrow, until: 2)
        press(.downArrow, until: 3)
        press(.space, until: 4)
        press(.leftArrow, until: 3)
        press(.upArrow, until: 2)
        press(.leftArrow, until: 1)
        app.press(.escape, until: "stage mode is still open") { app.buttons["Hold to exit"].exists }
        app.terminate()
    }

    func testDrummerTempoPanelIsLockedUntilAdjustAndNeverChangesTheTeamTempo() {
        let app = launch(route: "stage", extra: ["-myPart", "Drums"])
        // Only the stage's own controls count: on the iPad the song page under the cover keeps its click bar, with its own Faster.
        let stage = app.otherElements["stage-mode"]
        XCTAssertTrue(stage.buttons["Hold to exit"].appears(within: 10), "stage mode did not open")
        let bpm = stage.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '92 beats per minute'")).firstMatch
        XCTAssertTrue(bpm.appears(within: 5), "the drummer's header did not show 92 bpm")
        XCTAssertTrue(stage.buttons["Adjust tempo"].exists)
        XCTAssertTrue(stage.buttons["Start click"].exists)
        XCTAssertFalse(stage.buttons["Faster"].exists, "the tempo can be changed while the panel is locked")
        XCTAssertFalse(stage.buttons["Tap tempo"].exists)
        stage.buttons["Adjust tempo"].tap()
        XCTAssertTrue(stage.buttons["Faster"].appears(within: 5), "Adjust did not unlock the panel")
        stage.buttons["Faster"].tap()
        XCTAssertTrue(
            stage.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH '93 beats per minute'")).firstMatch.appears(within: 5))
        stage.buttons["Done adjusting tempo"].tap()
        XCTAssertTrue(stage.buttons["Faster"].waitForNonExistence(timeout: 5), "Done did not lock the panel again")
        // Back on This Sunday the lineup still carries the team tempo.
        app.buttons["Hold to exit"].press(forDuration: 1.3)
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 5))
        XCTAssertTrue(app.descendants(matching: .any)["92 beats per minute"].firstMatch.appears(within: 5), "the team tempo changed")
        app.terminate()
    }

    /// PREB-53: with every word of the tempo panel whole, a drummer's page is taller than an iPhone's screen at the largest text size, and
    /// main already ran Hold to exit off the iPhone SE's. The page scrolls, so every button can be reached and the hold still leaves. PREB-60: on
    /// its side too, where the large iPhones count as wide and the page used to stay still, with Hold to exit and the title off the screen.
    func testDrummerReachesEveryButtonAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for the drummer's column beside the chart")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let app = launch(route: "stage", extra: ["-myPart", "Drums", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            defer { app.terminate() }
            let hold = app.buttons["Hold to exit"]
            XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
            XCTAssertGreaterThanOrEqual(hold.frame.minY, 0, "Hold to exit started off the screen")
            let drag = pageDrag(app)
            startAndStopTheClick(app, drag: drag)
            leave(app, drag: drag)
        }
    }

    /// PREB-63: "At the ordinary text sizes on a large iPhone on its side, a drummer in stage mode can see and reach Hold to exit, the song's position and the
    /// rest of the page." On main the page stood taller than the screen there at every one of those sizes, and the iPhone 18 Pro and the iPhone SE on their side
    /// left the chart no height at all. It runs at the smallest, the default and the largest size, on the song with the lineup's longest title and note.
    func testDrummerReachesTheWholePageOnItsSideAtTheOrdinaryTextSizes() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for all of the page at these sizes")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        for size in ["XS", "L", "XXXL"] {
            let app = launch(
                route: "stage", state: "stageSong=4", extra: ["-myPart", "Drums", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            defer { app.terminate() }
            let hold = app.buttons["Hold to exit"]
            XCTAssertTrue(hold.appears(within: 10), "\(size): stage mode did not open")
            try XCTSkipIf(app.frame.width < app.frame.height, "the iPhone Duo's app does not turn with it")
            XCTAssertGreaterThanOrEqual(hold.frame.minY, 0, "\(size): Hold to exit started off the screen")
            XCTAssertGreaterThanOrEqual(position(app, 4).frame.minY, 0, "\(size): the song's position started off the screen")
            XCTAssertLessThanOrEqual(position(app, 4).frame.maxY, app.frame.maxY, "\(size): the song's position started off the screen")
            let drag = pageDrag(app)
            startAndStopTheClick(app, drag: drag)
            let stage = app.descendants(matching: .any)["stage-mode"]
            let chart = stage.buttons["stage-next"]
            for _ in 0..<8 where chart.frame.maxY > app.frame.maxY { drag(-app.frame.height * 0.4) }
            XCTAssertLessThanOrEqual(chart.frame.maxY, app.frame.maxY, "\(size): the end of the chart stayed off the screen")
            // A finger on the chart moves the page, even as it drifts sideways, and only one going sideways moves on.
            let verse = stage.staticTexts["Verse 1"]
            XCTAssertTrue(verse.exists, "\(size): song 4 did not open at its first verse")
            let onChart = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: chart.frame.midX, dy: chart.frame.maxY - 60))
            let top = chart.frame.minY
            onChart.press(forDuration: 0.05, thenDragTo: onChart.withOffset(CGVector(dx: -60, dy: 100)), withVelocity: .slow, thenHoldForDuration: 0.2)
            XCTAssertGreaterThan(chart.frame.minY, top, "\(size): a drag on the chart did not move the page")
            XCTAssertTrue(verse.exists, "\(size): a drag up the page turned the chart's page")
            XCTAssertTrue(position(app, 4).exists, "\(size): a drag up the page moved to another song")
            // The drag moved the chart's end back down, so a swipe brings it in first (PLS-492 change 24), and the next one moves on.
            for _ in 0..<3 where verse.exists && position(app, 4).exists {
                onChart.press(forDuration: 0.05, thenDragTo: onChart.withOffset(CGVector(dx: -150, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
                _ = settles { !verse.exists || !self.position(app, 4).exists || chart.frame.maxY <= app.frame.maxY + 1 }
            }
            XCTAssertTrue(settles { !verse.exists || !self.position(app, 4).exists }, "\(size): a swipe did not move on")
            leave(app, drag: drag)
        }
    }

    /// PLS-492 change 24 (stage-forward-press): on the drummer's scrolling page a tap brings in the end of the chart, as the singer's does, before it
    /// turns the page or moves to the next song, and the next song opens at its top.
    func testDrummerTapBringsInTheEndOfTheChartBeforeItMovesOn() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for all of the page at these sizes")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch(route: "stage", state: "stageSong=4", extra: ["-myPart", "Drums"])
        defer { app.terminate() }
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
        try XCTSkipIf(app.frame.width < app.frame.height, "the iPhone Duo's app does not turn with it")
        let chart = app.descendants(matching: .any)["stage-mode"].buttons["stage-next"]
        XCTAssertGreaterThan(chart.frame.maxY, app.frame.maxY, "the chart's end started on the screen")
        let drag = pageDrag(app)
        for _ in 0..<8 where chart.frame.minY > app.frame.height - 60 { drag(-app.frame.height * 0.3) }
        XCTAssertGreaterThan(chart.frame.maxY, app.frame.maxY, "the chart's end came onto the screen by the drag")
        let tap = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: chart.frame.midX, dy: app.frame.height - 30))
        tap.tap()
        XCTAssertTrue(settles { chart.frame.maxY <= app.frame.maxY + 1 }, "a tap did not bring in the end of the chart; it ends at \(chart.frame.maxY)")
        XCTAssertTrue(position(app, 4).exists, "the tap moved on before the end of the chart was on the screen")
        var taps = 0
        while !position(app, 5).exists, taps < 20 {
            tap.tap()
            taps += 1
        }
        XCTAssertTrue(position(app, 5).appears(within: 5), "\(taps) taps did not reach the next song")
        XCTAssertTrue(settles { hold.frame.minY >= 0 }, "the next song did not open at the top of its page")
    }

    /// PREB-62: "On the iPhone Duo, stage mode's page fills the screen's width for every part at every text size." The strip its cover display keeps down the right edge
    /// left the page a fifth of the screen short on main, so the right margin was five times the left. Each part runs where the ordinary and the accessibility sizes,
    /// which lay the page out differently, start and end, and at the default size. An iPhone with no strip has the same margins either way.
    func testPageFillsTheScreensWidthForEveryPart() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "a drummer on an iPad has the panel beside the chart")
        func open(_ part: String, _ size: String) -> (XCUIApplication, XCUIElement, XCUIElement) {
            let app = launch(
                route: "stage", state: "stageSong=4", extra: ["-myPart", part, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            let stage = app.descendants(matching: .any)["stage-mode"]
            XCTAssertTrue(stage.buttons["stage-next"].appears(within: 10), "\(part) \(size): stage mode did not open")
            return (app, stage.buttons["stage-next"], stage.buttons["stage-previous"])
        }
        for part in ["Drums", "Chords", "Vocals"] {
            for size in ["XS", "L", "XXXL", "AccessibilityM", "AccessibilityXXXL"] {
                let (app, forward, back) = open(part, size)
                defer { app.terminate() }
                XCTAssertEqual(
                    app.frame.maxX - forward.frame.maxX, back.frame.minX - app.frame.minX, accuracy: 1,
                    "\(part) \(size): the page stops short of the right edge")
            }
        }
        // A tap where the strip was moves on, like any other on the right of the chart, to the next page or, where the song fits one page, the next song.
        let (app, forward, _) = open("Chords", "L")
        defer { app.terminate() }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.maxX - 30, dy: forward.frame.midY)).tap()
        XCTAssertTrue(settles { self.page(app, 2).exists || self.position(app, 5).exists }, "a tap by the right edge did not move on")
    }

    /// How far the top bar keeps from the right edge past its own margin: the iPhone Duo's strip, under its camera, and nothing on another iPhone (PREB-62).
    private func stripWidth() -> CGFloat {
        let app = launch(route: "stage", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"])
        defer { app.terminate() }
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
        return app.frame.maxX - app.staticTexts["Offline ready"].firstMatch.frame.maxX - hold.frame.minX
    }

    /// A slow drag of the page, which stops where it is let go, from the page's margin, beside the panel and the chart's tap zones. One from the right
    /// edge straight after another moved nothing, on the iPhone SE and the iPhone Duo.
    private func pageDrag(_ app: XCUIApplication) -> (CGFloat) -> Void {
        let margin = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.buttons["Hold to exit"].frame.minX - 8, dy: app.frame.height / 2))
        return { margin.press(forDuration: 0.05, thenDragTo: margin.withOffset(CGVector(dx: 0, dy: $0)), withVelocity: .slow, thenHoldForDuration: 0.2) }
    }

    /// Down the page to the panel's button, which starts the click and stops it. On a turned iPhone isHittable can read true for a button off the
    /// screen, so its frame says where it is. The song page behind stage mode has a Start click of its own on a wide iPhone.
    private func startAndStopTheClick(_ app: XCUIApplication, drag: (CGFloat) -> Void, line: UInt = #line) {
        let stage = app.descendants(matching: .any)["stage-mode"]
        let click = stage.buttons["Start click"]
        for _ in 0..<8 where click.frame.maxY > app.frame.maxY { drag(-app.frame.height * 0.4) }
        XCTAssertLessThanOrEqual(click.frame.maxY, app.frame.maxY, "Start click stayed off the screen", line: line)
        click.tap()
        XCTAssertTrue(stage.buttons["Stop click"].appears(within: 5), "the click did not start", line: line)
        stage.buttons["Stop click"].tap()
    }

    /// Back up the page to Hold to exit, whose hold leaves.
    private func leave(_ app: XCUIApplication, drag: (CGFloat) -> Void, line: UInt = #line) {
        let hold = app.buttons["Hold to exit"]
        for _ in 0..<8 where hold.frame.minY < 0 { drag(app.frame.height * 0.4) }
        XCTAssertGreaterThanOrEqual(hold.frame.minY, 0, "Hold to exit stayed off the screen", line: line)
        hold.press(forDuration: 1.3)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 5), "holding Hold to exit did not leave stage mode", line: line)
    }

    /// The page number in the footer of the page that scrolls.
    private func page(_ app: XCUIApplication, _ k: Int) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Page \(k) of ")).firstMatch
    }

    /// Waits for a place on a page that is still scrolling.
    private func settles(_ test: @escaping () -> Bool) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in test() }, object: nil)], timeout: 5) == .completed
    }

    /// PREB-59: at the largest text size a singer's song details can fill an iPhone's screen, so the page scrolls down to its chart. A finger on
    /// the chart moves the page, a tap brings in what is still below the screen before it turns the page, and the next song opens at its
    /// position, title and note. The hold still leaves.
    func testSingerReachesTheWholeChartAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for all of the page at this size")
        let strip = stripWidth()
        let app = launch(
            route: "stage", state: "stageSong=4",
            extra: ["-myPart", "Vocals", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
        XCTAssertTrue(hold.isHittable, "Hold to exit started off the screen")
        let top = hold.frame.minY
        let chart = app.buttons["stage-next"]
        let screen = app.frame
        // Low on the screen, right of the chart's middle: where the chart is, once it has come up from below.
        let low = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: screen.width * 0.7, dy: screen.height - 40))
        func drag(dx: CGFloat = 0, dy: CGFloat) {
            low.press(forDuration: 0.05, thenDragTo: low.withOffset(CGVector(dx: dx, dy: dy)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let opened = chart.frame.minY
        XCTAssertGreaterThan(opened, top, "the chart started at the top of the page")
        for _ in 0..<4 where chart.frame.minY > screen.height - 60 { drag(dy: -150) }
        drag(dy: -60)
        XCTAssertLessThan(chart.frame.minY, opened, "a drag did not move the page")
        // A finger going down the page that drifts sideways is no swipe.
        drag(dx: -60, dy: -100)
        XCTAssertTrue(page(app, 1).exists, "a drag turned the page")
        XCTAssertTrue(position(app, 4).exists, "a drag moved to another song")
        // A tap forward brings the chart to the top of the screen, on the same page of the same song, and on the iPhone Duo to just under its camera.
        low.tap()
        XCTAssertTrue(settles { chart.frame.minY <= top + 12 + strip }, "a tap did not bring the chart up; it starts at \(chart.frame.minY)")
        XCTAssertGreaterThanOrEqual(chart.frame.minY, strip, "the chart's first line stopped beside the camera")
        XCTAssertTrue(page(app, 1).exists, "the tap turned the page before the chart was on the screen")
        // Now each tap turns the page, in the same place.
        let chartTop = chart.frame.minY
        low.tap()
        XCTAssertTrue(page(app, 2).appears(within: 5), "the second tap did not turn the page")
        XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1, "turning the page moved the chart")
        // The next song opens at its details, wherever the last one had been scrolled to.
        var taps = 0
        while !position(app, 5).exists, taps < 20 {
            low.tap()
            taps += 1
        }
        XCTAssertTrue(position(app, 5).appears(within: 5), "\(taps) taps did not reach the next song")
        XCTAssertTrue(settles { hold.isHittable && abs(hold.frame.minY - top) < 1 }, "the next song did not open at the top of its page")
        XCTAssertTrue(app.descendants(matching: .any)["stage-mode"].staticTexts["Amazing Grace"].isHittable, "the next song's title is off the screen")
        hold.press(forDuration: 1.3)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 5), "holding Hold to exit did not leave stage mode")
    }

    /// PREB-59: a pedal cannot scroll, so on the page that scrolls its forward key brings in the chart before it turns the page.
    func testPedalBringsInTheChartAtTheLargestTextSize() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad has room for all of the page at this size")
        try skipWhereNoKeyArrives()
        let strip = stripWidth()
        let app = launch(route: "stage", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate() }
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.appears(within: 10), "stage mode did not open")
        let top = hold.frame.minY
        let chart = app.buttons["stage-next"]
        XCTAssertGreaterThan(chart.frame.minY, top, "the chart started at the top of the page")
        app.press(.rightArrow, until: "the chart comes up") { self.settles { chart.frame.minY <= top + 12 + strip } }
        XCTAssertTrue(page(app, 1).exists, "the key turned the page before the chart was on the screen")
        app.press(.rightArrow, until: "the second key turns the page") { self.page(app, 2).appears(within: 5) }
        app.press(.leftArrow, until: "the back key turns the page back") { self.page(app, 1).appears(within: 5) }
    }
}
