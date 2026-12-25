// the song editor's Read this page, over a web address alone in the chart box (PLS-1190 pasted-link): a saved chord page
// read in a real web view gives the song the share panel would save, a page with no chords and a page that does not load
// say so and give no song, and an address typed into the box is replaced only by the person's tap (`PageLinkReadingTests`)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1190, "Read this page"): when the chart box holds only a web address, the page is read on the device with the share panel's own
/// reader, filling the title and the chart box; without a connection, or with no chords on the page, the person is told and the address stays.
/// Pages are the saved ones of `SharedPageTests`; a link that cannot connect is the address of a port nothing listens on.
@MainActor
final class PageLinkReadingTests: XCTestCase {
    private static let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func fixture(_ name: String) throws -> String {
        try String(contentsOf: Self.sources.appendingPathComponent("Fixtures/\(name).html"), encoding: .utf8)
    }

    private func script() throws -> String {
        let url = Self.sources.deletingLastPathComponent().appendingPathComponent("PraiseLineupShare/SharePage.js")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func read(_ name: String) async throws -> Result<Song, ShareImport.Problem> {
        let source = SharedPageWebView.Source.html(try fixture(name), baseURL: URL(string: "https://chords.example/amazing-grace"))
        return await PageLinkReading.read(source, script: try script())
    }

    func testAChordPageGivesTheSongItShows() async throws {
        let song = try await read("chord-page-amazing-grace").get()
        XCTAssertEqual(song.title, "Amazing Grace")
        XCTAssertEqual(song.artist, "John Newton")
        XCTAssertEqual(song.key, "G", "the page's data-key")
        XCTAssertTrue(song.chordPro.contains("[G]Amazing"))
        XCTAssertFalse(song.chordPro.contains("Related songs"), "the page's menus stay out")
    }

    /// The fault a pass on the Amazing Grace page cannot show: it states G, which is also the editor's default key.
    func testAPageThatStatesNoKeyGivesTheKeyOfItsFirstChord() async throws {
        let song = try await read("chord-page-in-d").get()
        XCTAssertEqual(song.title, "Holy, Holy, Holy")
        XCTAssertEqual(song.key, "D")
        var draft = SongEditorDraft()
        draft.text = "https://chords.example/holy"
        draft.fill(from: song, replacing: "https://chords.example/holy")
        XCTAssertEqual(draft.key, "D", "the editor takes the song's key, not its own default of G")
        XCTAssertEqual(draft.reading.kind, .chords(count: 9, notation: .brackets))
    }

    func testAPageWithNoChordsGivesNoSong() async throws {
        let result = try await read("chord-page-no-chords")
        XCTAssertEqual(result.failure, .noChords)
    }

    func testALinkThatCannotConnectNeedsAConnection() async throws {
        let result = await PageLinkReading.read(.link(try XCTUnwrap(URL(string: "http://127.0.0.1:1/song"))), script: try script())
        XCTAssertEqual(result.failure, .needsConnection)
    }

    /// The whole path of the editor's button: the typed address, the page read, the box and title filled, nothing else touched.
    func testTheTypedAddressIsReplacedByThePageOnlyAfterATap() async throws {
        let address = "https://chords.example/amazing-grace"
        var draft = SongEditorDraft()
        draft.text = address
        var link = PageLinkRead()
        XCTAssertEqual(draft.reading.kind, .webAddress)
        XCTAssertEqual(draft.text, address, "nothing reads the page until the person taps")

        guard case .read(let url) = try XCTUnwrap(link.handle(.tap(text: draft.text)).first) else { return XCTFail("a tap reads the link") }
        XCTAssertEqual(url.absoluteString, address)
        let result = try await read("chord-page-amazing-grace")
        for case .fill(let song, let typed) in link.handle(.finished(address: address, result)) { draft.fill(from: song, replacing: typed) }

        XCTAssertEqual(draft.title, "Amazing Grace")
        XCTAssertEqual(draft.writers, "John Newton")
        XCTAssertEqual(draft.reading.kind, .chords(count: 30, notation: .brackets))
        XCTAssertFalse(draft.text.contains("https://"))
        XCTAssertEqual(link.phase, .idle)
    }
}

extension Result {
    fileprivate var failure: Failure? { if case .failure(let failure) = self { failure } else { nil } }
}
