// a chord page shared from Safari or Chrome read as the song it shows, in a real web view: the title and artist from
// the page title, the key the page states, every section and chord placed, the block with the most chord lines, a
// selection read in place of the page, a link read the way Chrome shares it, the page's cookies kept nowhere, shared text, and a page with no chords
// giving no song, from a saved chord page of a public-domain hymn in `PraiseLineupTests/Fixtures` (`SharedPageTests`)

import WebKit
import XCTest

@testable import PraiseLineup

/// Intent (PLS-649, "Import a chord page shared from Safari or Chrome"): a chord page shared to PraiseLineup becomes the song the page shows,
/// read the way the song editor reads pasted text: the title and artist from the page's own title, the key the page states, every
/// section and chord placed, and none of the page's menus, related songs or lyrics-only copy. The fixture is a saved chord page in the layout of
/// the chord sites people share, holding a hymn in the public domain. `SharePage.js` runs in a real web view, as it does in Safari.
@MainActor
final class SharedPageTests: XCTestCase {
    private static let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func fixture(_ name: String) throws -> String {
        try String(contentsOf: Self.sources.appendingPathComponent("Fixtures/\(name).html"), encoding: .utf8)
    }

    private func script() throws -> String {
        let url = Self.sources.deletingLastPathComponent().appendingPathComponent("PraiseLineupShare/SharePage.js")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func page(_ name: String) async throws -> SharedPage {
        try await SharedPageWebView.read(.html(try fixture(name), baseURL: URL(string: "https://chords.example/amazing-grace")), script: try script())
    }

    func testAChordPageBecomesTheSongItShows() async throws {
        let read = try await page("chord-page-amazing-grace")
        let candidate = try XCTUnwrap(read.candidate())
        XCTAssertTrue(candidate.isComplete, "\(candidate.problems)")
        let song = try XCTUnwrap(candidate.song)
        XCTAssertEqual(song.title, "Amazing Grace")
        XCTAssertEqual(song.artist, "John Newton")
        // The page states G for its chords; the first chord on the page is D, which is what pasting the text into the song editor would have taken.
        XCTAssertEqual(song.key, "G")
        XCTAssertEqual(candidate.sectionCount, 3, "Intro, Verse 1 and Verse 2")
        XCTAssertEqual(candidate.chordCount, 30, "2 in the intro and 14 in each verse, every one over its words")
        // The menu, the related songs and the page's lyrics-only copy stay out: each line of the words is in the song once.
        XCTAssertFalse(song.chordPro.contains("Related songs"))
        XCTAssertFalse(song.chordPro.contains("Worship leaders"))
        let words = song.chordPro.replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        XCTAssertEqual(words.components(separatedBy: "how sweet the sound").count - 1, 1)
        XCTAssertTrue(song.chordPro.contains("[G]Amazing"), "a chord stands over the syllable it was above")
    }

    func testTheSameLinkReadInAHiddenWebViewGivesTheSameSong() async throws {
        let html = try fixture("chord-page-amazing-grace")
        let link = try XCTUnwrap(URL(string: "data:text/html;base64,\(Data(html.utf8).base64EncodedString())"))
        let viaLink = try await SharedPageWebView.read(.link(link), script: try script())
        let direct = try await page("chord-page-amazing-grace")
        XCTAssertEqual(viaLink.blocks, direct.blocks)
        XCTAssertEqual(viaLink.candidate()?.song?.chordPro, direct.candidate()?.song?.chordPro)
    }

    /// Intent (docs/PRIVACY-POLICY.md, "Cookies": "the site may set its own cookies, which the app does not keep").
    func testACookieThePageSetsIsNotKept() async throws {
        let name = "visitor-\(UUID().uuidString)"
        let html =
            "<html><head><title>none</title></head><body><script>document.cookie = '\(name)=7; max-age=86400';"
            + "document.title = document.cookie;</script></body></html>"
        let page = try await SharedPageWebView.read(.html(html, baseURL: URL(string: "https://chords.example/amazing-grace")), script: try script())
        XCTAssertTrue(page.title.contains(name), "the page set its cookie: \(page.title)")
        let kept = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        XCTAssertFalse(kept.contains { $0.name == name })
    }

    func testAPageWithoutChordsGivesNoSong() async throws {
        let page = try await page("chord-page-no-chords")
        XCTAssertNil(page.candidate(), "a block of ordinary text is not a chord chart")
    }

    func testTextSelectedOnThePageIsReadInsteadOfThePage() async throws {
        var page = try await page("chord-page-amazing-grace")
        page.selection = "G       D\nSweet sounds\nC       G\nAmazing"
        XCTAssertEqual(page.source?.text, page.selection)
        XCTAssertEqual(page.candidate()?.chordCount, 4)
        page.selection = "Just some words with no chords"
        XCTAssertNil(page.source, "a selection with no chord is not replaced by the page: the person chose it")
    }

    func testSharedTextIsReadAsPasteChordsAndLyricsReadsIt() throws {
        let text = "Amazing Grace\nJohn Newton\nKey: G\n\nVerse 1\nG        C      G\nAmazing grace, how sweet\n"
        let candidate = try XCTUnwrap(SharedPage(sharedText: text).candidate())
        XCTAssertEqual(candidate.song?.title, "Amazing Grace")
        XCTAssertEqual(candidate.song?.key, "G")
    }

    func testThePageTitleSplitsIntoSongAndArtist() {
        func read(_ title: String, url: String = "https://pnwchords.com/way-maker") -> [String] {
            var page = SharedPage()
            page.title = title
            page.url = url
            let (song, artist) = page.titleAndArtist
            return [song, artist]
        }
        XCTAssertEqual(read("Way Maker - Leeland/ Sinach"), ["Way Maker", "Leeland/ Sinach"])
        XCTAssertEqual(read("Way Maker Chords - Leeland | pnwchords.com"), ["Way Maker", "Leeland"])
        XCTAssertEqual(read("WAY MAKER CHORDS by Leeland @ Ultimate-Guitar.Com"), ["WAY MAKER", "Leeland"])
        XCTAssertEqual(read("Amazing Grace"), ["Amazing Grace", ""])
        XCTAssertEqual(read("Saved by Grace"), ["Saved by Grace", ""], "a title that holds the word by is not split")
        var details = SharedPage()
        details.title = "Amazing Grace"
        details.schemaName = "Amazing Grace"
        details.schemaArtist = "John Newton"
        XCTAssertEqual(details.titleAndArtist.artist, "John Newton", "a title that does not split takes the page's song details")
    }

    /// The fault: the page's whole text holds every block plus any other chord line (a key picker, a list of chords used), so it outscored the block.
    func testTheWholePageNeverBeatsABlockThatHasChords() {
        var page = SharedPage()
        page.blocks = [.init(text: "G   C\nOne\nD   G\nTwo", key: "D")]
        page.bodyText = "Menu\nG A B\nChords used\nG   C\nOne\nD   G\nTwo\nC D"
        XCTAssertEqual(page.source?.key, "D")
        XCTAssertEqual(page.source?.text, "G   C\nOne\nD   G\nTwo")
        page.blocks = [.init(text: "Only words", key: nil)]
        XCTAssertEqual(page.source?.text, page.bodyText, "with no chord in a block the page's text is read")
    }

    /// The fault: any "{" line in the block dropped the page's title and artist, so the song was named "Shared song" and the next one found it held.
    func testABlockWithSomeDirectivesStillTakesTheTitleAndArtistItLacks() throws {
        var page = SharedPage()
        page.title = "Way Maker - Leeland"
        page.blocks = [.init(text: "{c: Verse 1}\n[G]You are here", key: nil)]
        var song = try XCTUnwrap(page.candidate()?.song)
        XCTAssertEqual(song.title, "Way Maker")
        XCTAssertEqual(song.artist, "Leeland")
        page.blocks = [.init(text: "{title: Own Title}\n{c: Verse 1}\n[G]You are here", key: nil)]
        song = try XCTUnwrap(page.candidate()?.song)
        XCTAssertEqual(song.title, "Own Title", "a title the block states is kept")
        XCTAssertEqual(song.artist, "Leeland")
    }

    func testTheBlockWithTheMostChordLinesIsTheSong() {
        var page = SharedPage()
        page.blocks = [
            .init(text: "Monday to Friday\n9 to 5", key: nil),
            .init(text: "G   C\nOne\nD   G\nTwo", key: "D"),
            .init(text: "G\nOne\nTwo\nThree", key: "A"),
        ]
        XCTAssertEqual(page.source?.key, "D")
    }
}
