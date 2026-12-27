// `ArtistReleasesTests` covers reading the artists from the songs' artist lines (band names kept whole, "Traditional"
// left out, most songs first, at most 12), asking by the whole name before a joint credit's pieces of two or more
// words, the last 90 days newest first with an album kept over its later single, the catalog artist of the same name
// only, and one artist failing not hiding the rest, against a stand-in catalog; `NewReleasesUITests` launches with
// `-plState appleMusic=demo,artistSong=1` and checks that the sheet under This Sunday's setlist lists the recent
// single for each writer and leaves the old album out, photographing it into `PL_SHOTS_DIR`.

import XCTest

@testable import Domain
@testable import PraiseLineup

/// PRD 6.3 "New releases from the artists in your group's songs (Apple Music API)": a group sees what its artists released lately. A stand-in
/// plays Apple Music's catalog; the real one needs a device with Apple Music.
@MainActor
final class ArtistReleasesTests: XCTestCase {
    final class FakeCatalog: AppleMusicReleases {
        var byArtist: [String: [ArtistRelease]] = [:]
        var broken: Set<String> = []
        var asked: [String] = []
        func releases(ofArtist name: String) async throws -> [ArtistRelease] {
            asked.append(name)
            if broken.contains(name) { throw URLError(.notConnectedToInternet) }
            return byArtist[name] ?? []
        }
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func release(_ id: String, _ title: String, _ artist: String, daysAgo: Double, _ kind: ArtistRelease.Kind = .album) -> ArtistRelease {
        ArtistRelease(id: id, title: title, artist: artist, date: now.addingTimeInterval(-86_400 * daysAgo), kind: kind, url: nil)
    }
    private func song(_ id: String, _ artist: String) -> Song { Song(id: id, title: id, artist: artist, key: "G", time: "4/4", bpm: 72, chordPro: "") }

    func testArtistLineSplitsWritersAndSkipsTraditional() {
        XCTAssertEqual(ArtistReleases.names(in: "Chris Tomlin, Louie Giglio; Matt Redman"), ["Chris Tomlin", "Louie Giglio", "Matt Redman"])
        XCTAssertEqual(ArtistReleases.names(in: "Brooke Ligertwood feat. Brandon Lake"), ["Brooke Ligertwood", "Brandon Lake"])
        XCTAssertEqual(ArtistReleases.names(in: "Elevation Worship featuring Chris Brown"), ["Elevation Worship", "Chris Brown"])
        XCTAssertEqual(ArtistReleases.names(in: "Traditional"), [])
        XCTAssertEqual(ArtistReleases.names(in: "Phil Wickham, phil wickham"), ["Phil Wickham"])
    }

    /// Band names hold "&" and "and": "Shane & Shane" is one artist, not a musician called Shane, and "Featherstone" is not "feat." anything.
    func testBandNamesStayWhole() {
        XCTAssertEqual(ArtistReleases.names(in: "Shane & Shane"), ["Shane & Shane"])
        XCTAssertEqual(ArtistReleases.names(in: "for KING & COUNTRY, Hillsong Young & Free"), ["for KING & COUNTRY", "Hillsong Young & Free"])
        XCTAssertEqual(ArtistReleases.names(in: "Featherstone"), ["Featherstone"])
        XCTAssertEqual(ArtistReleases.pieces(of: "Matt Maher & Jenn Johnson"), ["Matt Maher", "Jenn Johnson"])
        XCTAssertEqual(ArtistReleases.pieces(of: "Matt Maher & Friends"), ["Matt Maher"])
        XCTAssertEqual(ArtistReleases.pieces(of: "Jesus Culture with Kim"), ["Jesus Culture"])
        XCTAssertEqual(ArtistReleases.pieces(of: "Shane & Shane"), [])
        XCTAssertEqual(ArtistReleases.pieces(of: "Chris Tomlin"), [])
        XCTAssertEqual(
            ArtistReleases.artists(in: [song("a", "Shane & Shane"), song("b", "Shane & Shane feat. Phil Wickham")]), ["Shane & Shane", "Phil Wickham"])
    }

    func testLoaderAsksForTheWholeNameBeforeItsPieces() async throws {
        let catalog = FakeCatalog()
        catalog.byArtist["Shane & Shane"] = [release("ss", "Psalms", "Shane & Shane", daysAgo: 4)]
        catalog.byArtist["Matt Redman"] = [release("mr", "Gratitude", "Matt Redman", daysAgo: 6)]
        let result = try await NewReleasesLoader(source: catalog, now: now).load(artists: ["Shane & Shane", "Louie Giglio & Matt Redman"])
        XCTAssertEqual(result.releases.map(\.id), ["ss", "mr"])
        XCTAssertEqual(catalog.asked, ["Shane & Shane", "Louie Giglio & Matt Redman", "Louie Giglio", "Matt Redman"])
    }

    func testLoaderNeverAsksForAOneWordPiece() async throws {
        let catalog = FakeCatalog()
        catalog.byArtist["Friends"] = [release("other", "Somebody Else", "Friends", daysAgo: 2)]
        catalog.byArtist["Matt Maher"] = [release("mm", "Lightning", "Matt Maher", daysAgo: 8)]
        let result = try await NewReleasesLoader(source: catalog, now: now).load(artists: ["Matt Maher & Friends"])
        XCTAssertEqual(result.releases.map(\.id), ["mm"])
        XCTAssertEqual(catalog.asked, ["Matt Maher & Friends", "Matt Maher"])
    }

    func testArtistsAreRankedByHowManySongsTheyHave() {
        let songs = [
            song("a", "Chris Tomlin"), song("b", "Matt Redman, Chris Tomlin"), song("c", "Traditional"), song("d", "Matt Redman"), song("e", "Zed Band"),
        ]
        XCTAssertEqual(ArtistReleases.artists(in: songs), ["Chris Tomlin", "Matt Redman", "Zed Band"])
    }

    func testOnlyAskedAboutTheTopArtists() {
        let songs = (0..<20).map { song("s\($0)", "Artist \(String(format: "%02d", $0))") }
        XCTAssertEqual(ArtistReleases.artists(in: songs).count, ArtistReleases.artistLimit)
    }

    func testRecentKeepsOnlyTheLast90DaysNewestFirstWithoutRepeats() {
        let all = [
            release("old", "Old", "A", daysAgo: 200), release("mid", "Mid", "A", daysAgo: 60), release("new", "New", "A", daysAgo: 3),
            release("new", "New", "A", daysAgo: 3), release("same-single", "New", "A", daysAgo: 3, .single),
            release("future", "Later", "A", daysAgo: -60), release("next-week", "Soon", "A", daysAgo: -3),
        ]
        XCTAssertEqual(ArtistReleases.recent(all, now: now).map(\.id), ["new", "mid"])
    }

    func testAnAlbumStaysWhenItsSingleComesOutLater() {
        let all = [
            release("psalms-album", "Psalms", "Shane & Shane", daysAgo: 60), release("psalms-radio", "Psalms", "Shane & Shane", daysAgo: 10, .single),
            release("other", "Other Song", "Shane & Shane", daysAgo: 30, .single),
        ]
        XCTAssertEqual(ArtistReleases.recent(all, now: now).map(\.id), ["other", "psalms-album"])
    }

    func testCatalogArtistMustHaveTheSameName() {
        XCTAssertEqual(ArtistReleases.sameArtist(["Hillsong United", "Hillsong Worship"], as: "hillsong worship"), 1)
        XCTAssertNil(ArtistReleases.sameArtist(["Hillsong United"], as: "Hillsong"))
    }

    func testLoaderListsNewReleasesAndOneFailureDoesNotHideTheRest() async throws {
        let catalog = FakeCatalog()
        catalog.byArtist["A"] = [release("a1", "Fresh", "A", daysAgo: 5), release("a0", "Dusty", "A", daysAgo: 300)]
        catalog.broken = ["B"]
        let result = try await NewReleasesLoader(source: catalog, now: now).load(artists: ["A", "B"])
        XCTAssertEqual(result.releases.map(\.id), ["a1"])
        XCTAssertEqual(result.failed, 1)
        XCTAssertEqual(catalog.asked, ["A", "B"])
    }

    func testLoaderFailsWhenEveryArtistFails() async {
        let catalog = FakeCatalog()
        catalog.broken = ["A", "B"]
        do {
            _ = try await NewReleasesLoader(source: catalog, now: now).load(artists: ["A", "B"])
            XCTFail("expected a failure")
        } catch {}
    }
}
