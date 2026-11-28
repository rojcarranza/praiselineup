import XCTest

/// PLS-64 piece two, the captain's ask: play the song they practise from their own Spotify with the chart still on screen. A launch with
/// `-plState spotify=demo` has a connected account with a recording playing (no Spotify involved). The strip must reserve its own height,
/// so it never covers the last lines of the chart, and its play/pause button must work.
final class ListenStripUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    func testStripSitsAboveTheChartsLastLinesAndPauses() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "spotify=demo"]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"]
        func shot(_ name: String) {
            guard let shots else { return }
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
        }
        shot("strip")
        // Every chord of the chart sits above the strip's top edge: the chart fitted into the room the strip left.
        let chords = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'chord '")).allElementsBoundByIndex
        XCTAssertFalse(chords.isEmpty)
        for chord in chords where chord.frame.height > 0 {
            XCTAssertLessThanOrEqual(chord.frame.maxY, strip.frame.minY + 1, "the strip covers \(chord.label)")
        }
        let toggle = app.buttons["strip-toggle"]
        XCTAssertEqual(toggle.label, "Pause")
        XCTAssertTrue(app.buttons["strip-change"].exists)
        XCTAssertEqual(app.buttons["strip-open"].label, "Open in Spotify")
        XCTAssertTrue(app.descendants(matching: .any)["strip-cover"].exists, "no cover art on the bar")
        // PLS-787: the same controls as Apple Music's bar, Stop included; Stop ends the recording and takes the bar away.
        let stop = app.buttons["strip-stop"]
        XCTAssertTrue(stop.exists, "no Stop on the bar")
        shot("strip-spotify")
        stop.tap()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForNonExistence(timeout: 10), "the bar stayed after Stop")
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
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("strip-lost.png"))
        }
        app.buttons["strip-stop"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForNonExistence(timeout: 10), "Stop left the bar")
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

    /// Intent (PLS-786 piece 2, "Spotify and Apple Music should work the same"): behind the listen-parts switch the bar shows a button per part the
    /// recording sings, on either service, and a tap moves the recording there. `parts=demo` reads the three verses of Amazing Grace's timed lyrics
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

    func testPartButtonsMoveTheRecordingOnBothServices() throws {
        for service in ["spotify", "appleMusic"] {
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

    /// Intent (the same): a tap on a section's name on the chart moves the recording to that section while it plays.
    func testTapOnASectionNameMovesTheRecordingOnBothServices() throws {
        for service in ["spotify", "appleMusic"] {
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

    /// Intent (the plan's switch rule): with the listen-parts switch off the bar is as it was, only the position bar.
    func testNoPartButtonsWithTheSwitchOff() throws {
        let app = launchWithParts("spotify", switchOn: false)
        XCTAssertTrue(app.descendants(matching: .any)["listen-strip"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.sliders["Position"].exists)
        sleep(2)
        XCTAssertFalse(app.buttons["strip-part-0"].exists, "parts showed with the switch off")
        app.terminate()
    }
}
