import XCTest

@testable import PraiseLineup

/// PLS-767 part 4: with no Listen pick on this phone, the recording comes from the lineup's Spotify or Apple Music link, else from the tempo service's
/// search by title and the song's artist, skipping live, acoustic and instrumental versions. The track is Praise You Anywhere by Brandon Lake
/// (Spotify 1mMmA3puXjtI9EzrScvE86, 215.746 s), cut to the fields the app reads, with other versions added to the search.
@MainActor
final class RecordingFinderTests: XCTestCase {
    private let spotifyLink = ReferenceLink.parse("https://open.spotify.com/track/1mMmA3puXjtI9EzrScvE86?si=abc")!
    private let appleLink = ReferenceLink.parse("https://music.apple.com/us/song/praise-you-anywhere/1700000001")!
    private let track = Data(
        """
        {"content":[{"id":"1fa93810-7552-4cb8-ba7d-cc085d3aa2d9","trackTitle":"PRAISE YOU ANYWHERE","artists":[{"name":"Brandon Lake"}],"durationMs":215746}]}
        """.utf8)
    private let search = Data(
        """
        {"content":[
         {"id":"live-1","trackTitle":"Praise You Anywhere - Live","artists":[{"name":"Brandon Lake"}],"durationMs":301000},
         {"id":"acoustic-1","trackTitle":"Praise You Anywhere (Acoustic)","artists":[{"name":"Brandon Lake"}],"durationMs":190000},
         {"id":"inst-1","trackTitle":"Praise You Anywhere (Instrumental)","artists":[{"name":"Brandon Lake"}],"durationMs":215000},
         {"id":"choir-1","trackTitle":"Praise You Anywhere","artists":[{"name":"A Choir"}],"durationMs":215000},
         {"id":"extra-1","trackTitle":"Praise You Anywhere Tonight","artists":[{"name":"Brandon Lake"}],"durationMs":200000},
         {"id":"1fa93810-7552-4cb8-ba7d-cc085d3aa2d9","trackTitle":"PRAISE YOU ANYWHERE","artists":[{"name":"Brandon Lake"}],"durationMs":215746}
        ]}
        """.utf8)

    private func defaults() -> UserDefaults {
        let suite = "RecordingFinderTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    private func response(_ status: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.reccobeats.com")!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    /// A finder whose network answers by path and whose Apple Music catalog answers `apple`; `sent` lists what was asked.
    private final class Net {
        var paths: [String] = []
        var online = true
    }
    private func finder(_ net: Net, defaults: UserDefaults, now: Date = Date(), apple: [AppleMusicTrack] = []) -> RecordingFinder {
        RecordingFinder(
            store: .init(defaults: defaults), now: { now },
            send: { [track, search, response] request in
                net.paths.append(request.url!.path)
                guard net.online else { throw URLError(.notConnectedToInternet) }
                return (request.url!.path == "/v1/track" ? track : search, response(200))
            },
            appleTracks: { _ in apple })
    }

    func testOnlyASpotifyTrackLinkNamesATrack() {
        XCTAssertEqual(RecordingFinder.spotifyTrackID(spotifyLink), "1mMmA3puXjtI9EzrScvE86")
        XCTAssertNil(RecordingFinder.spotifyTrackID(ReferenceLink.parse("https://open.spotify.com/album/1mMmA3puXjtI9EzrScvE86")!))
        XCTAssertNil(RecordingFinder.spotifyTrackID(appleLink))
        XCTAssertEqual(
            RecordingFinder.trackRequest(spotifyID: "1mMmA3puXjtI9EzrScvE86").url?.absoluteString,
            "https://api.reccobeats.com/v1/track?ids=1mMmA3puXjtI9EzrScvE86")
    }

    func testTheSearchSkipsLiveAcousticAndInstrumentalVersionsAndOtherArtists() throws {
        let found = try XCTUnwrap(RecordingFinder.search(from: search, title: "Praise You Anywhere", artist: "Brandon Lake"))
        XCTAssertEqual(found.id, "search:1fa93810-7552-4cb8-ba7d-cc085d3aa2d9")
        XCTAssertEqual(found.duration ?? 0, 215.746, accuracy: 0.001)
        XCTAssertNil(try RecordingFinder.search(from: search, title: "Praise You Anywhere", artist: "Someone Else"))
        XCTAssertNil(try RecordingFinder.search(from: search, title: "Praise You Anywhere", artist: ""), "a song with no artist is not timed")
        XCTAssertThrowsError(try RecordingFinder.search(from: Data("not json".utf8), title: "Praise You Anywhere", artist: "Brandon Lake"))
    }

    func testOnlyOtherVersionsMeansNoRecording() throws {
        let variants = Data(
            """
            {"content":[
             {"id":"live-1","trackTitle":"Praise You Anywhere - Live","artists":[{"name":"Brandon Lake"}],"durationMs":301000},
             {"id":"acoustic-1","trackTitle":"Praise You Anywhere (Acoustic)","artists":[{"name":"Brandon Lake"}],"durationMs":190000},
             {"id":"inst-1","trackTitle":"Praise You Anywhere (Instrumental)","artists":[{"name":"Brandon Lake"}],"durationMs":215000}
            ]}
            """.utf8)
        XCTAssertNil(try RecordingFinder.search(from: variants, title: "Praise You Anywhere", artist: "Brandon Lake"))
    }

    func testATrackTitledOnlyTheStartOfTheSongIsAnotherSong() throws {
        let answer = Data(
            """
            {"content":[{"id":"holy-1","trackTitle":"Holy","artists":[{"name":"Chris Tomlin"}],"durationMs":240000}]}
            """.utf8)
        XCTAssertNil(try RecordingFinder.search(from: answer, title: "Holy Forever", artist: "Chris Tomlin"))
    }

    func testASongTitledLiveKeepsItsOwnWord() {
        XCTAssertFalse(RecordingFinder.isOtherVersion("Live Like That", of: "Live Like That"))
        XCTAssertTrue(RecordingFinder.isOtherVersion("Live Like That - Live", of: "Live Like That"))
        XCTAssertFalse(RecordingFinder.isOtherVersion("Alive", of: "Alive"))
    }

    func testTheLinkIsUsedBeforeTheSearchAndKeptForOffline() async throws {
        let net = Net()
        let store = defaults()
        let first = await finder(net, defaults: store).find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [spotifyLink])
        XCTAssertEqual(first?.id, "link:" + spotifyLink.id)
        XCTAssertEqual(first?.recording, LRCLib.Recording(title: "PRAISE YOU ANYWHERE", artist: "Brandon Lake", duration: 215.746))
        XCTAssertEqual(net.paths, ["/v1/track"], "the search is not asked when the link names the recording")
        net.online = false
        let again = await finder(net, defaults: store).find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [spotifyLink])
        XCTAssertEqual(again, first, "with no connection the kept answer is used")
        XCTAssertEqual(net.paths.count, 1)
    }

    func testAnAppleMusicLinkIsReadFromTheCatalog() async {
        let net = Net()
        let catalog = [AppleMusicTrack(id: "1700000001", title: "Praise You Anywhere", artist: "Brandon Lake", duration: 215.7)]
        let found = await finder(net, defaults: defaults(), apple: catalog).find(
            songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [appleLink])
        XCTAssertEqual(found?.id, "link:" + appleLink.id)
        XCTAssertEqual(found?.recording.duration, 215.7)
        XCTAssertTrue(net.paths.isEmpty)
    }

    func testWithoutAppleMusicAllowedItsLinkIsPassedOverAndTriedOnceAllowed() async {
        let net = Net()
        let store = defaults()
        let unallowed = RecordingFinder(
            store: .init(defaults: store),
            send: { request in
                net.paths.append(request.url!.path)
                return (self.search, self.response())
            }, appleTracks: nil)
        let before = await unallowed.find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [appleLink])
        XCTAssertEqual(before?.id, "search:1fa93810-7552-4cb8-ba7d-cc085d3aa2d9")
        XCTAssertNil(RecordingFinder.Store(defaults: store).entry("link:" + appleLink.id), "no miss is kept for the link")
        let catalog = [AppleMusicTrack(id: "1700000001", title: "Praise You Anywhere", artist: "Brandon Lake", duration: 215.7)]
        let after = await finder(net, defaults: store, apple: catalog).find(
            songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [appleLink])
        XCTAssertEqual(after?.id, "link:" + appleLink.id)
    }

    func testWithNoLinkTheSearchFindsItAndAYouTubeLinkIsNotUsed() async {
        let net = Net()
        let youTube = ReferenceLink.parse("https://youtu.be/dQw4w9WgXcQ")!
        let found = await finder(net, defaults: defaults()).find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [youTube])
        XCTAssertEqual(found?.id, "search:1fa93810-7552-4cb8-ba7d-cc085d3aa2d9")
        XCTAssertEqual(net.paths, ["/v1/track/search"])
    }

    func testASongWithNoArtistAndNoLinkSendsNothing() async {
        let net = Net()
        let found = await finder(net, defaults: defaults()).find(songID: "s", title: "Praise You Anywhere", artist: "", links: [])
        XCTAssertNil(found)
        XCTAssertTrue(net.paths.isEmpty)
    }

    func testAFailedLinkFallsToTheSearchAndKeepsNothingForTheLink() async {
        let net = Net()
        let store = defaults()
        // The Apple Music catalog cannot be read: the link is not kept as a miss, and the search answers.
        let broken = RecordingFinder(
            store: .init(defaults: store),
            send: { request in
                net.paths.append(request.url!.path)
                return (self.search, self.response())
            }, appleTracks: { _ in throw URLError(.notConnectedToInternet) })
        let found = await broken.find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [appleLink])
        XCTAssertEqual(found?.id, "search:1fa93810-7552-4cb8-ba7d-cc085d3aa2d9")
        XCTAssertNil(RecordingFinder.Store(defaults: store).entry("link:" + appleLink.id))
    }

    func testAMissIsKeptForADayThenAskedAgain() async {
        let net = Net()
        let store = defaults()
        let start = Date()
        func ask(_ at: Date) async -> TimingPick? {
            await finder(net, defaults: store, now: at).find(songID: "s", title: "Praise You Anywhere", artist: "Nobody Known", links: [])
        }
        let first = await ask(start)
        XCTAssertNil(first)
        let sameDay = await ask(start.addingTimeInterval(3600))
        XCTAssertNil(sameDay)
        XCTAssertEqual(net.paths.count, 1, "asked once in the day")
        _ = await ask(start.addingTimeInterval(RecordingTempo.retryAfter + 1))
        XCTAssertEqual(net.paths.count, 2)
    }

    func testAnUnreadableAnswerKeepsNothing() async {
        let net = Net()
        net.online = false
        let store = defaults()
        let none = await finder(net, defaults: store).find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [spotifyLink])
        XCTAssertNil(none)
        net.online = true
        let found = await finder(net, defaults: store).find(songID: "s", title: "Praise You Anywhere", artist: "Brandon Lake", links: [spotifyLink])
        XCTAssertNotNil(found, "the failed ask left no miss behind")
    }
}
