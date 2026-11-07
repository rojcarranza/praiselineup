import XCTest

/// PLS-64 piece three: Apple Music plays the practised song with the chart still on screen. A launch with `-peState appleMusic=demo`
/// has a recording playing (no Apple Music involved). The same strip as Spotify's must sit below the chart's last lines and pause.
final class AppleMusicStripUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testStripSitsAboveTheChartsLastLinesAndPauses() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "song-grace", "-peResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-peState", "appleMusic=demo"]
        app.launch()
        let strip = app.descendants(matching: .any)["listen-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no strip while a recording plays")
        let shots = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"]
        func shot(_ name: String) {
            guard let shots else { return }
            try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
        }
        shot("apple-strip")
        let chords = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'chord '")).allElementsBoundByIndex
        XCTAssertFalse(chords.isEmpty)
        for chord in chords where chord.frame.height > 0 {
            XCTAssertLessThanOrEqual(chord.frame.maxY, strip.frame.minY + 1, "the strip covers \(chord.label)")
        }
        XCTAssertEqual(app.buttons["strip-toggle"].label, "Pause")
        XCTAssertTrue(app.buttons["strip-change"].exists)
        app.terminate()
    }

    // The Listen sheet for someone who has not connected Spotify offers Apple Music beside Open in Spotify (Apple's sheet asks only on a tap).
    func testListenSheetOffersAppleMusicAndKeepsOpenInSpotify() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "song-grace", "-peResetStore", "-myPart", "Chords"]
        app.launch()
        app.buttons["song-listen"].tap()
        XCTAssertTrue(app.buttons["listen-open"].waitForExistence(timeout: 10), "Open in Spotify is gone")
        XCTAssertTrue(app.buttons["listen-apple-allow"].waitForExistence(timeout: 10), "no Apple Music offer")
        if let shots = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: shots).appendingPathComponent("apple-listen-sheet.png"))
        }
        app.terminate()
    }

}
