// Moved from ios/README.md, where this suite was described (README line 143):
//
// Also described together with `ArtistReleasesTests`: see the comment at the top of `ArtistReleasesTests.swift`.

import XCTest

/// PRD 6.3 "New releases from artists in the church's library": a launch with `-plState appleMusic=demo` stands in for Apple Music's catalog
/// (nothing is sent): every artist has one single from this month and an album from last year. With PL_SHOTS_DIR set it photographs the sheet.
final class NewReleasesUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    // Intent: under the setlist one tap lists what the group's artists released in the last 90 days, and leaves the older album out.
    func testTheSheetListsOnlyRecentReleases() {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "sunday", "-plResetStore", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", "Light",
                               "-plState", "appleMusic=demo,announce=0,artistSong=1"]
        app.launch()
        XCTAssertTrue(app.buttons["Start stage mode"].waitForExistence(timeout: 10))
        for _ in 0..<4 { app.swipeUp(velocity: .fast) }
        let open = element(app, "new-releases")
        XCTAssertTrue(open.waitForExistence(timeout: 5), "no New releases button under the setlist")
        open.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'new-release-demo-new'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no recent release was listed")
        XCTAssertTrue(row.label.contains("New Mercies"))
        XCTAssertTrue(element(app, "new-release-demo-new-Brian Johnson").exists, "the second writer of the song was not asked about")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'new-release-demo-old'")).firstMatch.exists, "an old album was listed")
        if let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"].flatMap({ $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("new-releases-phone.png"))
        }
    }
}
