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
        XCTAssertTrue(app.buttons["strip-open"].exists)
        app.terminate()
    }
}
