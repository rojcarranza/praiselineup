import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "marking a song ready updates the ring on This Sunday", and the Schedule
/// lets the leader assign people (design ScheduleView) while a member only sees who is on.
final class SundayUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "", extra: [String] = []) -> XCUIApplication {
        var arguments: [String] = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"] + extra
        if !state.isEmpty { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testMarkingASongReadyUpdatesTheRing() {
        let app = launch(route: "sunday")
        XCTAssertTrue(element(app, "0 of 5 songs ready").appears(within: 10), "the ring did not show 0 of 5")
        XCTAssertTrue(app.staticTexts["5 songs left to practise"].exists)
        element(app, "song-holy").tap()
        XCTAssertTrue(app.buttons["Key, D"].appears(within: 10), "the song did not open")
        // Mark ready sits under the chart's last page; on a short screen (the iPhone Duo's cover display) the hymn pages,
        // so the pages are turned until it shows, as a person would.
        let mark = app.buttons["Mark ready"]
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !mark.appears(within: 2), chart.exists, turns < 4 {
            chart.swipeLeft()
            turns += 1
        }
        XCTAssertTrue(mark.exists, "Mark ready did not show after \(turns) page turns")
        mark.tap()
        XCTAssertTrue(app.buttons["Ready"].appears(within: 5))
        // On an iPhone the song covers This Sunday; go back (the iPhone Duo's cover display puts the back button in a side rail,
        // not a navigation bar). On an iPad both are on screen.
        if !element(app, "1 of 5 songs ready").appears(within: 2) {
            let back = app.buttons["BackButton"]
            if back.appears(within: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        XCTAssertTrue(element(app, "1 of 5 songs ready").appears(within: 5), "the ring did not move to 1 of 5")
        XCTAssertTrue(app.staticTexts["4 songs left to practise"].exists)
        app.terminate()
    }

    /// Intent: with no songs in the setlist, This Sunday calls nobody ready for it. The card said You're ready for Sunday beside a ring
    /// reading 0/0, and counted the sample teammates ready too.
    func testAnEmptySetlistIsNotCalledReady() {
        let app = launch(route: "sunday", state: "announce=0")
        let editSetlist = app.buttons["Edit setlist"]
        XCTAssertTrue(editSetlist.appears(within: 15), "This Sunday did not open")
        editSetlist.tap()
        let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove '")).firstMatch
        for song in 1...5 {
            XCTAssertTrue(remove.appears(within: 10), "the editor did not offer to remove song \(song) of 5")
            remove.tap()
        }
        XCTAssertTrue(remove.waitForNonExistence(timeout: 10), "a song is still in the setlist")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Build setlist"].appears(within: 10), "This Sunday does not show the empty setlist")
        if let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty {
            let picture = URL(fileURLWithPath: folder).appendingPathComponent("empty-\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone").png")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: picture)
        }
        XCTAssertFalse(app.staticTexts["You're ready for Sunday"].exists, "an empty setlist is called ready")
        XCTAssertFalse(element(app, "0 of 0 songs ready").exists, "a ring counts an empty setlist")
        XCTAssertTrue(app.staticTexts["No songs to practise"].exists, "the card does not say there is nothing to practise")
        let team = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'teammates ready'")).firstMatch
        XCTAssertTrue(team.label.hasPrefix("0 of "), "teammates are counted ready for an empty setlist: \(team.label)")
    }

    /// Intent (PREB-14, the two-simulator check): the member marks the lineup ready song after song. On the iPad the second
    /// tap on the lineup left the first song's chart in place, so the member could never mark the second song.
    func testOpeningAnotherLineupSongShowsItsChart() {
        let app = launch(route: "sunday", state: "readySongs=holy")
        XCTAssertTrue(element(app, "1 of 5 songs ready").appears(within: 10), "the ring did not show 1 of 5")
        element(app, "song-holy").tap()
        XCTAssertTrue(readyButton(app, "Ready").appears(within: 5), "Holy, Holy, Holy did not open as the song already marked ready")
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(element(app, "song-fount").isCovered(within: 5), "the song did not open over This Sunday")
            let back = app.buttons["BackButton"]
            if back.appears(within: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        element(app, "song-fount").tap()
        XCTAssertTrue(readyButton(app, "Mark ready").appears(within: 5), "Come Thou Fount did not open in place of Holy, Holy, Holy")
    }

    /// Intent (issue #1109): on an iPad, the song open beside This Sunday is tinted across its whole row, the listening link under its line
    /// included, to the setlist card's edges. The tint was a box with rounded corners that left the card's white in each corner of the row, and it
    /// stopped above the link.
    func testOnIPadTheOpenSongIsTintedAcrossItsWholeRow() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "an iPhone's song page covers This Sunday, so no row is open beside it")
        XCUIDevice.shared.orientation = .portrait
        let app = launch(route: "sunday", state: "announce=0,appleLink=fount")
        let fount = element(app, "song-fount")
        XCTAssertTrue(fount.appears(within: 10), "This Sunday does not list Come Thou Fount")
        fount.tap()
        XCTAssertTrue(app.staticTexts["Come Thou Fount"].appears(within: 10), "Come Thou Fount did not open beside This Sunday")
        XCTAssertTrue(element(app, "reference-link-appleMusic").exists, "Come Thou Fount has no listening link under its line")
        // The row runs from the top of its song's line to the next song's line, its link included, and the song's line fills the card's width.
        let line = fount.frame
        let shut = element(app, "song-vision").frame
        let row = CGRect(x: line.minX, y: line.minY, width: line.width, height: shut.minY - line.minY)
        let reading = try ScreenColors(XCUIScreen.main.screenshot(), of: app).rowTint(row, from: line.minX, to: line.maxX, shut: shut)
        shoot("sunday-open-song-tint")
        XCTAssertTrue(reading.tinted, "the open song's row has no tint")
        XCTAssertEqual(reading.untinted, [], "the open song's row is not tinted at these spots")
        XCTAssertEqual(reading.spilled, [], "the open song's tint spills out of the card")
        app.terminate()
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Intent (the captain, 2 November 2026): remove the Mark ready toggle from the Library: "I only want that features when I'm
    /// practicing the current lineup only, not all the songs in the library". A starter hymn opened from the Library offers Mark ready
    /// on no page of its chart, and the lineup's Amazing Grace opened from This Sunday still does on its last page. The Library lists
    /// starter songs only with the Starter songs switch on, which is off by default, and no longer lists the lineup's old starter hymns (PLS-445).
    func testMarkReadyShowsOnlyOnASongOpenedFromTheLineup() {
        let library = launch(route: "library", extra: ["-showStarterSongs", "1"])
        XCTAssertTrue(library.openLibrary("Starter"), "the Songbook did not open")
        let find = library.librarySearch
        XCTAssertTrue(find.appears(within: 10))
        find.tap()
        find.typeText("Mighty Fortress")
        element(library, "song-mighty-fortress").tap()
        XCTAssertTrue(library.buttons["Display"].appears(within: 10), "A Mighty Fortress Is Our God did not open from the Library")
        let chart = library.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        // Every page, up to the last one, where the lineup's song keeps the toggle.
        for _ in 0..<5 {
            XCTAssertFalse(
                library.buttons["Mark ready"].appears(within: 2),
                "the Library's song offers Mark ready on \(chart.exists ? chart.label : "its chart")")
            guard chart.exists, let page = chart.label.split(separator: " ").last, !chart.label.hasPrefix("Chart page \(page) of") else { break }
            chart.swipeLeft()
        }
        library.terminate()

        let sunday = launch(route: "sunday")
        element(sunday, "song-grace").tap()
        XCTAssertTrue(readyButton(sunday, "Mark ready").appears(within: 5), "the lineup's Amazing Grace did not offer Mark ready")
        sunday.terminate()
    }

    /// The ready button under the chart's last page; a short screen pages the hymn, so the pages are turned until it shows.
    private func readyButton(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let button = app.buttons[label]
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !button.appears(within: 2), chart.exists, turns < 4 {
            chart.swipeLeft()
            turns += 1
        }
        return button
    }

    func testLeaderFillsAnOpenRoleFromTheSchedule() {
        let app = launch(route: "schedule")
        // Only the next date shows whole (PLS-82); the 15 November row opens it.
        let row = app.buttons["service-n15"]
        XCTAssertTrue(row.appears(within: 10), "the Schedule did not show the 15 November row")
        row.tap()
        let edit = app.buttons["Edit Sunday 15 November"]
        XCTAssertTrue(edit.appears(within: 10), "the opened date did not show the leader's Edit")
        // 15 November (bass) and 22 November (drums) each show one open role; the 22 November row says so on its one line.
        let open = app.descendants(matching: .any)["service-n15"].staticTexts["1 open"]
        XCTAssertTrue(open.exists, "the opened 15 November did not show its open role")
        XCTAssertTrue(app.buttons["service-n22"].label.contains("1 open"), "the 22 November row did not show its open role")
        XCTAssertFalse(element(app, "Bass, Sam Mulder").exists)
        edit.tap()
        let bass = element(app, "assign-Bass")
        XCTAssertTrue(bass.appears(within: 5), "the assign sheet did not open")
        bass.tap()
        let sam = app.buttons["Sam Mulder"]
        XCTAssertTrue(sam.appears(within: 5), "the people chips did not show")
        sam.tap()
        app.buttons["Save and notify team"].tap()
        XCTAssertTrue(app.buttons["Save and notify team"].waitForNonExistence(timeout: 5), "the sheet did not close")
        XCTAssertTrue(element(app, "Bass, Sam Mulder").appears(within: 5), "the card did not show Sam on bass")
        XCTAssertFalse(open.exists, "15 November still shows an open role")
        XCTAssertTrue(app.buttons["service-n22"].label.contains("1 open"), "22 November lost its open role")
        app.terminate()
    }

    /// Intent (PLS-82, the captain: "no way to remove them"): the Edit sheet ends in Remove this service, a long press on the card offers
    /// Edit who plays and Remove service, and either way one confirmation stands before the date goes. Keeping it leaves it.
    func testLeaderRemovesAServiceFromTheEditSheetAndFromTheLongPressMenu() {
        let app = launch(route: "schedule")
        // Only the next date shows whole (PLS-82); the 15 November row opens it.
        let row = app.buttons["service-n15"]
        XCTAssertTrue(row.appears(within: 10), "the Schedule did not show the 15 November row")
        row.tap()
        let edit = app.buttons["Edit Sunday 15 November"]
        XCTAssertTrue(edit.appears(within: 10), "the opened date did not show the leader's Edit")
        edit.tap()
        let remove = app.buttons["Remove this service"]
        XCTAssertTrue(remove.appears(within: 5), "the Edit sheet did not end in Remove this service")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove for good"].appears(within: 5), "no confirmation stood before removing")
        app.assertQuestion(pointsAt: remove, "the Edit sheet's Remove this service")
        // The confirmation is a popover: tapping outside it keeps the service.
        app.closeQuestion()
        XCTAssertTrue(app.buttons["Save and notify team"].exists, "Keep it closed the sheet")
        app.buttons["Close"].tap()
        XCTAssertTrue(edit.appears(within: 5))

        // The long-press menu on the open date's card.
        let card = element(app, "service-n15")
        card.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Remove service"].appears(within: 5), "a long press on the card did not offer Remove service")
        app.buttons["Remove service"].tap()
        XCTAssertTrue(app.buttons["Remove for good"].appears(within: 5))
        app.assertQuestion(pointsAt: card, "the open date's card")
        app.closeQuestion()

        // The long-press menu on the 22 November row.
        let other = app.buttons["service-n22"]
        XCTAssertTrue(other.appears(within: 5))
        other.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Edit who plays"].appears(within: 5), "the long press did not offer Edit who plays")
        app.buttons["Remove service"].tap()
        XCTAssertTrue(app.buttons["Remove for good"].appears(within: 5))
        app.assertQuestion(pointsAt: other, "a date's row on the Schedule")
        app.buttons["Remove for good"].tap()
        XCTAssertTrue(app.buttons["service-n22"].waitForNonExistence(timeout: 5), "the removed service is still on the schedule")
        XCTAssertTrue(app.descendants(matching: .any)["service-n15"].exists, "another service went with it")
        app.terminate()
    }

    /// Intent (issue #406): on a phone set to the Japanese or Buddhist calendar, the sample church's November services show the
    /// Gregorian dates and weekdays a Gregorian phone shows. Read with the phone's calendar, 2026 was another year there and every
    /// Sunday fell on a Tuesday (Japanese) or a Saturday (Buddhist).
    func testSampleSundaysKeepTheirDatesOnAJapaneseOrBuddhistCalendar() {
        for calendar in ["japanese", "buddhist"] {
            let app = launch(route: "schedule", extra: ["-AppleLanguages", "(en)", "-AppleLocale", "en_GB@calendar=\(calendar)"])
            // The next date shows whole, the rest as rows that read their date first.
            XCTAssertTrue(
                app.buttons["Fold Sunday 1 November"].appears(within: 10),
                "on the \(calendar) calendar the 1 November card reads \(element(app, "service-n1").buttons.firstMatch.label)")
            for day in [8, 15, 22] {
                let row = app.buttons["service-n\(day)"]
                XCTAssertTrue(row.appears(within: 10), "the Schedule did not show the \(day) November row")
                XCTAssertTrue(row.label.hasPrefix("Sunday \(day) November, 10:00"), "on the \(calendar) calendar the \(day) November row reads \(row.label)")
            }
            app.terminate()
        }
    }

    /// Intent (issue #459): on a phone set to the Japanese or Buddhist calendar, a month heading in another year reads the year a
    /// Gregorian phone reads, the year of the English month name beside it. It took the phone's own year: "January 9" (Japanese)
    /// or "January 2570" (Buddhist) for January 2027. The leader adds six Sundays after the sample church's last, 22 November 2026,
    /// which reaches Sunday 3 January 2027; a heading carries its year only when that is not this year, which is 2026 on the app's pinned
    /// test day, whatever day the test runs.
    func testMonthHeadingsReadTheGregorianYearOnAJapaneseOrBuddhistCalendar() {
        for calendar in ["japanese", "buddhist"] {
            let app = launch(route: "schedule", extra: ["-AppleLanguages", "(en)", "-AppleLocale", "en_GB@calendar=\(calendar)"])
            let add = app.buttons["Add service"]
            XCTAssertTrue(add.appears(within: 10), "the leader's Schedule did not offer Add service")
            for _ in 0..<6 { add.tap() }
            let headings = { app.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.hasPrefix("November") || $0.hasPrefix("January") } }
            for heading in ["November", "January 2027"] {
                XCTAssertTrue(
                    app.staticTexts[heading].appears(within: 5), "on the \(calendar) calendar no heading reads \(heading); the Schedule shows \(headings())")
            }
            app.terminate()
        }
    }

    func testMemberSeesWhoIsOnWithoutEditing() {
        let app = launch(route: "schedule", state: "me=member")
        XCTAssertTrue(element(app, "You're on").appears(within: 10), "the member's card did not say You're on")
        XCTAssertTrue(element(app, "Keys, you").exists)
        XCTAssertTrue(app.buttons["Can't make it? Tell Anna"].exists)
        XCTAssertFalse(app.buttons["Edit Sunday 1 November"].exists, "a member can edit the schedule")
        XCTAssertFalse(app.buttons["Add service"].exists)
        app.terminate()
    }

    /// Intent (PLS-442, the captain: "a guide on how to use the app ... guiding how to navigate and build list"): a group's This Sunday shows a
    /// Getting started card for a leader (five steps) whose Build step is already ticked by the sample setlist; Hide removes it and Settings brings it back.
    func testLeaderGroupGuideShowsFiveStepsHidesAndComesBackFromSettings() {
        let app = launch(route: "sunday", state: "guide=1,announce=0")
        XCTAssertTrue(app.staticTexts["guide-count"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["guide-count"].label.hasSuffix("of 5 done"), "a leader has five steps")
        XCTAssertEqual(element(app, "guide-buildSetlist").value as? String, "Done", "the sample Sunday has songs in its setlist")
        XCTAssertEqual(element(app, "guide-addSongs").value as? String, "", "the group has no songs of its own yet")
        // The sheet names the tabs as the tab bar does, whatever the group's kind (issue #1268).
        app.buttons["guide-where"].tap()
        for name in ["Home", "Library", "Tools", "Groups"] {
            XCTAssertTrue(app.whereThingsRow(name).appears(within: 5), "Where things are does not name \(name)")
        }
        shoot("group-where-things-are")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.whereThingsRow("Home").waitForNonExistence(timeout: 5), "Where things are stayed up")
        app.buttons["guide-hide"].tap()
        XCTAssertFalse(app.staticTexts["guide-count"].exists, "Hide removes the card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings")).firstMatch.tap()
        let show = app.buttons["show-getting-started"]
        XCTAssertTrue(show.appears(within: 5), "Settings has the row")
        show.tap()
        // Back to This Sunday: the iPhone's Settings sheet closes from its bar; an iPad leaves Settings by its sidebar.
        if UIDevice.current.userInterfaceIdiom == .pad { app.section("Home").tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["guide-count"].appears(within: 5), "Show Getting started brings the card back")
    }

    /// A member has four steps; marking a song ready from the setlist ticks Mark it ready. On an iPad This Sunday opens its first song beside
    /// the setlist, so Open a song is ticked from the start.
    func testMemberGroupGuideHasFourStepsAndMarkingReadyTicksItsStep() {
        let app = launch(route: "sunday", state: "guide=1,announce=0,me=member")
        XCTAssertTrue(app.staticTexts["guide-count"].appears(within: 10))
        let opensASong = UIDevice.current.userInterfaceIdiom == .pad
        XCTAssertEqual(app.staticTexts["guide-count"].label, opensASong ? "1 of 4 done" : "0 of 4 done")
        // A step not done has an empty value, which XCTest can read as no value at all; a done step reads Done.
        let openSong = element(app, "guide-openSong").value as? String
        if opensASong { XCTAssertEqual(openSong, "Done", "This Sunday opened a song, so Open a song is ticked") } else { XCTAssertNotEqual(openSong, "Done") }
        XCTAssertNotEqual(element(app, "guide-markReady").value as? String, "Done")
        element(app, "guide-markReady").tap()
        let mark = app.buttons["Mark ready"]
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        var turns = 0
        while !mark.appears(within: 2), chart.exists, turns < 4 {
            chart.swipeLeft()
            turns += 1
        }
        mark.tap()
        XCTAssertTrue(app.buttons["Ready"].appears(within: 5))
        if !app.staticTexts["guide-count"].appears(within: 2) {
            let back = app.buttons["BackButton"]
            if back.appears(within: 2) { back.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        }
        XCTAssertTrue(app.staticTexts["guide-count"].appears(within: 5))
        XCTAssertEqual(element(app, "guide-markReady").value as? String, "Done")
        XCTAssertEqual(element(app, "guide-openSong").value as? String, "Done", "the song was opened from the setlist")
    }

    func testTheSampleGroupShowsNoGuideWithoutTheLaunchArgument() {
        let app = launch(route: "sunday", state: "announce=0")
        XCTAssertTrue(app.navigationBars["This Sunday"].appears(within: 10))
        XCTAssertFalse(app.staticTexts["guide-count"].appears(within: 1), "a group from before the card shipped shows none")
    }
}
