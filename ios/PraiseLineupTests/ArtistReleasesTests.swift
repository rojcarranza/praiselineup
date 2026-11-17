import XCTest
@testable import PraiseLineup

/// PRD 6.3 "New releases from artists in the church's library (Apple Music API)": a group sees what its artists released lately. A stand-in plays
/// Apple Music's catalog; the real one needs a device with Apple Music.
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
        XCTAssertEqual(ArtistReleases.names(in: "Chris Tomlin, Louie Giglio & Matt Redman"), ["Chris Tomlin", "Louie Giglio", "Matt Redman"])
        XCTAssertEqual(ArtistReleases.names(in: "Brooke Ligertwood feat. Brandon Lake"), ["Brooke Ligertwood", "Brandon Lake"])
        XCTAssertEqual(ArtistReleases.names(in: "Traditional"), [])
        XCTAssertEqual(ArtistReleases.names(in: "Phil Wickham and phil wickham"), ["Phil Wickham"])
    }

    func testArtistsAreRankedByHowManySongsTheyHave() {
        let songs = [song("a", "Chris Tomlin"), song("b", "Matt Redman, Chris Tomlin"), song("c", "Traditional"), song("d", "Matt Redman"), song("e", "Zed Band")]
        XCTAssertEqual(ArtistReleases.artists(in: songs), ["Chris Tomlin", "Matt Redman", "Zed Band"])
    }

    func testOnlyAskedAboutTheTopArtists() {
        let songs = (0..<20).map { song("s\($0)", "Artist \(String(format: "%02d", $0))") }
        XCTAssertEqual(ArtistReleases.artists(in: songs).count, ArtistReleases.artistLimit)
    }

    func testRecentKeepsOnlyTheLast90DaysNewestFirstWithoutRepeats() {
        let all = [release("old", "Old", "A", daysAgo: 200), release("mid", "Mid", "A", daysAgo: 60), release("new", "New", "A", daysAgo: 3),
                   release("new", "New", "A", daysAgo: 3), release("same-single", "New", "A", daysAgo: 3, .single),
                   release("future", "Later", "A", daysAgo: -60)]
        XCTAssertEqual(ArtistReleases.recent(all, now: now).map(\.id), ["new", "mid"])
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
        do { _ = try await NewReleasesLoader(source: catalog, now: now).load(artists: ["A", "B"]); XCTFail("expected a failure") } catch {}
    }
}
