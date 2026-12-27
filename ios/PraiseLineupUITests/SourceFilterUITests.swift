// the source buttons of the sheets that pick a song from more than one library: Add from library for two groups' dates, a song of
// Combine songs, and the Setlist sheet of someone who plays alone (`SourceFilterUITests`)

import XCTest

/// Intent (issue #1260, the design the captain picked and its SourceFilter page): every sheet that picks a song from more than one library
/// shows a button for each under its search, one picked at a time and All first; a song in All ends with its library's tile; the search, the
/// button and the tags narrow the songs together; the picked button stays while one setlist is planned; and with one library left to pick
/// from there are no buttons and no tiles. Ruth Jansen leads New Life Church and The Wanderers here, with forty songs in the church, some of
/// them tagged, 26 of her own and the Songbook.
final class SourceFilterUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private static let ruth = "groups=2,repro=leads,large=40"

    private func open(_ route: String, _ state: String = ruth, size: String? = nil) -> XCUIApplication {
        var arguments = ["-smallestTextSize", "14", "-myPart", "Drums", "-appearance", "Light", "-showStarterSongs", "1"]
        if let size { arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] }
        return launch(LaunchScenario(route: route, state: state, arguments: arguments, freshRoot: true))
    }

    /// Opens Combine songs' First song sheet for a song added to New Life Church, whose songs the sheet then offers beside Mine and the Songbook.
    private func openFirstSong(size: String? = nil) -> XCUIApplication {
        let app = open("library", size: size)
        // From Library's home, as the church's own list, which an iPad keeps beside the sheet, has the sheet's tags too.
        app.openFirstSongOfCombine(addingTo: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")
        return app
    }

    /// Opens Practice of someone who plays alone, and its Setlist sheet.
    private func openSetlistSheet(_ state: String, size: String? = nil) -> XCUIApplication {
        let app = open("sunday", state, size: size)
        let build = app.buttons["build-setlist"]
        XCTAssertTrue(build.appears(within: 20), "Practice did not open")
        for _ in 0..<14 where !build.isHittable { app.swipeUp() }
        build.tap()
        XCTAssertTrue(app.textFields["Title, artist or key"].appears(within: 10), "the Setlist sheet has no search")
        return app
    }

    /// Opens the setlist editor of the first date on Home whose row names `group`, and its Add from library.
    private func openAddFromLibrary(forADateOf group: String, in app: XCUIApplication) {
        let date = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lineup-date-' AND label CONTAINS %@", group)).firstMatch
        XCTAssertTrue(date.appears(within: 20), "Home shows no date of \(group)")
        // Home draws only the rows near the screen, so after a swipe that coasts past the first date, `date` is another row above the top.
        app.reveal(date)
        date.tap()
        let edit = app.buttons["edit-setlist"]
        XCTAssertTrue(edit.appears(within: 10), "a leader cannot edit the setlist of \(group)'s date")
        for _ in 0..<8 where !edit.isHittable { app.swipeUp() }
        edit.tap()
        addFromLibrary(in: app)
    }

    private func addFromLibrary(in app: XCUIApplication) {
        let add = app.buttons["Add from library"]
        XCTAssertTrue(add.appears(within: 10), "the setlist editor did not open")
        for _ in 0..<8 where !add.isHittable { app.swipeUp() }
        add.tap()
        XCTAssertTrue(app.buttons["source-all"].appears(within: 10), "Add from library shows no source buttons")
    }

    private func rows(_ prefix: String, in app: XCUIApplication) -> [String] {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).allElementsBoundByIndex.map(\.label)
    }

    /// The buttons' names from the left, read as VoiceOver reads them, and the one it reads as Selected.
    private func sources(in app: XCUIApplication) -> (names: [String], picked: [String]) {
        let buttons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'source-'")).allElementsBoundByIndex
            .sorted { $0.frame.minX < $1.frame.minX }
        return (buttons.map(\.label), buttons.filter(\.isSelected).map(\.label))
    }

    func testAPickedSourceNarrowsTheSongsAndStaysWhileThatSetlistIsPlanned() {
        let app = open("sunday")
        openAddFromLibrary(forADateOf: "New Life Church", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["Source"].exists, "VoiceOver reads the buttons as a group named Source")
        XCTAssertEqual(sources(in: app).names, ["All", "New Life Church", "Mine", "Songbook"])
        XCTAssertEqual(sources(in: app).picked, ["All"])
        let mixed = rows("add-", in: app)
        XCTAssertFalse(mixed.isEmpty)
        XCTAssertTrue(mixed.allSatisfy { $0.hasSuffix(", New Life Church") }, "the date's own group comes first, each row ending with its library: \(mixed)")

        app.buttons["source-mine"].tap()
        XCTAssertTrue(app.buttons["add-own-perf-0"].appears(within: 5), "Mine does not show a song of hers")
        XCTAssertEqual(sources(in: app).picked, ["Mine"])
        let mine = rows("add-", in: app)
        XCTAssertTrue(mine.allSatisfy { $0.hasPrefix("My ") || $0.hasPrefix("Wayfaring") }, "Mine shows a song that is not hers: \(mine)")
        XCTAssertFalse(mine.contains { $0.hasSuffix(", Mine") }, "a row carries a tile while one library is picked: \(mine)")

        app.buttons["add-own-perf-0"].tap()
        XCTAssertTrue(app.buttons["source-all"].waitForNonExistence(timeout: 5), "the sheet did not close with the song")
        addFromLibrary(in: app)
        XCTAssertEqual(sources(in: app).picked, ["Mine"], "the next song of this setlist starts from the library picked before")
        XCTAssertFalse(app.buttons["add-own-perf-0"].exists, "a song in the setlist is offered again")
        app.buttons["Close"].firstMatch.tap()

        // Another group's date: that group's button in the first place, All picked, and no song of the church.
        // Back from the editor to the date's page, and from there to Home.
        for _ in 0..<2 where !app.buttons["lineup-date-gig-perf-100"].appears(within: 3) { app.buttons["BackButton"].firstMatch.tap() }
        // Lineup's rows exist while the date's page still slides off them, and a tap sent then is lost.
        XCTAssertTrue(app.buttons["edit-setlist"].waitForNonExistence(timeout: 5), "Back did not leave the date's page")
        openAddFromLibrary(forADateOf: "The Wanderers", in: app)
        XCTAssertEqual(sources(in: app).names, ["All", "The Wanderers", "Mine", "Songbook"])
        XCTAssertEqual(sources(in: app).picked, ["All"], "another date starts on All")
        let theirs = rows("add-", in: app)
        XCTAssertEqual(theirs.first?.hasSuffix(", The Wanderers"), true, "the date's own group comes first: \(theirs)")
        XCTAssertFalse(theirs.contains { $0.hasSuffix(", New Life Church") }, "a song of the church is offered for the band's date: \(theirs)")
    }

    func testASearchTheSourceDoesNotAnswerOffersEverySource() {
        let app = openFirstSong()
        app.buttons["source-mine"].tap()
        app.searchSongSheet("Brighter Dawn")
        XCTAssertTrue(app.staticTexts["No Mine songs match “Brighter Dawn”."].appears(within: 5), "the line does not name the library searched")
        app.buttons["search-every-source"].tap()
        let found = app.buttons["combine-pick-a-brighter-dawn-is-breaking"]
        XCTAssertTrue(found.appears(within: 5), "Search every source did not keep the search")
        XCTAssertTrue(found.label.hasSuffix(", Songbook"), found.label)
        XCTAssertEqual(sources(in: app).picked, ["All"])
        app.searchSongSheet("zzzzqq")
        XCTAssertTrue(app.staticTexts["No songs match “zzzzqq”."].appears(within: 5))
        XCTAssertFalse(app.buttons["search-every-source"].exists, "All already searches every library")
    }

    func testTheTagsAreThoseOfThePickedSourceAndAPickedTagItLacksIsLetGo() {
        let app = openFirstSong()
        let tag = app.buttons["tag-filter-Response"]
        XCTAssertTrue(tag.appears(within: 5), "a tag of the church's songs is not offered under All")
        app.buttons["source-group"].tap()
        tag.tap()
        XCTAssertTrue(tag.isSelected)
        let tagged = rows("combine-pick-", in: app)
        app.buttons["source-songbook"].tap()
        XCTAssertTrue(app.buttons["combine-pick-a-brighter-dawn-is-breaking"].appears(within: 5), "the tag still narrows a library without it")
        XCTAssertTrue(tag.waitForNonExistence(timeout: 5), "a tag no Songbook song has is offered")
        app.buttons["source-group"].tap()
        XCTAssertTrue(tag.appears(within: 5))
        XCTAssertFalse(tag.isSelected, "the tag that was let go came back picked")
        XCTAssertLessThan(tagged.count, rows("combine-pick-", in: app).count, "the tag and the library did not narrow the songs together")
    }

    /// Someone who plays alone: their own songs and the Songbook, and no buttons before they have a song of their own.
    func testTheSetlistSheetOfSomeoneWhoPlaysAloneHasTheButtonsOnceTheyHaveASong() {
        for (state, names) in [("justMe=1,own=2", ["All", "Mine", "Songbook"]), ("justMe=1", [])] {
            let app = openSetlistSheet(state)
            XCTAssertEqual(sources(in: app).names, names, state)
            let labels = rows("setlist-pick-", in: app)
            XCTAssertFalse(labels.isEmpty)
            XCTAssertEqual(labels.contains { $0.hasSuffix(", Songbook") || $0.hasSuffix(", Mine") }, !names.isEmpty, "\(state): \(labels)")
            if !names.isEmpty {
                app.buttons["setlist-pick-own-2"].tap()
                app.buttons["source-songbook"].tap()
                XCTAssertTrue(app.buttons["setlist-pick-own-2"].waitForNonExistence(timeout: 5), "the Songbook shows a song of their own")
                app.pickForSetlist("mighty-fortress", titled: "A Mighty Fortress")
                XCTAssertTrue(
                    app.buttons["setlist-pick-mighty-fortress"].label.contains("Song 2"),
                    "the song picked under another library is no longer first: \(app.buttons["setlist-pick-mighty-fortress"].label)")
            }
            app.terminate()
        }
    }

    /// The buttons stand on one line that scrolls the picked one into view, and at an accessibility text size on more lines, each whole.
    func testEveryButtonCanBeReachedWholeAtTheDefaultAndTheAccessibilitySizes() {
        for size in [nil, "AccessibilityXL", "AccessibilityXXXL"] {
            let app = openFirstSong(size: size)
            let sheet = app.textFields["Title, artist or key"].frame
            let window = app.windows.firstMatch.frame
            let buttons = ["all", "group", "mine", "songbook"].map { app.buttons["source-\($0)"] }
            for button in buttons { XCTAssertGreaterThanOrEqual(button.frame.height, 44, "\(size ?? "default"): \(button.label) is short to tap") }
            if size != nil {
                for button in buttons {
                    XCTAssertGreaterThanOrEqual(button.frame.minX, 0, "\(size ?? "default"): \(button.label) runs off the page")
                    XCTAssertLessThanOrEqual(button.frame.maxX, max(sheet.maxX, window.midX) + 24, "\(size ?? "default"): \(button.label) runs off the page")
                }
            } else {
                XCTAssertEqual(Set(buttons.map { $0.frame.midY.rounded() }).count, 1, "the buttons stand on one line")
            }
            app.buttons["source-songbook"].tap()
            let picked = NSPredicate { _, _ in buttons[3].isSelected && buttons[3].frame.maxX <= window.maxX }
            XCTAssertEqual(
                XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: picked, object: nil)], timeout: 5), .completed,
                "\(size ?? "default"): the picked button does not show whole: \(buttons[3].frame)")
            app.terminate()
        }
    }

    /// The buttons start at the sheet's left margin, also where one line holds them all and no tags stand under them.
    func testTheButtonsStartAtTheLeftOfTheSheetAtAnAccessibilitySize() {
        let app = openSetlistSheet("justMe=1,own=2", size: "AccessibilityM")
        XCTAssertEqual(app.buttons["source-all"].frame.minX, app.textFields["setlist-name"].frame.minX, accuracy: 1)
    }

    /// The checks a page passes in AccessibilityAuditTests, on a sheet with source buttons and tiles. Left out are the text-clipped check, which
    /// reads one-line titles that draw whole as cut, and the contrast check, which the glass at the sheet's edge makes unsteady; a hit area on
    /// text is no finding, as text is never a target.
    func testTheSourceButtonsAndTilesPassTheAccessibilityAudit() throws {
        let app = openFirstSong()
        var findings: [String] = []
        let judge: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            if issue.auditType == .hitRegion, issue.element?.elementType == .staticText { return true }
            findings.append("\(issue.auditType) \(issue.detailedDescription) \(issue.element.map { "\($0.label) \($0.identifier) \($0.frame)" } ?? "nil")")
            return true
        }
        // On an iPad the sheet floats over the page, whose words the element check reads from a picture with no element.
        if UIDevice.current.userInterfaceIdiom != .pad { try app.performAccessibilityAudit(for: .elementDetection, judge) }
        try app.performAccessibilityAudit(for: .all.subtracting([.textClipped, .contrast, .elementDetection]), judge)
        XCTAssertEqual(findings, [], "the accessibility audit found problems on the song sheet")
    }
}
