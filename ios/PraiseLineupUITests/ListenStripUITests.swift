import XCTest

/// PLS-64 piece two, the captain's ask: play the song they practise from their own Spotify with the chart still on screen. A launch with
/// `-plState spotify=demo` has a connected account with a recording playing (no Spotify involved). The strip must reserve its own height,
/// so it never covers the last lines of the chart, and its play/pause button must work.
final class ListenStripUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    /// The song page with a recording playing, at a text size of the test's own choosing: the simulator's text size would otherwise decide
    /// what the page shows, such as the cover, which steps aside at accessibility sizes.
    private func launchPlaying(size: String) -> (XCUIApplication, strip: XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "spotify=demo",
                               "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        return (app, strip)
    }

    private func shot(_ name: String, of app: XCUIApplication) {
        guard let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
    }

    func testStripSitsAboveTheChartsLastLinesAndPauses() throws {
        // PLS-832: at the largest text size too, where the chart scrolls, its last lines end above the strip.
        let (largest, largestStrip) = launchPlaying(size: "UICTContentSizeCategoryAccessibilityXXXL")
        shot("strip-largest", of: largest)
        try largest.assertChartClearsTheStrip(largestStrip)
        shot("strip-largest-end", of: largest)
        largest.terminate()

        let (app, strip) = launchPlaying(size: "UICTContentSizeCategoryL")
        shot("strip", of: app)
        try app.assertChartClearsTheStrip(strip)
        let toggle = app.buttons["strip-toggle"]
        XCTAssertEqual(toggle.label, "Pause")
        XCTAssertTrue(app.buttons["strip-change"].exists)
        XCTAssertEqual(app.buttons["strip-open"].label, "Open in Spotify")
        XCTAssertTrue(app.descendants(matching: .any)["strip-cover"].exists, "no cover art on the bar")
        // PLS-787: the same controls as Apple Music's bar, Stop included; Stop ends the recording and takes the bar away.
        let stop = app.buttons["strip-stop"]
        XCTAssertTrue(stop.exists, "no Stop on the bar")
        shot("strip-spotify", of: app)
        stop.tap()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForNonExistence(timeout: 10), "the bar stayed after Stop")
        app.terminate()
    }

    /// PLS-827: at accessibility text sizes on an iPhone turned sideways, the strip and the dock filled the page and no chord of the chart
    /// could be scrolled into view, with either service's bar. The smallest accessibility size already failed, the largest most.
    func testTurnedSidewaysEveryChordStillClearsTheStrip() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        // A teardown block, not a defer: a failure ends the test without running its defers, and the next suite ran sideways.
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        for (service, size) in [("spotify", "AccessibilityXXXL"), ("appleMusic", "AccessibilityM")] {
            let app = XCUIApplication()
            app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "\(service)=demo",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            let strip = app.descendants(matching: .any)["listen-strip"]
            XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip for \(service) at \(size)")
            try app.assertChartClearsTheStrip(strip)
            app.terminate()
        }
    }

    /// PLS-827: once the controls scroll in their own area, a drummer's full tempo panel must still open over the chart, with buttons
    /// that work, not inside the controls' scrolling area where it is clipped. Taller than the page, it opens at its first row, which
    /// once opened off the top of the screen, and scrolls to the rest.
    func testTurnedSidewaysTheDrummersPanelOpensWholeOverTheChart() throws {
        // On an iPad Pro 11-inch on its side the strip and the folded drum strip fit the page while the click plays, and the full panel is
        // never taller than its room; the window's middle, where the test drags, lies in the Library list beside the song.
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is an iPhone on its side, whose full panel is taller than the page")
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14",
                               "-plState", "spotify=demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let start = app.buttons["Start click"], tap = app.buttons["Tap tempo"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "the drummer's tempo panel did not show")
        for _ in 0..<6 where !start.isHittable { strip.swipeUp() }
        XCTAssertTrue(start.isHittable, "Start click could not be scrolled into view")
        start.tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5), "the click did not start")
        XCTAssertTrue(tap.waitForNonExistence(timeout: 12), "the panel did not fold by itself")
        let folded = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tempo panel, '")).firstMatch
        XCTAssertTrue(folded.exists, "no strip while the click plays")
        for _ in 0..<6 where !folded.isHittable { strip.swipeUp() }
        let before = folded.label
        folded.tap()
        // A tap or a scroll on the full panel holds it open 3 s more. Faster, in sight as the panel opens, is pressed at once, which also
        // shows the panel opened: the checks between the tap that opened it and the first scroll took up to those 3 s on a slow run, and
        // the panel folded under them.
        app.buttons["Faster"].tap()
        XCTAssertTrue(tap.exists, "a tap on the strip did not open the full panel")
        for name in ["Show chords", "Sound", "Display"] {
            XCTAssertTrue(app.buttons[name].isHittable, "the full panel's \(name) opened out of reach")
        }
        let window = app.windows.firstMatch
        func drag(from: CGFloat, to: CGFloat) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        for name in ["Slower", "Stop click", "Tap tempo"] {
            let button = app.buttons[name]
            for _ in 0..<4 where !button.isHittable { drag(from: 0.7, to: 0.4) }
            XCTAssertTrue(button.isHittable, "the full panel's \(name) is cut off")
        }
        XCTAssertTrue(tap.waitForNonExistence(timeout: 6), "the full panel did not fold again")
        let bpm = Int(before.split(separator: " ")[2]) ?? 0
        XCTAssertEqual(folded.label, "Tempo panel, \(bpm + 1) beats per minute", "the full panel's Faster did not change the tempo")
        app.terminate()
    }

    /// Intent (issue #1004): with a recording in the strip, a drummer's full tempo panel opens upward over the strip, and its Show chords,
    /// Sound and Display sat in a row with nothing behind it, on the strip's title and its Stop and Play. They sit on the panel's own card,
    /// as the design's tempo panel draws them. The strip also goes out of sight while the panel is open, which this cannot read: the
    /// test's reading of the screen keeps a view hidden that way, as it keeps the folded drum strip under the panel.
    func testTheDrummersFullPanelDrawsItsButtonsOnItsCardNotOnTheStrip() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", "song-grace", "-plResetStore", "-plSilentAudio", "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "spotify=demo",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let start = app.buttons["Start click"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "the drummer's tempo panel did not show")
        start.tap()
        XCTAssertTrue(app.buttons["Tap tempo"].waitForNonExistence(timeout: 12), "the panel did not fold by itself")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tempo panel, '")).firstMatch.tap()
        // One reading of the whole screen: the panel folds 3 s after the last touch, which separate queries could outlast on a busy Mac.
        let screen = try app.snapshot()
        let panel = try XCTUnwrap(screen.firstElement { $0.identifier == "tempo-panel" }, "a tap on the folded strip did not open the full panel")
        for name in ["Show chords", "Sound", "Display"] {
            let button = try XCTUnwrap(screen.firstElement { $0.elementType == .button && $0.label == name }, "the full panel has no \(name)")
            XCTAssertTrue(panel.frame.contains(button.frame), "\(name) at \(button.frame) is off the panel's card at \(panel.frame)")
        }
        app.terminate()
    }

    /// PLS-827: once the controls scroll in their own area, a control scrolled out of sight must not take a tap. Sideways with Apple
    /// Music's bar, the dock lies just past the area's bottom edge, where the chart shows beside the tab bar: a tap there belongs to the
    /// chart, which opens the line's note or the chord's diagram.
    func testTurnedSidewaysAControlOutOfSightTakesNoTap() throws {
        // On an iPad Pro 11-inch on its side the strip and the dock stay under two thirds of the page at every accessibility text size, so
        // they never scroll and Key stays in sight, where a tap on it rightly opens Key.
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the goal is an iPhone on its side, whose dock scrolls out of sight")
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "appleMusic=demo",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let key = app.buttons.matching(NSPredicate(format: "identifier == 'song-dock' AND label BEGINSWITH 'Key'")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5), "no dock")
        let y = key.frame.minY + key.frame.height * 0.2, window = app.windows.firstMatch.frame
        XCTAssertTrue(y > strip.frame.maxY && y < window.maxY, "Key at \(key.frame) is not just past the strip's edge (\(strip.frame)) on screen (\(window))")
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        shot("hidden-control-tap", of: app)
        // The chart answers by what lies under the point, a line with its note or a chord with its diagram (on the guitar or ukulele, or on
        // the piano when the device's diagram choice is the piano). Which one lies there moves with whatever sits above the chart.
        let chartSheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["line-note-field", "chord-diagram", "piano-diagram"])).firstMatch
        XCTAssertTrue(chartSheet.waitForExistence(timeout: 3),
                      "a tap on the chart beside the tab bar opened neither the line's note nor the chord's diagram; Key, scrolled out of sight, may have taken it")
        app.terminate()
    }

    /// PLS-786 piece 3 (the captain's light_rules answer): the click track pauses a streamed recording, and the bar offers Play for it.
    func testTheClickPausesTheRecording() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-plState", "spotify=demo,playing=1"]
        app.launch()
        let toggle = app.buttons["strip-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "no bar for the recording")
        let paused = NSPredicate(format: "label == 'Play'")
        wait(for: [XCTNSPredicateExpectation(predicate: paused, object: toggle)], timeout: 10)
        XCTAssertEqual(toggle.label, "Play", "the recording kept playing under the click")
        app.terminate()
    }

    /// PLS-787: after the link to the Spotify app drops, the bar stays at the second it reached, offers Play and says Spotify may open.
    func testLostLinkBarStaysAndOffersPlay() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "spotify=lost"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10), "the bar went with the link")
        XCTAssertEqual(app.buttons["strip-toggle"].label, "Play")
        XCTAssertTrue(app.descendants(matching: .any)["strip-note"].exists, "no note about Spotify opening")
        XCTAssertTrue(app.buttons["strip-stop"].exists)
        shot("strip-lost", of: app)
        app.buttons["strip-stop"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForNonExistence(timeout: 10), "Stop left the bar")
        app.terminate()
    }

    /// PLS-786 piece 1: when Spotify plays another track than the pick, the bar says so and offers Use for this song and Back to the pick;
    /// Use for this song keeps the track and takes the offer away.
    func testAnotherTrackOffersUseForThisSongOrBack() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "spotify=moved"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["strip-back"].exists, "no way back to the pick")
        XCTAssertTrue(app.staticTexts["Oceans (Where Feet May Fail)"].exists, "the bar does not name the other track")
        XCTAssertTrue(app.buttons["strip-stop"].exists)
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("strip-moved.png"))
        }
        app.buttons["strip-use"].tap()
        XCTAssertTrue(app.buttons["strip-use"].waitForNonExistence(timeout: 10), "Use for this song left the offer")
        XCTAssertFalse(app.buttons["strip-back"].exists)
        app.terminate()
    }

    // Intent (VISION.md: a new control works with Dynamic Type): at accessibility text sizes the lost-link bar, with its note, is no taller than
    // the playing bar, so it does not push through the song's title.
    func testLostLinkBarIsNoTallerThanThePlayingBarAtAccessibilitySizes() throws {
        func stripHeight(_ state: String) -> CGFloat {
            let app = XCUIApplication()
            app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-plState", state,
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
            app.launch()
            defer { app.terminate() }
            let strip = app.descendants(matching: .any)["listen-strip"]
            XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip for \(state)")
            if state == "spotify=lost" {
                XCTAssertTrue(app.descendants(matching: .any)["strip-note"].waitForExistence(timeout: 5), "the launch did not show the lost-link bar")
                XCTAssertEqual(app.buttons["strip-toggle"].label, "Play", "the bar is not the lost-link bar")
            }
            return strip.frame.height
        }
        let playing = stripHeight("spotify=demo")
        let lost = stripHeight("spotify=lost")
        XCTAssertLessThanOrEqual(lost, playing + 1, "the lost-link bar (\(lost)) is taller than the playing bar (\(playing))")
    }

    /// PLS-490: with Spotify connected and no sing-along pick yet, the strip's Sing along opens Listen on the Sing-along choice.
    func testSingAlongSwitchOpensListenOnTheSingAlongChoice() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "spotify=demo"]
        app.launch()
        let toggle = app.buttons["strip-switch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "the strip has no switch")
        XCTAssertEqual(toggle.label, "Sing along")
        toggle.tap()
        XCTAssertTrue(app.buttons["Sing-along"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Sing-along"].isSelected, "Listen did not open on the Sing-along choice")
        app.terminate()
    }

    // MARK: Song parts (PLS-786 piece 2)

    /// Intent (PLS-786 piece 2, narrowed by the captain's song_parts answer on PLS-1065: "Part jumps on Apple Music only; none on a Spotify
    /// recording"): behind the listen-parts switch the bar shows a button per part an Apple Music recording sings, and a tap moves the recording
    /// there. `parts=demo` reads the three verses of Amazing Grace's timed lyrics
    /// at 10, 40 and 70 seconds; the demo players play on from the second they are moved to.
    private func launchWithParts(_ service: String, switchOn: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "\(service)=demo,parts=demo"]
            + (switchOn ? ["-plSwitchesOn", "listen-parts"] : [])
        app.launch()
        return app
    }

    private func positionSeconds(_ app: XCUIApplication) -> Int? {
        // The slider reads "<m> minutes <s> seconds".
        guard app.sliders["Position"].exists else { return nil }
        let words = (app.sliders["Position"].value as? String)?.split(separator: " ").compactMap { Int($0) } ?? []
        return words.count == 2 ? words[0] * 60 + words[1] : nil
    }

    func testPartButtonsMoveAnAppleMusicRecording() throws {
        for service in ["appleMusic"] {
            let app = launchWithParts(service)
            XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10), "no strip on \(service)")
            let second = app.buttons["strip-part-1"]
            XCTAssertTrue(second.waitForExistence(timeout: 10), "no part buttons on \(service)")
            XCTAssertEqual((0...3).map { app.buttons["strip-part-\($0)"].exists }, [true, true, true, false], "\(service) shows the wrong number of parts")
            XCTAssertEqual(app.buttons["strip-part-0"].label, "Jump to Verse 1")
            XCTAssertEqual(second.label, "Jump to Verse 2")
            XCTAssertTrue(second.frame.height >= 44, "\(service): a part button is smaller than a touch target")
            if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
                try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
                try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("strip-parts-\(service).png"))
            }
            second.tap()
            let seconds = expectation(for: NSPredicate { _, _ in (40..<50).contains(self.positionSeconds(app) ?? -1) }, evaluatedWith: nil)
            wait(for: [seconds], timeout: 10)
            app.terminate()
        }
    }

    /// Intent (the same): a tap on a section's name on the chart moves an Apple Music recording to that section while it plays.
    func testTapOnASectionNameMovesAnAppleMusicRecording() throws {
        for service in ["appleMusic"] {
            let app = launchWithParts(service)
            XCTAssertTrue(app.buttons["strip-part-0"].waitForExistence(timeout: 10), "no part buttons on \(service)")
            let names = app.descendants(matching: .any).matching(identifier: "chart-section-name")
            // The chart pages its sections, so the first page shows Verse 1 only; the demo recording starts at 74 seconds, well past it.
            XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 5), "the chart does not show its first section")
            names.firstMatch.tap()
            let seconds = expectation(for: NSPredicate { _, _ in (10..<20).contains(self.positionSeconds(app) ?? -1) }, evaluatedWith: nil)
            wait(for: [seconds], timeout: 10)
            app.terminate()
        }
    }

    /// Intent (the captain's song_parts answer on PLS-1065): with the switch on and timed lyrics found, a Spotify recording gets no part
    /// buttons, so its title and artist never go to LRCLIB.
    func testASpotifyRecordingGetsNoPartButtons() throws {
        let app = launchWithParts("spotify")
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.sliders["Position"].exists)
        XCTAssertFalse(app.buttons["strip-part-0"].waitForExistence(timeout: 3), "a Spotify recording got part buttons")
        app.terminate()
    }

    /// Intent (the plan's switch rule): with the listen-parts switch off the bar is as it was, only the position bar.
    func testNoPartButtonsWithTheSwitchOff() throws {
        let app = launchWithParts("appleMusic", switchOn: false)
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.sliders["Position"].exists)
        sleep(2)
        XCTAssertFalse(app.buttons["strip-part-0"].exists, "parts showed with the switch off")
        app.terminate()
    }
}

extension XCUIElementSnapshot {
    /// This element or the first of its descendants, depth first, that matches.
    fileprivate func firstElement(where match: (XCUIElementSnapshot) -> Bool) -> XCUIElementSnapshot? {
        if match(self) { return self }
        for child in children { if let found = child.firstElement(where: match) { return found } }
        return nil
    }
}
