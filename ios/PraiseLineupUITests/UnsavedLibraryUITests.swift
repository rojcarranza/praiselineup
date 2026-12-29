import XCTest

/// Intent (issue #1552: on an iPhone, unsaved work in the Library tab "is still there, or asked about, when the person starts or joins a group
/// from another tab or opens an invite link"): Edit chart, a song's text and Combine songs, each left unsaved under another tab, and an invite
/// link tapped outside the app. First run takes the place of every tab, so the question is the only thing between the work and its loss. With
/// PL_SHOTS_DIR set it photographs each question and what each answer ends on.
final class UnsavedLibraryUITests: UITestCase {
    private let church = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchSong = "11111111-1111-1111-1111-111111111111"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone's tabs keep their pages; an iPad's sections ask as they are left")
    }

    func testStartingOrJoiningAGroupAsksAboutAnUnsavedChord() {
        let app = launch(LaunchScenario(route: "song-\(churchSong)", state: "groups=2"))
        hideAChord(in: app)

        startABand(in: app)
        shoot("chord-start-a-group")
        answer("Keep editing", about: "What you changed in the Library is not saved.", in: app, "Start a group closed the unsaved chord without a word")
        expectTheUnsavedChord(in: app, "Keep editing did not go back to the chord")
        shoot("chord-keep-editing")

        joinWithACode(in: app)
        answer("Discard changes", about: "What you changed in the Library is not saved.", in: app, "Join closed the unsaved chord without a word")
        XCTAssertTrue(app.staticTexts["Invite code"].appears(within: 10), "Join did not open after the answer")
        shoot("chord-discarded")
    }

    func testJoiningAGroupAsksAboutASongsUnsavedText() {
        let app = launch(LaunchScenario(route: "song-editor", state: "groups=2"))
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 15), "the song editor did not open")
        editor.tap()
        XCTAssertTrue(app.givesKeys(to: editor, within: 10), "the chart box did not take the keyboard")
        editor.typeText("[G]Morning has [C]broken")
        // From the heading above the box, whose own scrolling leaves the keyboard up, down through the keyboard.
        app.staticTexts["Chart"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard stayed over the tabs")

        joinWithACode(in: app)
        shoot("text-join")
        answer("Keep editing", about: "What you changed in the Library is not saved.", in: app, "Join closed the typed song without a word")
        XCTAssertTrue(editor.appears(within: 5) && editor.isHittable, "Keep editing did not go back to the song editor")
        XCTAssertEqual(editor.value as? String, "[G]Morning has [C]broken")
        shoot("text-keep-editing")
    }

    func testAnInviteLinkAsksAboutUnsavedCombinedSongs() throws {
        // With the Songbook on: the page takes only songs that may go into Mine, which holds one.
        let app = launch(LaunchScenario(route: "combine", state: "groups=2", arguments: ["-showStarterSongs", "1"]))
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND label CONTAINS ' from '")).firstMatch
        XCTAssertTrue(add.appears(within: 15), "Combine songs did not open")
        add.tap()
        let order = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Order · 5 sections'")).firstMatch
        XCTAssertTrue(order.appears(within: 5), "the section was not added")
        app.tabBars.buttons["Tools"].tap()
        XCTAssertTrue(order.waitForNonExistence(timeout: 5), "Tools did not come to the front")

        try openInviteLink(in: app)
        shoot("combine-invite-link")
        answer("Keep editing", about: "What you changed in the Library is not saved.", in: app, "the invite link closed Combine songs without a word")
        XCTAssertTrue(order.appears(within: 5), "Keep editing did not go back to the five sections")
        shoot("combine-keep-editing")

        // On screen this time: the same question, about this screen.
        try openInviteLink(in: app)
        answer("Discard changes", about: "What you changed on this screen is not saved.", in: app, "the invite link did not ask again")
        XCTAssertTrue(app.staticTexts["Invite code"].appears(within: 10), "Join did not open after the answer")
        shoot("combine-discarded")
    }

    /// Both tabs hold a changed chord, and both go, so the question names both.
    func testTheQuestionNamesBothTabsThatHoldUnsavedWork() {
        let app = launch(LaunchScenario(route: "date-sun-1", state: "groups=2,repro=church-songs"))
        openTheChurchsSong(in: app)
        hideAChord(in: app)
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.openLibrary(church), "the church's library did not open")
        openTheChurchsSong(in: app)
        hideAChord(in: app)

        startABand(in: app)
        shoot("both-start-a-group")
        answer(
            "Keep editing", about: "What you changed in the song open in Home and in the Library is not saved.", in: app,
            "Start a group closed both unsaved chords without a word")
        expectTheUnsavedChord(in: app, "Keep editing did not go back to the chord in Home")
        app.tabBars.buttons["Library"].tap()
        expectTheUnsavedChord(in: app, "the chord in the Library is gone")
    }

    // MARK: Steps

    private func openTheChurchsSong(in app: XCUIApplication, line: UInt = #line) {
        let row = app.descendants(matching: .any)["song-\(churchSong)"].firstMatch
        XCTAssertTrue(row.appears(within: 15), "the church's song is not listed", line: line)
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
    }

    /// Opens Edit chart on the song page in front and hides one of its chords, without saving.
    private func hideAChord(in app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 15), "the chart did not open", line: line)
        app.buttons["song-edit"].tap()
        let chord = app.staticTexts["chord D"].firstMatch
        XCTAssertTrue(chord.appears(within: 5), "Edit chart did not open", line: line)
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open", line: line)
        app.buttons["Hide for me"].tap()
        expectTheUnsavedChord(in: app, "the chord did not change", line: line)
    }

    private func expectTheUnsavedChord(in app: XCUIApplication, _ otherwise: String, line: UInt = #line) {
        let status = app.staticTexts["edit-status"]
        XCTAssertTrue(status.appears(within: 5) && status.isHittable, otherwise, line: line)
        XCTAssertEqual(status.label, "1 change", line: line)
    }

    private func startABand(in app: XCUIApplication, line: UInt = #line) {
        app.tabBars.buttons["Groups"].tap()
        XCTAssertTrue(app.buttons["Start a group"].appears(within: 5), line: line)
        app.buttons["Start a group"].tap()
        let band = app.buttons["start-group-band"]
        XCTAssertTrue(band.appears(within: 5), line: line)
        band.tap()
        _ = app.alerts["Discard your changes?"].appears(within: 5)
    }

    private func joinWithACode(in app: XCUIApplication, line: UInt = #line) {
        app.tabBars.buttons["Groups"].tap()
        XCTAssertTrue(app.buttons["groups-join"].appears(within: 5), line: line)
        app.buttons["groups-join"].tap()
        _ = app.alerts["Discard your changes?"].appears(within: 5)
    }

    /// Taps an invite link outside the app. The simulator has no association with the server's own address, so the link takes the app's scheme,
    /// which iOS asks about the first time.
    private func openInviteLink(in app: XCUIApplication) throws {
        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "praiselineup://open/join/K7F4Q2")))
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Open"].firstMatch
        if ask.appears(within: 3) { XCTAssertTrue(ask.answersQuestion(within: 10), "iOS kept asking whether to open the app") }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the link did not open the app")
        _ = app.alerts["Discard your changes?"].appears(within: 5)
    }

    private func answer(_ button: String, about work: String, in app: XCUIApplication, _ otherwise: String, line: UInt = #line) {
        let alert = app.alerts["Discard your changes?"]
        XCTAssertTrue(alert.exists, otherwise, line: line)
        XCTAssertTrue(alert.staticTexts[work].exists, "the question does not say \"\(work)\"", line: line)
        alert.buttons[button].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), line: line)
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        try? XCUIScreen.main.stillPicture().write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
