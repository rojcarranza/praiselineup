// Moved from ios/README.md, where this suite was described (README line 99):
//
// the player page, the song editor (typing PRD 7.5's song, saving, editing it again, finding it by search; a new song
// set to E minor from the Key menu and its recording key to F♯ minor from the Original key menu, both kept on the
// chart's Key sheet; a picture sheet with no writers or copyright line renamed and saved, and saved from its check
// page's Edit, over the Not SongSelect folder read in place), Scan a chord sheet (`ScanChordSheetUITests`: the typed
// sheet's two pages through `-plScan` open on the check page as one song with both pages and save as one song;
// skipped where the Not SongSelect folder is absent)

import XCTest

/// Intent (PLS-35, the captain's approved plan): "Add song gains Choose from Photos and Scan a chord sheet", "Pages scanned together are
/// one song (hosanna's two pages → one song)" and "Every picture song opens on the check page first". The simulator has no camera, so
/// `-plScan` hands the typed sheet's two pages to Scan a chord sheet as the camera would; the camera itself is proven on an iPhone.
/// The sheet is read in place from the Not SongSelect folder, so the test is skipped where it is absent. PL_SHOTS_DIR
/// (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) keeps a picture of each step.
final class ScanChordSheetUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("scan-\(name).png"))
    }

    func testTwoScannedPagesOpenOnTheCheckPageAsOneSongAndSave() throws {
        let sheet = try NotSongSelect.hosanna()
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "library", "-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", "Light",
                               "-plState", "justMe=1", "-plScan", sheet,
        ]
        app.launch()
        XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 30))
        app.buttons["Add song"].tap()

        let scan = app.buttons["add-song-scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5), "Add song offers Scan a chord sheet")
        XCTAssertTrue(scan.label.hasPrefix("Scan a chord sheet"), scan.label)
        for _ in 0..<3 where !scan.isHittable { app.scrollViews.containing(.button, identifier: "add-song-scan").firstMatch.swipeUp() }
        shoot(app, "1-add-song")
        scan.tap()

        // Reading two pages on the simulator takes a while, and the first read after install longer.
        XCTAssertTrue(app.buttons["check-looks-right"].waitForExistence(timeout: 180), "the scanned song opens on the check page")
        XCTAssertTrue(app.navigationBars["Check song"].exists, "both pages are one song, so there is one song to check")
        XCTAssertEqual(app.images.matching(NSPredicate(format: "label == %@", "The picture the song was read from")).count, 2, "the check page shows both scanned pages")
        shoot(app, "3-check")
        let chart = app.staticTexts["check-unsure-count"]
        for _ in 0..<10 where !(chart.isHittable && chart.frame.maxY < app.buttons["check-looks-right"].frame.minY) { app.swipeUp() }
        shoot(app, "4-check-chart")
        app.buttons["check-looks-right"].tap()

        XCTAssertTrue(app.buttons["Save 1 song"].waitForExistence(timeout: 10), "the review saves one song from the two pages")
        shoot(app, "5-review")
        app.buttons["Save 1 song"].tap()
        XCTAssertTrue(app.librarySearch.waitForExistence(timeout: 10), "the library opens after the save")
        let song = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 10), "the library holds the scanned song")
        shoot(app, "6-library")
    }
}
