// Moved from ios/README.md, where this suite was described (README line 140, 141):
//
// Also described together with `AppleMusicPlaybackTests`: see the comment at the top of
// `AppleMusicPlaybackTests.swift`.
//
// Also described together with `SingAlongTests`: see the comment at the top of `SingAlongTests.swift`.

import XCTest

/// PLS-64 piece three: Apple Music plays the practised song with the chart still on screen. A launch with `-plState appleMusic=demo`
/// has a recording playing (no Apple Music involved). The same strip as Spotify's must sit below the chart's last lines and pause.
final class AppleMusicStripUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    func testStripSitsAboveTheChartsLastLinesAndPauses() throws {
        let app = XCUIApplication()
        // The cover steps aside at accessibility text sizes, so the size is the test's, not the simulator's. ListenStripUITests checks the
        // chart at the largest size.
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "appleMusic=demo",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"]
        func shot(_ name: String) {
            guard let shots else { return }
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
        }
        shot("apple-strip")
        try app.assertChartClearsTheStrip(strip)
        XCTAssertEqual(app.buttons["strip-toggle"].label, "Pause")
        XCTAssertTrue(app.buttons["strip-change"].exists)
        // PLS-787: the same controls as Spotify's bar, and the link goes to Apple Music, never to Spotify.
        XCTAssertEqual(app.buttons["strip-open"].label, "Open in Apple Music")
        XCTAssertTrue(app.descendants(matching: .any)["strip-cover"].exists, "no cover art on the bar")
        let stop = app.buttons["strip-stop"]
        XCTAssertTrue(stop.exists, "no Stop on the bar")
        stop.tap()
        XCTAssertTrue(strip.waitForNonExistence(timeout: 10), "the bar stayed after Stop")
        app.terminate()
    }

    // The Listen sheet for someone who has not connected Spotify offers Apple Music beside Open in Spotify (Apple's sheet asks only on a tap).
    func testListenSheetOffersAppleMusicAndKeepsOpenInSpotify() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords"]
        app.launch()
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].waitForExistence(timeout: 10), "Open in Spotify is gone")
        XCTAssertTrue(app.buttons["listen-apple-allow"].waitForExistence(timeout: 10), "no Apple Music offer")
        if let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("apple-listen-sheet.png"))
        }
        app.terminate()
    }


    /// PLS-490: the strip's switch opens Listen on the Sing-along choice when the song has no sing-along pick; the person picks a version once
    /// (Amazing Grace is in G, so the G version is listed first as "Your key") and then the switch moves between the two versions.
    func testSingAlongVersionIsPickedOnceAndTheStripSwitches() throws {
        let shots = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"]
        func shot(_ app: XCUIApplication, _ name: String) {
            guard let shots else { return }
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name)-\(ProcessInfo.processInfo.environment["PL_LOOK"] ?? "Light")\(ProcessInfo.processInfo.environment["PL_TEXT"] ?? "").png"))
        }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-plState", "appleMusic=demo"]
            + (ProcessInfo.processInfo.environment["PL_LOOK"].map { ["-appearance", $0] } ?? [])
            + (ProcessInfo.processInfo.environment["PL_TEXT"].map { $0.isEmpty ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\($0)"] } ?? [])
        app.launch()
        let toggle = app.buttons["strip-switch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "the strip has no switch")
        XCTAssertEqual(toggle.label, "Sing along")
        shot(app, "strip-recording")
        toggle.tap()
        // No sing-along pick yet: Listen opens on its Sing-along choice, with the three searches' versions.
        let results = app.buttons.matching(identifier: "listen-result")
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10), "no sing-along versions listed")
        XCTAssertEqual(results.count, 3)
        XCTAssertTrue(app.buttons["Sing-along"].isSelected, "Listen did not open on the Sing-along choice")
        XCTAssertTrue(results.element(boundBy: 0).label.contains("Medium key · G"), "the version in the chart's key is not first: \(results.element(boundBy: 0).label)")
        XCTAssertTrue(results.element(boundBy: 0).label.contains("Your key"))
        XCTAssertFalse(results.element(boundBy: 1).label.contains("Your key"))
        shot(app, "sheet-picker")
        results.element(boundBy: 0).tap()
        // The pick plays at once; the strip now offers the way back and names the sing-along version to change.
        XCTAssertTrue(app.buttons["strip-switch"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["strip-switch"].label, "With vocals")
        XCTAssertEqual(app.buttons["strip-change"].label, "Change sing-along")
        shot(app, "strip-singalong")
        // The recording was never picked on this device, so the way back opens Listen on the Recording choice.
        app.buttons["strip-switch"].tap()
        XCTAssertTrue(app.buttons["Recording"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Recording"].isSelected, "Listen did not open on the Recording choice")
        app.buttons["Sing-along"].tap()
        XCTAssertTrue(app.buttons["listen-play"].waitForExistence(timeout: 5), "the saved sing-along version is not offered")
        XCTAssertTrue(app.buttons["listen-forget"].exists)
        XCTAssertTrue(app.buttons["listen-change"].exists)
        // PLS-786 piece 1: Apple Music's saved pick offers Open in Apple Music beside Change, as Spotify's offers Open in Spotify.
        XCTAssertEqual(app.buttons["listen-open-apple"].label, "Open in Apple Music")
        shot(app, "sheet-saved")
        app.buttons["listen-forget"].tap()
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10), "Forget did not bring the versions back")
        app.terminate()
    }
}
