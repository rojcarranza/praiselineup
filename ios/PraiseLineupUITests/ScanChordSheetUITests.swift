import XCTest

/// Intent (PLS-35, the captain's approved plan): "Add song gains Choose from Photos and Scan a chord sheet", "Pages scanned together are
/// one song (hosanna's two pages → one song)" and "Every picture song opens on the check page first". The simulator has no camera, so
/// `-plScan` hands the typed sheet's two pages to Scan a chord sheet as the camera would; the camera itself is proven on an iPhone.
/// The sheet is read in place from the Not SongSelect folder, so the test is skipped where it is absent. PL_SHOTS_DIR
/// (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) keeps a picture of each step.
final class ScanChordSheetUITests: UITestCase {
    private static let sheet = "/Users/roj/Library/Mobile Documents/com~apple~CloudDocs/Files/Not SongSelect/hosanna acoustic chords.pdf"

    override func setUpWithError() throws { continueAfterFailure = false }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("scan-\(name).png"))
    }

    func testTwoScannedPagesOpenOnTheCheckPageAsOneSongAndSave() throws {
        guard FileManager.default.fileExists(atPath: Self.sheet) else { throw XCTSkip("The Not SongSelect folder is not on this computer") }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "library", "-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", "Light",
                               "-plScan", Self.sheet]
        app.launch()
        XCTAssertTrue(app.buttons["Add song"].waitForExistence(timeout: 30))
        app.buttons["Add song"].tap()

        let scan = app.buttons["add-song-scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 5), "Add song offers Scan a chord sheet")
        XCTAssertTrue(scan.label.hasPrefix("Scan a chord sheet"), scan.label)
        for _ in 0..<3 where !scan.isHittable { app.scrollViews.containing(.button, identifier: "add-song-scan").firstMatch.swipeUp() }
        shoot(app, "1-add-song")
        scan.tap()

        let reading = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "of 2 pages")).firstMatch
        if reading.waitForExistence(timeout: 5) { shoot(app, "2-reading") }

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
        XCTAssertTrue(app.staticTexts["1 song"].waitForExistence(timeout: 10), "the library holds the one scanned song")
        shoot(app, "6-library")
    }
}
