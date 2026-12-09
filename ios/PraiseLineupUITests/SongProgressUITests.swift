import XCTest

/// Intent (PLS-975, from the owner's approved plan PLS-751, "progress only"): each song carries a private progress mark the person sets,
/// Learning, Can play or By heart. Library and first-tab song rows show it as a small label; the song page shows the practice tempo
/// against the song's tempo ("64 of 72 BPM"); marking a song ready offers Can play in one tap; with the switch off nothing shows.
final class SongProgressUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", on: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            ["-plRoute", route, "-plResetStore", "-plSilentAudio", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
            + (on ? ["-plSongProgress"] : ["-plSongProgressOff"]) + extra
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The chart's last page, where the progress row and Mark ready sit, turned to as a person would.
    private func turnToLastPage(_ app: XCUIApplication, until target: XCUIElement) {
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !target.waitForExistence(timeout: 2), chart.exists, turns < 5 {
            chart.swipeLeft()
            turns += 1
        }
        XCTAssertTrue(target.exists, "the end of the chart did not show after \(turns) page turns")
    }

    func testRowsShowEachPersonsOwnMark() {
        let marks = "progress=holy:by-heart+fount:learning+vision:can-play"
        let sunday = launch(route: "sunday", state: marks)
        let holy = element(sunday, "song-holy")
        XCTAssertTrue(holy.waitForExistence(timeout: 10), "This Sunday did not list Holy, Holy, Holy")
        let badges = sunday.descendants(matching: .any).matching(identifier: "song-progress-badge")
        XCTAssertTrue(badges.firstMatch.waitForExistence(timeout: 5), "no progress label on This Sunday's rows")
        let labels = Set(badges.allElementsBoundByIndex.map(\.label))
        XCTAssertEqual(labels, ["Your progress, By heart", "Your progress, Learning", "Your progress, Can play"])
        shot(sunday, "progress-sunday")
        sunday.terminate()

        // The Songbook's hymns, which the Library lists with its Songbook switch on, A to Z: the first ones carry marks.
        let library = launch(route: "library", state: "progress=mighty-fortress:can-play+grace:learning", extra: ["-showStarterSongs", "1"])
        XCTAssertTrue(element(library, "song-mighty-fortress").waitForExistence(timeout: 10), "the Library did not list A Mighty Fortress Is Our God")
        XCTAssertTrue(
            library.descendants(matching: .any).matching(identifier: "song-progress-badge").firstMatch.waitForExistence(timeout: 5),
            "no progress label on the Library's rows")
        shot(library, "progress-library")
    }

    func testTheSongPageSetsAMarkAndShowsThePracticeTempo() {
        // Holy, Holy, Holy plays at 92 on This Sunday; the person practises it at 76.
        let app = launch(route: "lineup-song-holy", state: "practice=76")
        let tempo = app.staticTexts["song-progress-tempo"]
        turnToLastPage(app, until: tempo)
        XCTAssertEqual(tempo.label, "Practising at 76 of 92 BPM")
        shot(app, "progress-song-tempo")
        // Side by side where they fit, else one menu: the person picks Learning either way.
        let learning = app.buttons["song-progress-learning"]
        if learning.exists {
            learning.tap()
            XCTAssertTrue(learning.isSelected, "Learning did not become the song's mark")
            learning.tap()
            XCTAssertFalse(learning.isSelected, "a second tap did not clear the mark")
        } else {
            let menu = app.buttons["song-progress-menu"]
            XCTAssertEqual(menu.label, "Your progress, no mark")
            menu.tap()
            app.buttons["Learning"].tap()
            XCTAssertEqual(menu.label, "Your progress, Learning", "Learning did not become the song's mark")
            menu.tap()
            app.buttons["No mark"].tap()
            XCTAssertEqual(menu.label, "Your progress, no mark", "No mark did not clear the mark")
        }
    }

    func testMarkReadyKeepsOneLineBelowTheProgressRow() {
        // The song page's narrow chart column once broke "Mark ready" onto two lines just under Your progress.
        let app = launch(route: "lineup-song-holy", state: "practice=76")
        let mark = app.buttons["Mark ready"]
        turnToLastPage(app, until: mark)
        XCTAssertLessThan(mark.frame.height, 60, "Mark ready wraps onto two lines")
        shot(app, "progress-song-mark-ready")
    }

    func testLargestTextKeepsTheProgressRowWithinThePage() {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = launch(route: "lineup-song-holy", state: "practice=76", extra: largest)
        let tempo = app.staticTexts["song-progress-tempo"]
        turnToLastPage(app, until: tempo)
        let page = app.windows.firstMatch.frame
        let control = app.buttons["song-progress-menu"].exists ? app.buttons["song-progress-menu"] : app.buttons["song-progress-learning"]
        XCTAssertTrue(control.exists, "no progress control at the largest text size")
        for element in [control, tempo, app.buttons["Mark ready"]] where element.exists {
            XCTAssertGreaterThanOrEqual(element.frame.minX, page.minX, "\(element.identifier) starts off the page")
            XCTAssertLessThanOrEqual(element.frame.maxX, page.maxX, "\(element.identifier) ends off the page")
        }
        XCTAssertGreaterThan(control.frame.height, 44, "the progress control does not grow with the text size")
        shot(app, "progress-song-largest")
    }

    func testMarkingReadyOffersCanPlayInOneTap() {
        let app = launch(route: "lineup-song-holy", state: "progress=holy:learning")
        let mark = app.buttons["Mark ready"]
        turnToLastPage(app, until: mark)
        XCTAssertFalse(element(app, "song-progress-offer").exists, "Can play was offered before the song was marked ready")
        mark.tap()
        let accept = app.buttons["song-progress-offer-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5), "marking the song ready did not offer Can play")
        shot(app, "progress-song-offer")
        accept.tap()
        XCTAssertFalse(element(app, "song-progress-offer").waitForExistence(timeout: 2), "the offer stayed after it was taken")
        let canPlay = app.buttons["song-progress-can-play"]
        if canPlay.exists {
            XCTAssertTrue(canPlay.isSelected, "the offer did not mark the song Can play")
        } else {
            XCTAssertEqual(app.buttons["song-progress-menu"].label, "Your progress, Can play", "the offer did not mark the song Can play")
        }
        shot(app, "progress-song-can-play")

        // Unmarking and marking ready again offers nothing more: Can play is above the marks the offer raises.
        app.buttons["Ready"].tap()
        app.buttons["Mark ready"].tap()
        XCTAssertFalse(element(app, "song-progress-offer").waitForExistence(timeout: 2), "Can play was offered on a song already marked Can play")
    }

    func testNothingShowsWithTheSwitchOff() {
        let app = launch(route: "sunday", state: "progress=holy:by-heart,practice=76", on: false)
        XCTAssertTrue(element(app, "song-holy").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "song-progress-badge").exists, "a row shows a progress label with the switch off")
        shot(app, "off-sunday")
        element(app, "song-holy").tap()
        turnToLastPage(app, until: app.buttons["Mark ready"])
        shot(app, "off-song")
        XCTAssertFalse(
            element(app, "song-progress-learning").exists || element(app, "song-progress-menu").exists, "the song page shows progress marks with the switch off"
        )
    }
}
