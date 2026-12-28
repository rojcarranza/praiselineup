import XCTest

/// Intent (issue #1261): the iPhone and the iPad draw one navigation model, so a song a leader takes out of its setlist closes on the
/// iPhone's stack as it does in the iPad's chart column (`PadChartColumnUITests`), and an iPhone wide enough for the iPad's columns when it
/// is turned keeps the page open and the Tools pick. An unsaved chord in Home is still there, or asked about, whatever the person does under
/// another tab (issue #1549). With PL_SHOTS_DIR set it photographs what each test ends on.
final class OpenSongUITests: UITestCase {
    private let church = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
    private let band = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone's stack; the iPad's column has its own suite")
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    private func launch(route: String, state: String, push: String? = nil) -> XCUIApplication {
        launch(
            LaunchScenario(
                arguments: ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-plState", state]
                    + (push.map { ["-plOpenPush", $0] } ?? []), freshRoot: true))
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !dir.isEmpty else { return }
        // An alert and a sheet exist before they have come up, so the picture is the first that is the same as the one before it.
        let deadline = Date().addingTimeInterval(5)
        var (last, picture) = (Data(), XCUIScreen.main.screenshot().pngRepresentation)
        while picture != last, Date() < deadline { (last, picture) = (picture, XCUIScreen.main.screenshot().pngRepresentation) }
        try? picture.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Opens a date's page from the Schedule on screen. Only the first date's card is unfolded, so a later date's is unfolded first.
    private func openDate(_ label: String, in app: XCUIApplication) {
        let open = app.buttons[label].firstMatch
        let folded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).firstMatch
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).firstMatch.appears(within: 10), "the Schedule shows no date")
        if !open.exists, folded.exists { folded.tap() }
        XCTAssertTrue(open.appears(within: 5), "the Schedule has no \(label) button")
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        open.tap()
    }

    /// The leader takes a song out of a date's setlist from the Groups tab, as another leader's change would arrive while the chart is open.
    private func remove(_ title: String, from label: String, in app: XCUIApplication) {
        app.tabBars.buttons["Groups"].tap()
        XCTAssertTrue(app.buttons["Schedule"].appears(within: 10), "the band's page did not open")
        app.buttons["Schedule"].tap()
        openDate(label, in: app)
        let edit = element(app, "edit-setlist")
        XCTAssertTrue(edit.appears(within: 10), "the date's page did not open")
        edit.tap()
        let remove = app.buttons["Remove \(title)"]
        XCTAssertTrue(remove.appears(within: 10), "the editor did not offer to remove \(title)")
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "\(title) stayed on the setlist")
    }

    func testASongTakenOutOfThisSundaysSetlistClosesOnTheIPhone() {
        let app = launch(route: "sunday", state: "band=1,announce=0")
        let row = element(app, "song-holy")
        XCTAssertTrue(row.appears(within: 15), "the gig's setlist did not open")
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        let dock = element(app, "song-dock")
        XCTAssertTrue(dock.appears(within: 10), "the chart did not open")
        shoot("phone-gig-song-open")
        remove("Holy, Holy, Holy", from: "Open gig", in: app)
        app.tabBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 10) || dock.exists, "the first tab did not come back")
        shoot("phone-gig-song-removed")
        XCTAssertTrue(dock.waitForNonExistence(timeout: 5), "the iPhone kept showing a song taken out of the setlist")
    }

    func testASongTakenOutOfADatesSetlistClosesOnTheIPhoneAndItsDateStaysOpen() {
        let app = launch(route: "schedule", state: "band=1,announce=0,rehearsalSetlist=1")
        openDate("Open rehearsal", in: app)
        let row = element(app, "song-vision")
        XCTAssertTrue(row.appears(within: 10), "the rehearsal's setlist does not list Be Thou My Vision")
        row.tap()
        XCTAssertTrue(app.buttons["Key, E"].appears(within: 10), "the rehearsal's chart did not open")
        shoot("phone-date-song-open")
        remove("Be Thou My Vision", from: "Open rehearsal", in: app)
        app.tabBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No setlist yet."].appears(within: 5) || element(app, "song-dock").exists, "the first tab did not come back")
        shoot("phone-date-song-removed")
        XCTAssertTrue(element(app, "song-dock").waitForNonExistence(timeout: 5), "the iPhone kept showing a song taken out of the date's setlist")
        XCTAssertTrue(app.staticTexts["No setlist yet."].exists, "the rehearsal's page closed with its song")
    }

    /// Intent (issue #1534): an unsaved change in Edit chart is still there when the song leaves the setlist while the person is on another
    /// tab, and the page closes once they answer about it.
    func testAnUnsavedChordOutlivesItsSongLeavingTheSetlistOnAnotherTab() {
        let app = launch(route: "sunday", state: "band=1,announce=0")
        let row = element(app, "song-holy")
        XCTAssertTrue(row.appears(within: 15), "the gig's setlist did not open")
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 10), "the chart did not open")
        app.buttons["song-edit"].tap()
        let chord = app.staticTexts["chord D"].firstMatch
        XCTAssertTrue(chord.appears(within: 5), "Edit chart did not open")
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open")
        app.buttons["Hide for me"].tap()
        let status = app.staticTexts["edit-status"]
        XCTAssertTrue(status.appears(within: 5))
        XCTAssertEqual(status.label, "1 change")
        shoot("phone-edit-before-another-tab")

        remove("Holy, Holy, Holy", from: "Open gig", in: app)
        app.tabBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 10) || status.exists, "the first tab did not come back")
        shoot("phone-edit-after-another-tab")
        XCTAssertTrue(status.appears(within: 3), "the unsaved change went with the song, without a word")
        XCTAssertEqual(status.label, "1 change")
        app.buttons["edit-done"].tap()
        XCTAssertTrue(app.alerts["Save your changes?"].appears(within: 5), "Done did not ask about the unsaved change")
        app.alerts.buttons["Discard changes"].tap()
        XCTAssertTrue(app.buttons["Start stage mode"].appears(within: 10), "the page stayed after its last change was answered")
        shoot("phone-edit-answered")
    }

    /// The church's song, opened from its date in Home by a person in a church and a band, with one chord hidden and not saved.
    private func launchWithAnUnsavedChord(state: String = "", push: String? = nil) -> XCUIApplication {
        let app = launch(route: "date-sun-1", state: "groups=2,repro=church-songs" + state, push: push)
        let row = element(app, "song-11111111-1111-1111-1111-111111111111")
        XCTAssertTrue(row.appears(within: 15), "the church's date did not open")
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 10), "the chart did not open")
        app.buttons["song-edit"].tap()
        let chord = app.staticTexts["chord D"].firstMatch
        XCTAssertTrue(chord.appears(within: 5), "Edit chart did not open")
        chord.tap()
        XCTAssertTrue(app.buttons["Hide for me"].appears(within: 5), "the chord's menu did not open")
        app.buttons["Hide for me"].tap()
        expectTheUnsavedChord(in: app, "the chord did not change")
        return app
    }

    private func expectTheUnsavedChord(in app: XCUIApplication, _ otherwise: String, line: UInt = #line) {
        let status = app.staticTexts["edit-status"]
        XCTAssertTrue(status.appears(within: 5) && status.isHittable, otherwise, line: line)
        XCTAssertEqual(status.label, "1 change", line: line)
    }

    /// Leaves the app with Tools in front and comes back; `pushOn=tools` then taps the push.
    private func comeBackByThePush(to app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Tools"].firstMatch.appears(within: 5) && app.buttons["Tuner"].appears(within: 5), "Tools did not open")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
    }

    /// The question about the chord in Home, asked over another tab.
    private func answer(_ button: String, in app: XCUIApplication, _ otherwise: String, line: UInt = #line) {
        let alert = app.alerts["Discard your changes?"]
        XCTAssertTrue(alert.appears(within: 5), otherwise, line: line)
        XCTAssertTrue(alert.staticTexts["What you changed in the song open in Home is not saved."].exists, line: line)
        alert.buttons[button].tap()
    }

    /// Intent (issue #1549): a tapped push for a date opens its page in Home, so it asks about the unsaved chord there first.
    func testAPushAsksAboutAnUnsavedChordUnderAnotherTab() {
        let push = #"{"kind":"moved","teamID":"7E0481C8-C4FA-45E4-A5F3-32083E14130E","sundayID":"gig-1"}"#
        let app = launchWithAnUnsavedChord(state: ",pushOn=tools", push: push)
        app.tabBars.buttons["Tools"].tap()
        comeBackByThePush(to: app)
        let asks = app.alerts["Discard your changes?"].appears(within: 10)
        shoot("push-under-tools")
        XCTAssertTrue(asks, "the push closed the unsaved chord without a word")
        answer("Keep editing", in: app, "the push did not ask")
        expectTheUnsavedChord(in: app, "Keep editing did not go back to the chord")
        shoot("push-keep-editing")

        app.tabBars.buttons["Tools"].tap()
        comeBackByThePush(to: app)
        answer("Discard changes", in: app, "the push did not ask again")
        XCTAssertTrue(app.staticTexts["The Rusty Anchor"].firstMatch.appears(within: 10), "the band's gig did not open")
        XCTAssertFalse(app.staticTexts["edit-status"].exists)
        shoot("push-discarded")
    }

    /// Intent (issue #1549): opening another group loses no unsaved chord. It waits in Home, and is saved in the group it belongs to.
    func testAnUnsavedChordWaitsWhileAnotherGroupIsOpen() {
        let app = launchWithAnUnsavedChord()
        app.tabBars.buttons["Groups"].tap()
        let row = element(app, "group-\(band)")
        XCTAssertTrue(row.appears(within: 5))
        row.tap()
        XCTAssertTrue(app.buttons["Members"].appears(within: 5), "the band did not open")
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["4 members"].appears(within: 5), "the band's page did not open")

        app.tabBars.buttons["Home"].tap()
        _ = app.staticTexts["edit-status"].appears(within: 5)
        shoot("group-switch-back-in-home")
        expectTheUnsavedChord(in: app, "opening another group closed the unsaved chord without a word")
        app.buttons["edit-done"].tap()
        app.alerts["Save your changes?"].buttons["Save"].tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 5), "the song's page closed")

        app.tabBars.buttons["Groups"].tap()
        XCTAssertTrue(app.staticTexts["2 members"].appears(within: 5), "the church, whose song it is, did not open again")
    }

    /// Intent (issue #1549): starting a group and leaving one give Home another first page, so both ask about the unsaved chord there.
    func testStartingAGroupAndLeavingOneAskAboutAnUnsavedChord() {
        let app = launchWithAnUnsavedChord()
        app.tabBars.buttons["Groups"].tap()
        XCTAssertTrue(app.buttons["Start a group"].appears(within: 5))
        app.buttons["Start a group"].tap()
        let kind = app.buttons["start-group-band"]
        XCTAssertTrue(kind.appears(within: 5))
        kind.tap()
        _ = app.alerts["Discard your changes?"].appears(within: 5)
        shoot("start-a-group")
        answer("Keep editing", in: app, "Start a group closed the unsaved chord without a word")
        expectTheUnsavedChord(in: app, "Keep editing did not go back to the chord")

        app.tabBars.buttons["Groups"].tap()
        element(app, "group-\(church)").tap()
        XCTAssertTrue(app.buttons["Members"].appears(within: 5))
        app.buttons["Members"].tap()
        let leave = app.buttons["leave-group"]
        XCTAssertTrue(leave.appears(within: 5))
        for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
        leave.tap()
        shoot("leave-asks")
        answer("Discard changes", in: app, "Leave said nothing about the unsaved chord")
        XCTAssertTrue(app.staticTexts["Leave New Life Church?"].appears(within: 5), "the Leave sheet did not open after the answer")
        shoot("leave-after-discard")
    }

    /// Only an iPhone as wide as a Pro Max or a Plus shows the iPad's columns when it is turned.
    private func skipUnlessTurningShowsColumns() throws {
        let size = UIScreen.main.bounds.size
        try XCTSkipIf(max(size.width, size.height) < 900, "this iPhone keeps its tabs when it is turned")
    }

    func testTurningALargeIPhoneKeepsTheOpenSong() throws {
        try skipUnlessTurningShowsColumns()
        let app = launch(route: "sunday", state: "announce=0")
        let row = element(app, "song-fount")
        XCTAssertTrue(row.appears(within: 15), "This Sunday did not open")
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        let title = app.staticTexts["Come Thou Fount"].firstMatch
        XCTAssertTrue(element(app, "song-dock").appears(within: 10) && title.exists, "the chart did not open")
        shoot("large-phone-song-upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.tabBars.firstMatch.waitForNonExistence(timeout: 10), "the columns did not come")
        shoot("large-phone-song-turned")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.tabBars.firstMatch.appears(within: 10), "the tabs did not come back")
        shoot("large-phone-song-upright-again")
        XCTAssertTrue(element(app, "song-dock").appears(within: 5) && title.exists, "turning the iPhone and back closed the song")
    }

    func testTurningALargeIPhoneKeepsTheToolsPick() throws {
        try skipUnlessTurningShowsColumns()
        let app = launch(route: "tools", state: "tuner=demo")
        let tuner = app.buttons["Tuner"].firstMatch
        XCTAssertTrue(tuner.appears(within: 15), "Tools did not open")
        tuner.tap()
        XCTAssertTrue(tuner.isSelected, "the Tuner did not open")
        shoot("large-phone-tools-upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.tabBars.firstMatch.waitForNonExistence(timeout: 10), "the columns did not come")
        shoot("large-phone-tools-turned")
        XCTAssertTrue(app.buttons["Tuner"].firstMatch.isSelected, "turning the iPhone took Tools back to the Metronome")
    }
}
