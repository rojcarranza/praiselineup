// Moved from ios/README.md, where this suite was described (README line 99):
//
// a song found by any of the iPad Library's searches opening with its dock in reach and no keys over it, the search's
// keys put away, and the song open beside the search of every library tinted across its whole row, its library's tile
// included, inside the card's edges, read from a picture of it (`PadLibrarySearchUITests`)

import XCTest

/// Intent (issue #1074): on an iPad, a song opened from a Library search leaves the song's dock (Key, Capo, Click, Lyrics, Display) usable
/// without first hiding the keyboard. The Library and its search stay beside the song, so the keys stayed up over the dock and a tap on Click
/// landed nowhere. An iPhone's song page replaces the Library, and the keys go with it, so iPad only.
final class PadLibrarySearchUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "an iPhone's song page replaces the Library and its keys")
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        let base = [
            "-plRoute", "library", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light", "-showStarterSongs", "1",
            "-plSilentAudio",
        ]
        app.launchArguments = base + extra
        app.launch()
        return app
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Types `words` into `search`, taps the starter song `id` it finds, and photographs the song once its keys have had time to go.
    /// Returns whether they went.
    private func open(_ id: String, typing words: String, into search: XCUIElement, in app: XCUIApplication, shot: String) -> Bool {
        XCTAssertTrue(search.waitForExistence(timeout: 15), "the Library has no search")
        search.tap()
        search.typeText(words)
        let song = app.descendants(matching: .any)["song-\(id)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 10), "the search did not find \(id)")
        // Without keys up while typing, the song would open with no keys over its dock however the Library behaved.
        XCTAssertTrue(app.keyboards.firstMatch.exists, "no keys came up for the search")
        song.tap()
        XCTAssertTrue(app.buttons["Click"].waitForExistence(timeout: 10), "\(id) did not open")
        let keysGone = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        shoot(shot)
        return keysGone
    }

    /// Taps the dock's Click and returns whether the click started at `tempo`.
    private func clickStarts(at tempo: Int, in app: XCUIApplication) -> Bool {
        app.buttons["Click"].tap()
        // While the click plays, the dock's Click shows its tempo. The bar's Stop click hides 3 s after the count-in, so a later step can miss it.
        return app.buttons["Click, \(tempo)"].waitForExistence(timeout: 5)
    }

    func testASongFoundInTheLibrarySearchOpensWithItsDockInReach() {
        let app = launch()
        XCTAssertTrue(app.openLibrary("Starter"), "the Songbook library opens")
        let opened = open("mighty-fortress", typing: "Mighty", into: app.librarySearch, in: app, shot: "library-search-song")
        XCTAssertTrue(opened, "the keys stayed up over the song's dock")
        XCTAssertTrue(clickStarts(at: 84, in: app), "a tap on the dock's Click did not start the click")
        app.terminate()
    }

    /// The libraries-first Library (PLS-765) has two searches: one across every library on its first screen, and one in each library. A person
    /// in one group opens straight on that group's library, so this one is in two.
    private func launchLibrariesFirst() -> XCUIApplication { launch(["-plState", "groups=2"]) }

    private func searchOfEveryLibrary(in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search all libraries'")).firstMatch
    }

    func testASongFoundInTheSearchOfEveryLibraryOpensWithItsDockInReach() {
        let app = launchLibrariesFirst()
        let opened = open("mighty-fortress", typing: "Mighty", into: searchOfEveryLibrary(in: app), in: app, shot: "every-library-search-song")
        XCTAssertTrue(opened, "the keys stayed up over the song's dock")
        XCTAssertTrue(clickStarts(at: 84, in: app), "a tap on the dock's Click did not start the click")
        app.terminate()
    }

    /// Intent (issue #1100): the song open beside a search of every library is tinted across its whole row, the tile of its library at the
    /// row's end included, inside the card's edges. The tint stopped before the tile, in a box whose rounded corners left the card's white in
    /// the row's corners.
    func testTheSongOpenBesideTheSearchOfEveryLibraryIsTintedAcrossItsWholeRow() throws {
        let app = launchLibrariesFirst()
        _ = open("mighty-fortress", typing: "Mighty", into: searchOfEveryLibrary(in: app), in: app, shot: "every-library-search-tint")
        let row = app.descendants(matching: .any)["song-mighty-fortress"].firstMatch.frame
        let shut = app.descendants(matching: .any)["song-a-great-and-mighty-wonder"].firstMatch.frame
        // See all fills the card's width; a song's button stops short of it by the tile of its library.
        let card = app.descendants(matching: .any)["see-all-Starter"].firstMatch.frame
        let picture = try ScreenColors(XCUIScreen.main.screenshot(), of: app)
        let reading = picture.rowTint(
            row, from: card.minX, to: card.maxX, shut: shut, alsoInside: [("beside its library's tile", CGPoint(x: card.maxX - 4, y: row.midY))])
        XCTAssertTrue(reading.tinted, "the open song's row has no tint")
        XCTAssertEqual(reading.untinted, [], "the open song's row is not tinted at these spots")
        XCTAssertEqual(reading.spilled, [], "the open song's tint spills out of the card")
        app.terminate()
    }

    /// See all opens the Songbook with the words typed so far in its own search, which the person then narrows.
    func testASongFoundInOneLibrarysSearchOpensWithItsDockInReach() {
        let app = launchLibrariesFirst()
        let everyLibrary = searchOfEveryLibrary(in: app)
        XCTAssertTrue(everyLibrary.waitForExistence(timeout: 15), "the Library opens on no search of every library")
        everyLibrary.tap()
        everyLibrary.typeText("Mighty")
        let seeAll = app.descendants(matching: .any)["see-all-Starter"].firstMatch
        XCTAssertTrue(seeAll.waitForExistence(timeout: 10), "the Songbook's Mighty songs end with no See all")
        seeAll.tap()
        let songbook = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search Songbook'")).firstMatch
        let opened = open("i-sing-the-mighty-power-of-god", typing: " Power", into: songbook, in: app, shot: "songbook-search-song")
        XCTAssertTrue(opened, "the keys stayed up over the song's dock")
        XCTAssertTrue(clickStarts(at: 100, in: app), "a tap on the dock's Click did not start the click")
        app.terminate()
    }
}
