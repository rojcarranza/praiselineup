import XCTest

/// Start stage mode on Lineup's top card: with songs it opens stage mode; with nothing to play it says why in an alert
/// (the captain's report: the button did nothing). Ruth Jansen in New Life Church (open) and The Wanderers (parked),
/// seeded by `-plState groups=2`; `repro=` picks the case.
final class LineupStageUITests: UITestCase {
    private func launch(_ repro: String?) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-plState", "groups=2" + (repro.map { ",repro=\($0)" } ?? ""),
                    "-smallestTextSize", "14", "-myPart", "Drums", "-appearance", "Light", "-showStarterSongs", "1",
                ], freshRoot: true))
        return app
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private func expectAlert(_ repro: String?, _ name: String) {
        let app = launch(repro)
        let start = app.buttons["lineup-stage"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "Lineup's top card did not show")
        shoot("\(name)-before")
        start.tap()
        let alert = app.alerts["No songs to play yet"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Start stage mode did nothing and said nothing")
        XCTAssertFalse(app.buttons["Hold to exit"].exists)
        shoot("\(name)-after")
        alert.buttons["OK"].tap()
        XCTAssertFalse(alert.exists)
    }

    func testNoSongsInLineup() { expectAlert("church-empty", "church-empty") }
    func testNoSongsWhenServing() { expectAlert("church-serving", "church-serving") }
    func testLineupSongNotOnThisPhone() { expectAlert("church-missing", "church-missing") }
    func testParkedGroupWithoutLocalLineup() { expectAlert(nil, "parked-band") }

    func testSongInLineupOpensStageMode() {
        let app = launch("church-songs")
        XCTAssertTrue(app.buttons["lineup-stage"].waitForExistence(timeout: 10))
        app.buttons["lineup-stage"].tap()
        XCTAssertTrue(app.buttons["Hold to exit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.count > 0)
    }
}
