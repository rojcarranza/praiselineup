// `NotSentUITests` opens each screen that shows a new date or song the server refused, and Home with such a church event, and deletes such a
// date as a member (`PL_SHOTS_DIR` photographs the dates and the song).

import XCTest

/// Intent (issue #1510): "a refused new date has no Not sent mark", so a leader believes the team can see it. A date the server refused is
/// marked wherever it is listed, its page says why, and the person can delete it even when they no longer lead. A refused new song has the
/// same fault and gets the same mark in the Library.
final class NotSentUITests: UITestCase {
    private let church = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"

    override func setUp() { continueAfterFailure = false }

    private func launch(_ route: String, _ state: String) -> XCUIApplication {
        launch(
            LaunchScenario(arguments: ["-plRoute", route, "-myPart", "Drums", "-smallestTextSize", "14", "-plState", "\(state),notSent=1"], freshRoot: true))
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Ruth planned a gig in The Wanderers and a service in New Life Church, and leads neither by now.
    func testARefusedDateIsMarkedInEveryListAndItsMakerDeletesIt() {
        let app = launch("sunday", "groups=2")
        XCTAssertTrue(app.staticTexts["The Wanderers"].firstMatch.appears(within: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Not sent'")).firstMatch.exists, "the next date's card")
        let row = app.buttons["lineup-date-\(church)-not-sent"]
        XCTAssertEqual(row.value as? String, "Not sent", "its row on Home")
        app.reveal(row)
        row.tap()
        let reason = element("date-refused", in: app)
        XCTAssertTrue(reason.appears(within: 10), "its page")
        XCTAssertEqual(reason.label, "Not sent. The team has not seen this date., Your role cannot do this")
        app.buttons["date-refused-delete"].tap()
        XCTAssertTrue(app.buttons["lineup-stage"].appears(within: 10), "the page closes")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "and the date is gone")
    }

    func testARefusedDateOnTheScheduleOpensWithItsReason() {
        let app = launch("schedule", "groups=2")
        let row = app.buttons["service-not-sent"]
        XCTAssertTrue(row.appears(within: 10))
        XCTAssertTrue(row.label.contains("Not sent"), row.label)
        app.reveal(row)
        row.tap()
        XCTAssertTrue(element("date-refused", in: app).appears(within: 5))
        XCTAssertTrue(app.buttons["date-refused-delete"].isHittable, "a member has no Remove on the Schedule")
    }

    /// Intent (the same fault, for a person who uses VoiceOver): Home's row of a refused church event draws Not sent, and VoiceOver says it too.
    func testARefusedEventSaysNotSentOnHome() {
        let app = launch("sunday", "groups=2,events=refused-leader")
        let row = app.buttons["lineup-event-\(church)-local-prayer-night"]
        XCTAssertTrue(row.appears(within: 10))
        XCTAssertEqual(row.value as? String, "Not sent", row.label)
        let sent = app.buttons["lineup-event-\(church)-AAAAAAAA-0000-4000-8000-000000000001"]
        XCTAssertTrue(sent.exists, "an event the church has")
        XCTAssertNotEqual(sent.value as? String, "Not sent", sent.label)
    }

    func testARefusedSongIsMarkedInTheLibrary() {
        let app = launch("library", "groups=2")
        XCTAssertTrue(app.openLibrary(church))
        let song = app.buttons["song-not-sent-song"]
        XCTAssertTrue(song.appears(within: 10))
        XCTAssertTrue(song.label.contains("Not sent"), song.label)
        XCTAssertFalse(app.buttons["song-11111111-1111-1111-1111-111111111111"].label.contains("Not sent"), "a song the group has is not marked")
    }

    /// Pictures for review, on request: `PL_SHOTS_DIR` names the folder.
    func testPhotographTheRefusedDatesAndSong() throws {
        let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] ?? ""
        try XCTSkipIf(folder.isEmpty, "PL_SHOTS_DIR is not set; this only runs on request")
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        func shoot(_ name: String) throws {
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(device).png"))
        }
        let home = launch("sunday", "groups=2")
        XCTAssertTrue(home.buttons["lineup-stage"].appears(within: 10))
        try shoot("home")
        home.terminate()
        let schedule = launch("schedule", "groups=2")
        let row = element("service-not-sent", in: schedule)
        XCTAssertTrue(row.appears(within: 10))
        try shoot("schedule-folded")
        row.tap()
        try shoot("schedule-open")
        schedule.terminate()
        let page = launch("date-not-sent", "groups=2")
        XCTAssertTrue(page.buttons["date-stage"].appears(within: 10))
        try shoot("date-page")
        page.terminate()
        let sunday = launch("sunday", "events=solo-member")
        XCTAssertTrue(sunday.buttons["Start stage mode"].firstMatch.appears(within: 10))
        try shoot("this-sunday")
        sunday.terminate()
        let library = launch("library", "groups=2")
        XCTAssertTrue(library.openLibrary(church))
        XCTAssertTrue(library.buttons["song-not-sent-song"].appears(within: 10))
        try shoot("library")
    }
}
