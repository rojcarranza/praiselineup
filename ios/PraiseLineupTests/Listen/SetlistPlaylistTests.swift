// `SetlistPlaylistTests` covers each song's recording (the leader's link, the person's pick, the title match) in
// setlist order and set by set, making the playlist again, and finding nothing, against a stand-in library;
// `SetlistPlaylistUITests` launches with `-plState appleMusic=demo,appleLink=well` and makes This Sunday's and a
// gig's playlist, photographing each step into `PL_SHOTS_DIR`.

import XCTest

@testable import Domain
@testable import PraiseLineup

/// PLS-333: "One tap makes an Apple Music playlist of a date's songs in the person's own account. Builds on PLS-302." A stand-in plays the
/// part of the person's Apple Music library; the real one needs a device signed in to Apple Music with a subscription.
@MainActor
final class SetlistPlaylistTests: XCTestCase {
    final class FakeLibrary: AppleMusicLibrary {
        /// What Apple Music finds for each title; a title not listed finds nothing.
        var byTitle: [String: [AppleMusicTrack]] = [:]
        /// The catalog by id; an id not listed is not in the person's country.
        var catalog: [String: AppleMusicTrack] = [:]
        /// The playlists in the library by id, with their songs.
        var library: [String: [String]] = [:]
        var searched: [String] = []
        var saves: [(replacing: String?, name: String, trackIDs: [String])] = []
        /// How many playlists Apple Music has made: each new one gets an id of its own.
        private var made = 0

        func search(title: String) async throws -> [AppleMusicTrack] {
            searched.append(title)
            return byTitle[title] ?? []
        }
        func tracks(ids: [String]) async throws -> [AppleMusicTrack] { ids.compactMap { catalog[$0] } }
        func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist {
            saves.append((id, name, trackIDs))
            let saved =
                id.flatMap { library[$0] == nil ? nil : $0 }
                ?? {
                    made += 1
                    return "p.\(made)"
                }()
            library[saved] = trackIDs
            return AppleMusicPlaylist(id: saved, url: nil)
        }
    }

    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "SetlistPlaylistTests")
        defaults.removePersistentDomain(forName: "SetlistPlaylistTests")
    }

    private func track(_ id: String, _ title: String, _ artist: String) -> AppleMusicTrack {
        AppleMusicTrack(id: id, title: title, artist: artist, duration: 240)
    }

    private func maker(_ library: FakeLibrary) -> SetlistPlaylistMaker {
        SetlistPlaylistMaker(library: library, recordings: RememberedRecordings(defaults: defaults), playlists: RememberedPlaylists(defaults: defaults))
    }

    /// The sample church's This Sunday, as the app shows it: its five songs by their library titles.
    private func sundayPlaylist(lineup: Lineup = SampleGroup.defaultLineup) -> SetlistPlaylist {
        let service = SampleGroup.schedule[0]
        return SetlistPlaylist.of(service, lineup: lineup, group: SampleGroup.churchName) { id in SampleGroup.songs.first { $0.id == id }?.title }
    }

    // Intent (builds on PLS-302): the leader's Apple Music link names the song's recording, whether it is a song page or a track on an album page.
    func testAnAppleMusicLinkNamesItsSong() throws {
        let song = try XCTUnwrap(ReferenceLink.parse("https://music.apple.com/us/song/it-is-well-with-my-soul/1440833098"))
        XCTAssertEqual(song.appleMusicSongID, "1440833098")
        let onAlbum = try XCTUnwrap(ReferenceLink.parse("https://music.apple.com/nl/album/way-maker-live/1458541410?i=1458541418"))
        XCTAssertEqual(onAlbum.appleMusicSongID, "1458541418")
        XCTAssertNil(ReferenceLink.parse("https://music.apple.com/nl/album/way-maker-live/1458541410")?.appleMusicSongID, "an album is not one song")
        XCTAssertNil(ReferenceLink.parse("https://music.apple.com/us/playlist/worship-hits/pl.4b364b8b6f4e4a5f9b8f6a5a0f0c3d2e")?.appleMusicSongID)
        XCTAssertNil(ReferenceLink.parse("https://open.spotify.com/track/7ouMYWpwJ422jRcDASZB7P")?.appleMusicSongID)
    }

    // Intent: one tap puts the date's songs in the playlist in the setlist's order, each from the leader's link, else this person's pick in
    // Listen, else Apple Music's match for the title; a song Apple Music lacks is named and left out, and nothing asks about each song.
    func testOneTapTakesEachSongsRecordingInSetlistOrder() async throws {
        var lineup = SampleGroup.defaultLineup
        lineup.entries[3].links = ["https://www.youtube.com/watch?v=dQw4w9WgXcQ", "https://music.apple.com/us/song/it-is-well-with-my-soul/1440833098"]
        let library = FakeLibrary()
        library.catalog["1440833098"] = track("1440833098", "It Is Well with My Soul", "Audrey Assad")
        library.byTitle["Holy, Holy, Holy"] = [track("101", "Holy, Holy, Holy (Live)", "Sovereign Grace"), track("102", "Holy, Holy, Holy", "Choir")]
        library.byTitle["It Is Well with My Soul"] = [track("201", "It Is Well", "Someone else")]
        library.byTitle["Amazing Grace"] = [track("301", "Amazing Grace (My Chains Are Gone)", "Chris Tomlin")]
        RememberedRecordings(defaults: defaults).setAppleTrack(track("401", "Be Thou My Vision", "Audrey Assad"), for: "vision")

        let result = try await maker(library).make(sundayPlaylist(lineup: lineup))

        XCTAssertEqual(result.rows.map(\.songID), SampleGroup.lineup)
        XCTAssertEqual(result.rows.map(\.source), [.title, nil, .yourPick, .leaderLink, .title])
        XCTAssertEqual(result.rows[0].track?.id, "101", "Apple's first result already is the song, with (Live) after its title")
        XCTAssertNil(result.rows[1].track, "Come Thou Fount is not in Apple Music")
        XCTAssertEqual(library.saves.map(\.trackIDs), [["101", "401", "1440833098", "301"]])
        XCTAssertEqual(library.searched, ["Holy, Holy, Holy", "Come Thou Fount", "Amazing Grace"], "a linked or picked song needs no search")
        XCTAssertEqual(result.found, 4)
        XCTAssertFalse(result.updated)
    }

    // Intent: the best title match skips a result that is another song, and takes Apple's first when none is the song itself.
    func testTitleMatchPrefersTheSongItself() {
        let results = [track("1", "Holy Spirit", "Bryan & Katie Torwalt"), track("2", "Holy, Holy, Holy - Live", "A Choir")]
        XCTAssertEqual(SetlistPlaylist.bestMatch(results, for: "Holy, Holy, Holy")?.id, "2")
        XCTAssertEqual(SetlistPlaylist.bestMatch(results, for: "Holy Forever")?.id, "1")
        XCTAssertNil(SetlistPlaylist.bestMatch([], for: "Holy Forever"))
    }

    // Intent: a band's playlist follows the setlist set by set, as the date page shows it, and is named after the group and the date.
    func testAGigsPlaylistGoesSetBySet() {
        var gig = SampleGroup.schedule[0]
        gig.kind = .gig
        gig.sets = [GigSet(name: "Set 1", minutes: 45), GigSet(name: "Set 2", minutes: 40)]
        var lineup = SampleGroup.defaultLineup
        lineup.entries[0].set = 1  // Holy, Holy, Holy moved to the second set
        let playlist = SetlistPlaylist.of(gig, lineup: lineup, group: "The Wanderers") { id in SampleGroup.songs.first { $0.id == id }?.title }
        XCTAssertEqual(playlist.entries.map(\.songID), ["fount", "vision", "well", "grace", "holy"])
        XCTAssertEqual(playlist.name, "The Wanderers · \(gig.shortDate)")
    }

    // Intent: tapping again for the same date changes the playlist made before, rather than adding a second one; once the person has
    // deleted it, a new one is made.
    func testMakingAgainUpdatesTheSamePlaylist() async throws {
        let library = FakeLibrary()
        library.byTitle["Amazing Grace"] = [track("301", "Amazing Grace", "Choir")]
        let first = try await maker(library).make(sundayPlaylist())
        XCTAssertFalse(first.updated)

        library.byTitle["It Is Well with My Soul"] = [track("201", "It Is Well with My Soul", "Choir")]
        let second = try await maker(library).make(sundayPlaylist())
        XCTAssertTrue(second.updated)
        XCTAssertEqual(second.playlist.id, first.playlist.id)
        XCTAssertEqual(library.library.count, 1, "a second playlist was made")
        XCTAssertEqual(library.library[first.playlist.id], ["201", "301"])

        library.library = [:]  // deleted in Apple Music
        let third = try await maker(library).make(sundayPlaylist())
        XCTAssertFalse(third.updated)
        XCTAssertEqual(library.library.count, 1)
        XCTAssertEqual(RememberedPlaylists(defaults: defaults).id(for: SampleGroup.schedule[0].id), third.playlist.id)
    }

    // Intent: when Apple Music has none of the songs, no empty playlist is made in the person's library.
    func testNoPlaylistWhenNothingIsFound() async {
        let library = FakeLibrary()
        do {
            _ = try await maker(library).make(sundayPlaylist())
            XCTFail("an empty playlist was made")
        } catch {
            XCTAssertEqual(error as? SetlistPlaylist.Failure, .nothingFound)
        }
        XCTAssertTrue(library.saves.isEmpty)
    }
}
