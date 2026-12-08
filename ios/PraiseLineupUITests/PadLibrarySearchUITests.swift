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
        // While the click plays, the dock's Click shows its tempo. The bar's Stop click hides 3 s after the count-in, and now and then the
        // keys going down leave XCTest waiting 60 s before and after each later step (ios/README.md), so by then it has gone.
        return app.buttons["Click, \(tempo)"].waitForExistence(timeout: 5)
    }

    func testASongFoundInTheLibrarySearchOpensWithItsDockInReach() {
        let app = launch()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Title, artist or key'")).firstMatch
        XCTAssertTrue(open("mighty-fortress", typing: "Mighty", into: search, in: app, shot: "library-search-song"), "the keys stayed up over the song's dock")
        XCTAssertTrue(clickStarts(at: 84, in: app), "a tap on the dock's Click did not start the click")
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
        // The row's padding, left of the song's words.
        let tint = picture.color(at: CGPoint(x: card.minX + 6, y: row.midY))
        XCTAssertFalse(ScreenColors.alike(tint, picture.color(at: CGPoint(x: card.minX + 6, y: shut.midY))), "the open song's row has no tint")
        let inside: [(String, CGPoint)] = [
            ("its top left corner", CGPoint(x: card.minX + 3, y: row.minY + 3)), ("its top right corner", CGPoint(x: card.maxX - 3, y: row.minY + 3)),
            ("its bottom left corner", CGPoint(x: card.minX + 3, y: row.maxY - 3)), ("its bottom right corner", CGPoint(x: card.maxX - 3, y: row.maxY - 3)),
            ("beside its library's tile", CGPoint(x: card.maxX - 4, y: row.midY)),
        ]
        let untinted = inside.filter { !ScreenColors.alike(picture.color(at: $0.1), tint) }.map(\.0)
        XCTAssertEqual(untinted, [], "the open song's row is not tinted at these spots")
        let outside: [(String, CGPoint)] = [
            ("left of the card", CGPoint(x: card.minX - 3, y: row.midY)), ("right of the card", CGPoint(x: card.maxX + 3, y: row.midY)),
        ]
        let spilled = outside.filter { ScreenColors.alike(picture.color(at: $0.1), tint) }.map(\.0)
        XCTAssertEqual(spilled, [], "the open song's tint spills out of the card")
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

/// A picture of the screen read one point at a time, at the pixel in the point's middle, as sRGB values from 0 to 255.
private struct ScreenColors {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    private let scale: CGFloat

    init(_ picture: XCUIScreenshot, of app: XCUIApplication) throws {
        let image = try XCTUnwrap(picture.image.cgImage)
        (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.pixels = pixels
        scale = CGFloat(width) / app.frame.width
    }

    func color(at point: CGPoint) -> [Int] {
        let x = min(max(Int(point.x * scale), 0), width - 1)
        let y = min(max(Int(point.y * scale), 0), height - 1)
        let i = (y * width + x) * 4
        return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])]
    }

    /// Within 4 of each other on every channel. The tint and the card's white differ by 35 on blue, the tint and the page by 16.
    static func alike(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 4 } }
}
