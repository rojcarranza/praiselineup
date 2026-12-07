import XCTest

/// Intent (PLS-765, the approved plan from PLS-764): with its switch on, Library opens on the person's libraries with one search across
/// them; a library opens on its own songs with a way back; a person alone opens on Mine. With PL_SHOTS_DIR set each step is photographed.
final class LibraryHomeUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // Landscape keeps the iPad's sidebar on screen, where the libraries sit. Each test turns the iPad upright again: the suites that
        // run after this one on the same iPad expect it upright, and left on its side it failed the theme, line note and server church suites.
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        }
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func launch(state: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "library", "-plResetStore", "-plServer", "http://127.0.0.1:9", "-smallestTextSize", "14", "-appearance", "Light",
                               "-showStarterSongs", "1", "-plLibraryHome"]
        if let state { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(isPad ? "ipad" : "iphone").png"))
    }

    private func library(_ id: String, in app: XCUIApplication) -> XCUIElement {
        isPad ? app.descendants(matching: .any)["sidebar-library-\(id)"].firstMatch : app.descendants(matching: .any)["library-\(id)"].firstMatch
    }

    func testTwoGroupsOpenOnTheirLibrariesAndEachLibraryOpensAndComesBack() {
        let app = launch(state: "groups=2")
        XCTAssertTrue(app.textFields["Search all libraries"].waitForExistence(timeout: 15) || isPad, "Library opens on the home with one search across libraries")
        let mine = library("Mine", in: app)
        if isPad { shoot(app, "0-pad-home") }
        XCTAssertTrue(mine.waitForExistence(timeout: 10), "Mine is one of the libraries")
        XCTAssertTrue(library("Starter", in: app).exists, "the Songbook is one of them while its switch is on")
        shoot(app, "1-home")

        mine.tap()
        XCTAssertTrue(app.buttons["A to Z"].waitForExistence(timeout: 10), "a library opens on its own list")
        XCTAssertTrue(app.buttons["Recently added"].exists)
        if !isPad { XCTAssertTrue(app.buttons["library-back"].exists, "a way back to the libraries") }
        shoot(app, "2-mine")

        let starter = library("Starter", in: app)
        if isPad { starter.tap() } else { app.buttons["library-back"].tap(); starter.tap() }
        XCTAssertTrue(app.buttons["A to Z"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["A"].waitForExistence(timeout: 5), "A to Z puts songs under their first letter")
        shoot(app, "3-songbook-a-to-z")
        app.buttons["Recently added"].tap()
        shoot(app, "4-songbook-recently-added")
        app.terminate()
    }

    func testOneSearchReadsEveryLibraryAndSeeAllOpensTheLibraryWithTheSearchKept() {
        let app = launch(state: "groups=2")
        let search = app.textFields["Search all libraries"]
        XCTAssertTrue(search.waitForExistence(timeout: 15), "the home has one search for every library")
        search.tap()
        search.typeText("a")
        let seeAll = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'see-all-'")).firstMatch
        XCTAssertTrue(seeAll.waitForExistence(timeout: 10), "a library with more than four matches ends its songs with See all")
        shoot(app, "5-search")
        seeAll.tap()
        XCTAssertTrue(app.buttons["A to Z"].waitForExistence(timeout: 10), "See all opens that library")
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value BEGINSWITH 'a'")).count, 1, "its search keeps what was typed")
        app.terminate()
    }

    /// Intent (issue #1083): on an iPad, a tap on the search of a library its sidebar row opened gives that search the keys.
    func testALibraryOpenedFromItsSidebarRowTakesTypingInItsSearch() throws {
        try XCTSkipIf(!isPad, "only the iPad lists the libraries in a sidebar")
        let app = launch(state: "groups=2")
        let songbook = library("Starter", in: app)
        XCTAssertTrue(songbook.waitForExistence(timeout: 15), "the Songbook is one of the sidebar's libraries")
        songbook.tap()
        let search = app.textFields["Search Songbook"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "the Songbook opens on its own search")
        search.tap()
        let keys = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        shoot(app, "6-songbook-search-from-sidebar")
        XCTAssertTrue(keys, "a tap on the Songbook's search brought up no keys")
        search.typeText("Mighty")
        XCTAssertEqual(search.value as? String, "Mighty", "the Songbook's search took no typing")
        app.terminate()
    }

    func testPlayingAloneOpensStraightOnMine() {
        let app = launch(state: nil)
        // A fresh store has no account yet: the first run asks how the person plays, which this test skips by choosing Just me.
        if app.buttons["Get started"].waitForExistence(timeout: 5) {
            app.buttons["Get started"].tap()
            app.buttons["choice-just-me"].tap()
            app.buttons["instrument-skip"].tap()
            app.tabBars.buttons["Library"].tap()
        }
        XCTAssertTrue(app.buttons["A to Z"].waitForExistence(timeout: 15), "Just me opens on Mine, not the home")
        XCTAssertFalse(app.textFields["Search all libraries"].exists)
        app.terminate()
    }
}
