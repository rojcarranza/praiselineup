import XCTest

/// Intent (PLS-765, the approved plan from PLS-764): Library opens on the person's libraries with one search across
/// them; a library opens on its own songs with a way back; a person alone opens on Mine. Holding a library
/// opens its icon and colour (issue #1270). With PL_SHOTS_DIR set each step is photographed.
final class LibraryHomeUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func launch(state: String?, appearance: String = "Light", extra: [String] = []) -> XCUIApplication {
        var arguments: [String] =
            [
                "-plRoute", "library", "-smallestTextSize", "14", "-appearance", appearance,
                "-showStarterSongs", "1",
            ] + extra
        if let state { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(isPad ? "ipad" : "iphone").png"))
    }

    /// The first number in a label such as "See all 7 in Mine".
    private static func count(in label: String) -> Int? {
        // A thousand reads "1.136" or "1,136", by the language.
        label.split(whereSeparator: { !$0.isNumber && $0 != "." && $0 != "," }).first(where: { $0.first?.isNumber == true })
            .flatMap { Int($0.filter(\.isNumber)) }
    }

    /// The first number of a label exactly as it is written, separators kept.
    private static func written(in label: String) -> String? {
        label.split(whereSeparator: { !$0.isNumber && $0 != "." && $0 != "," }).first(where: { $0.first?.isNumber == true }).map(String.init)
    }

    private func library(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["library-\(id)"].firstMatch
    }

    func testTwoGroupsOpenOnTheirLibrariesAndEachLibraryOpensAndComesBack() {
        let app = launch(state: "groups=2")
        XCTAssertTrue(app.textFields["Search all libraries"].appears(within: 15), "Library opens on the home with one search across libraries")
        let mine = library("Mine", in: app)
        XCTAssertTrue(mine.appears(within: 10), "Mine is one of the libraries")
        XCTAssertTrue(library("Starter", in: app).exists, "the Songbook is one of them while its switch is on")
        shoot(app, "1-home")

        mine.tap()
        XCTAssertTrue(app.buttons["A to Z"].appears(within: 10), "a library opens on its own list")
        XCTAssertTrue(app.buttons["Recently added"].exists)
        XCTAssertTrue(app.buttons["library-back"].exists, "a way back to the libraries")
        shoot(app, "2-mine")

        let starter = library("Starter", in: app)
        app.buttons["library-back"].tap()
        starter.tap()
        XCTAssertTrue(app.buttons["A to Z"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["A"].appears(within: 5), "A to Z puts songs under their first letter")
        shoot(app, "3-songbook-a-to-z")
        app.buttons["Recently added"].tap()
        shoot(app, "4-songbook-recently-added")
        app.terminate()
    }

    func testOneSearchReadsEveryLibraryAndSeeAllOpensTheLibraryWithTheSearchKept() {
        let app = launch(state: "groups=2")
        let search = app.textFields["Search all libraries"]
        XCTAssertTrue(search.appears(within: 15), "the home has one search for every library")
        search.tap()
        search.typeText("a")
        let seeAll = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'see-all-'")).firstMatch
        XCTAssertTrue(seeAll.appears(within: 10), "a library with more than four matches ends its songs with See all")
        shoot(app, "5-search")
        // PLS-1194: a library's header and the See all row under it write the same number, in the same format (1,136 or 1.136, never 1136).
        let seeAllRows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'see-all-'"))
        for row in seeAllRows.allElementsBoundByIndex {
            let header = app.descendants(matching: .any)["results-" + row.identifier.dropFirst("see-all-".count)].firstMatch
            XCTAssertTrue(header.exists, "each library's results have a header with its count: \(row.identifier)")
            let headerCount = Self.written(in: String(header.label.split(separator: "·").last ?? ""))
            XCTAssertEqual(headerCount, Self.written(in: row.label), "the header and See all write one count the same way")
        }
        // PLS-1194: the count under a library in the search across libraries is the count of the library it opens.
        let underLibrary = Self.count(in: seeAll.label)
        XCTAssertNotNil(underLibrary, "See all names how many songs match: \(seeAll.label)")
        seeAll.tap()
        XCTAssertTrue(app.buttons["A to Z"].appears(within: 10), "See all opens that library")
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'a'")).count, 1, "its search keeps what was typed")
        let opened = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9][0-9.,]* songs?$'")).firstMatch
        XCTAssertTrue(opened.appears(within: 5), "the opened library says how many songs its search finds")
        XCTAssertEqual(Self.count(in: opened.label), underLibrary, "the opened library finds as many songs as the count under it said")
        app.terminate()
    }

    /// Intent (issue #1703): holding a song and choosing Delete song asks from that song's row, and only that song goes.
    func testDeletingASongAsksFromItsRow() {
        let app = launch(state: "justMe=1,own=2")
        let song = app.buttons["song-own-1"]
        XCTAssertTrue(song.appears(within: 15), "Mine lists the person's songs")
        song.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Delete song"].appears(within: 5), "a long press on the song did not offer Delete song")
        app.buttons["Delete song"].tap()
        let confirm = app.buttons["remove-song-confirm"].firstMatch
        XCTAssertTrue(confirm.appears(within: 5), "Delete song did not ask first")
        app.assertQuestion(pointsAt: song, "a song in Library")
        confirm.tap()
        XCTAssertTrue(song.waitForNonExistence(timeout: 5), "the song is still listed")
        XCTAssertTrue(app.buttons["song-own-2"].exists, "another song went with it")
        app.terminate()
    }

    /// Intent (issue #1083): on an iPad, a tap on the search of a library opened from Library's home gives that search the keys.
    func testALibraryOpenedFromTheHomeTakesTypingInItsSearchOnAnIPad() throws {
        try XCTSkipIf(!isPad, "the title that once took this tap is the iPad's")
        let app = launch(state: "groups=2")
        let songbook = library("Starter", in: app)
        XCTAssertTrue(songbook.appears(within: 15), "the Songbook is one of the libraries")
        songbook.tap()
        let search = app.textFields["Search Songbook"]
        XCTAssertTrue(search.appears(within: 10), "the Songbook opens on its own search")
        search.tap()
        let keys = app.keyboards.firstMatch.appears(within: 5)
        shoot(app, "6-songbook-search-from-home")
        XCTAssertTrue(keys, "a tap on the Songbook's search brought up no keys")
        search.typeText("Mighty")
        XCTAssertEqual(search.value as? String, "Mighty", "the Songbook's search took no typing")
        app.terminate()
    }

    /// WCAG 2 contrast of two screen colours.
    private func contrast(_ a: [Int], _ b: [Int]) -> Double {
        func light(_ color: [Int]) -> Double {
            let linear = color.map { channel -> Double in
                let value = Double(channel) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        return (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05)
    }

    /// Intent (issue #1270, the owner's answer "Those nine, plus any color you like"): a nearly white and a black pick, for Mine and
    /// for a group, keep the icon readable at 4.5:1 in light and dark. Where the pick reads already it is not moved: black under the
    /// light mode's white icon, nearly white under the dark mode's dark one.
    func testAVeryLightAndAVeryDarkPickStayReadableInLightAndDark() throws {
        let device = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = device }
        XCUIDevice.shared.appearance = .light
        let app = launch(state: "groups=2", appearance: "Automatic")
        let mine = library("Mine", in: app)
        let group = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'library-A1B2C3D4'")).firstMatch
        XCTAssertTrue(mine.appears(within: 15) && group.exists, "Library lists Mine and the band")
        for (row, across) in [(mine, 0.125), (group, 0.96)] {
            openIconAndColor(of: row, in: app)
            app.buttons["look-color-any"].tap()
            pickAColorOfTheirOwn(at: CGVector(dx: across, dy: 0.05), in: app)
            XCTAssertTrue(app.staticTexts["look-color-note"].label.hasSuffix("so the icon stays readable."), "the sheet says the app shifts the colour")
            app.buttons["look-save"].tap()
            XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 10), "Save closes the sheet")
        }
        let (white, night) = ([255, 255, 255], [11, 18, 14])
        shoot(app, "9-light-and-dark-picks-light")
        XCTAssertGreaterThanOrEqual(contrast(try tileColor(of: mine, in: app), white), 4.5, "a nearly white pick in light mode")
        XCTAssertGreaterThanOrEqual(contrast(try tileColor(of: group, in: app), white), 12, "a black pick in light mode is drawn as picked")
        XCUIDevice.shared.appearance = .dark
        let turnedDark = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in ((try? self.tileColor(of: mine, in: app)).map { self.contrast($0, night) } ?? 0) >= 12 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [turnedDark], timeout: 15), .completed, "a nearly white pick in dark mode is drawn as picked")
        shoot(app, "9-light-and-dark-picks-dark")
        XCTAssertGreaterThanOrEqual(contrast(try tileColor(of: group, in: app), night), 4.5, "a black pick in dark mode")
    }

    /// Intent (issue #1270): the colours' names, which VoiceOver reads, are in the person's language.
    func testVoiceOverReadsTheColoursInDutch() {
        let app = launch(state: "groups=2", extra: ["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL"])
        let mine = library("Mine", in: app)
        XCTAssertTrue(mine.appears(within: 15))
        openIconAndColor(of: mine, in: app, named: "Icoon en kleur")
        let names = [
            "green": "Groen", "teal": "Blauwgroen", "sky": "Hemelsblauw", "indigo": "Indigo", "violet": "Violet", "berry": "Bessenrood",
            "gold": "Goud", "earth": "Aardebruin", "gray": "Grijs", "any": "Elke kleur",
        ]
        for (color, name) in names { XCTAssertEqual(app.buttons["look-color-\(color)"].label, name) }
        shoot(app, "10-look-sheet-dutch")
    }

    /// Intent (issue #1270, the owner's answer "A Settings list, and holding a library" and "Those nine, plus any color you like"):
    /// holding a library on Library's home opens its icon and colour; a saved pick, a colour of one's own included, shows in the sheet and
    /// on the row's tile, and the original look is one tap away.
    func testHoldingALibraryGivesItAnIconAndAnyColorAndItsOriginalLookBack() throws {
        let app = launch(state: "groups=2")
        let songbook = library("Starter", in: app)
        XCTAssertTrue(songbook.appears(within: 15), "the Songbook is one of the libraries")
        let original = try tileColor(of: songbook, in: app)

        openIconAndColor(of: songbook, in: app)
        XCTAssertTrue(app.buttons["look-color-sky"].isSelected, "the Songbook starts sky")
        XCTAssertFalse(app.buttons["look-original"].exists, "it wears its original look already")
        app.buttons["look-color-gray"].tap()
        app.buttons["look-icon-bookmark"].tap()
        app.buttons["look-cancel"].tap()
        XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 5), "Cancel closes the sheet")
        XCTAssertTrue(ScreenColors.alike(try tileColor(of: songbook, in: app), original), "Cancel changed the tile")

        openIconAndColor(of: songbook, in: app)
        app.buttons["look-icon-bookmark"].tap()
        app.buttons["look-color-any"].tap()
        pickAColorOfTheirOwn(in: app)
        XCTAssertTrue(app.buttons["look-color-any"].isSelected, "the picked colour is the sheet's")
        shoot(app, "7-look-sheet-any-color")
        app.buttons["look-save"].tap()
        XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 5), "Save closes the sheet")
        shoot(app, "8-look-saved")
        let own = try tileColor(of: songbook, in: app)
        XCTAssertFalse(ScreenColors.alike(own, original), "the tile on Library's home did not change colour")

        openIconAndColor(of: songbook, in: app)
        XCTAssertTrue(app.buttons["look-color-any"].isSelected && app.buttons["look-icon-bookmark"].isSelected, "the saved pick is the one shown")
        app.buttons["look-original"].tap()
        app.buttons["look-save"].tap()
        XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(ScreenColors.alike(try tileColor(of: songbook, in: app), original), "the original look is not back")
        app.terminate()
    }

    private func openIconAndColor(of row: XCUIElement, in app: XCUIApplication, named name: String = "Icon and color") {
        row.press(forDuration: 1.2)
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.appears(within: 5), "holding a library offers Icon and color")
        item.tap()
        XCTAssertTrue(app.buttons["look-save"].appears(within: 5), "Icon and color did not open")
    }

    /// Taps `spot` on the system picker's grid, then closes the picker. The grid's top row goes from white on the left to black on the right.
    /// UIKit names the grid "Color Spectrum".
    private func pickAColorOfTheirOwn(at spot: CGVector = CGVector(dx: 0.12, dy: 0.5), in app: XCUIApplication) {
        let picker = app.otherElements["UIColorPickerView"].firstMatch
        let close = picker.buttons.matching(NSPredicate(format: "label ==[c] 'close'")).firstMatch
        XCTAssertTrue(close.appears(within: 10), "Any color did not open a colour picker with a Close button: \(app.debugDescription)")
        picker.otherElements["Color Spectrum"].firstMatch.coordinate(withNormalizedOffset: spot).tap()
        shoot(app, "7-any-color-picker")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "the colour picker did not close")
    }

    /// The colour of the tile at the row's left edge, read just inside the tile's own left edge where no icon reaches.
    private func tileColor(of row: XCUIElement, in app: XCUIApplication) throws -> [Int] {
        app.waitUntilIdle()
        let colors = try ScreenColors(app.screenshot(), of: app)
        return colors.color(at: CGPoint(x: row.frame.minX + 16 + 4, y: row.frame.midY))
    }

    func testPlayingAloneOpensStraightOnMine() {
        let app = launch(state: nil)
        // A fresh store has no account yet: the first run asks how the person plays, which this test skips by choosing Just me.
        if app.buttons["Get started"].appears(within: 5) {
            app.buttons["Get started"].tap()
            app.buttons["choice-just-me"].tap()
            app.buttons["instrument-skip"].tap()
            app.tabBars.buttons["Library"].tap()
        }
        XCTAssertTrue(app.buttons["A to Z"].appears(within: 15), "Just me opens on Mine, not the home")
        XCTAssertFalse(app.textFields["Search all libraries"].exists)
        app.terminate()
    }
}
