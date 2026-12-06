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
        app.launchArguments = ["-plRoute", "library", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light",
                               "-showStarterSongs", "1", "-plSilentAudio"] + extra
        app.launch()
        return app
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Types `words` into `search`, taps the starter song `id` it finds, and starts the click from that song's dock at the song's `tempo`.
    private func open(_ id: String, tempo: Int, typing words: String, into search: XCUIElement, in app: XCUIApplication, shot: String) {
        XCTAssertTrue(search.waitForExistence(timeout: 15), "the Library has no search")
        search.tap()
        search.typeText(words)
        let song = app.descendants(matching: .any)["song-\(id)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 10), "the search did not find \(id)")
        // Without keys up while typing, the song would open with no keys over its dock however the Library behaved.
        XCTAssertTrue(app.keyboards.firstMatch.exists, "no keys came up for the search")
        song.tap()
        let click = app.buttons["Click"]
        XCTAssertTrue(click.waitForExistence(timeout: 10), "\(id) did not open")
        let keysGone = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        shoot(shot)
        XCTAssertTrue(keysGone, "the keys stayed up over the song's dock")
        click.tap()
        // While the click plays, the dock's Click shows its tempo. The bar's Stop click hides 3 s after the count-in, and now and then the
        // keys going down leave XCTest waiting 60 s before and after each later step (ios/README.md), so by then it has gone.
        XCTAssertTrue(app.buttons["Click, \(tempo)"].waitForExistence(timeout: 5), "a tap on the dock's Click did not start the click")
    }

    func testASongFoundInTheLibrarySearchOpensWithItsDockInReach() {
        let app = launch()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Title, artist or key'")).firstMatch
        open("mighty-fortress", tempo: 84, typing: "Mighty", into: search, in: app, shot: "library-search-song")
        app.terminate()
    }

    /// The libraries-first Library (PLS-765) has two searches: one across every library on its first screen, and one in each library. A person
    /// in one group opens straight on that group's library, so this one is in two.
    private func launchLibrariesFirst() -> XCUIApplication { launch(["-plLibraryHome", "-plState", "groups=2"]) }

    private func searchOfEveryLibrary(in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search all libraries'")).firstMatch
    }

    func testASongFoundInTheSearchOfEveryLibraryOpensWithItsDockInReach() {
        let app = launchLibrariesFirst()
        open("mighty-fortress", tempo: 84, typing: "Mighty", into: searchOfEveryLibrary(in: app), in: app, shot: "every-library-search-song")
        app.terminate()
    }

    /// See all opens the Songbook with the words typed so far in its own search, which the person then narrows. On its side: upright, and
    /// after a sidebar tap or with a song open, a library's own search takes no tap from this test, with or without this test's fix.
    func testASongFoundInOneLibrarysSearchOpensWithItsDockInReach() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchLibrariesFirst()
        let everyLibrary = searchOfEveryLibrary(in: app)
        XCTAssertTrue(everyLibrary.waitForExistence(timeout: 15), "the Library opens on no search of every library")
        everyLibrary.tap()
        everyLibrary.typeText("Mighty")
        let seeAll = app.descendants(matching: .any)["see-all-Starter"].firstMatch
        XCTAssertTrue(seeAll.waitForExistence(timeout: 10), "the Songbook's Mighty songs end with no See all")
        seeAll.tap()
        let songbook = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search Songbook'")).firstMatch
        open("i-sing-the-mighty-power-of-god", tempo: 100, typing: " Power", into: songbook, in: app, shot: "songbook-search-song")
        app.terminate()
    }
}
