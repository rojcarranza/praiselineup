// `ListenFixesTests` covers Premium read from the Spotify app (not the Web API), the pick's end pausing Spotify and a
// mid-song track change offering Use or Back; `SpotifyAccountTests` covers the PKCE challenge, the sign-in and
// refresh requests, the search and the remembered pick against stand-ins for Spotify's servers; `SongPartsTests`
// (PLS-786 piece 2) matches the real LRCLIB answer for "Great Is Thy Faithfulness" to the chart and checks the parts
// and their order, and `ListenStripUITests` also runs the part buttons and a tap on a section name on Apple Music
// (`-plState appleMusic=demo,parts=demo`) and checks that none show on a Spotify recording
// (`spotify=demo,parts=demo`, PLS-1065); `SpotifyAttributionUITests` (PLS-1065) checks that stage mode shows a
// playing Spotify recording's cover, track, artist and Open in Spotify (`-plRoute stage`, `stageSong=5,spotify=demo`)
// and that Listen's Spotify results and saved pick each link to their track (`DemoSpotifyWeb` answers the search with
// three fixed recordings), photographing each into `PL_SHOTS_DIR`; `TimingPickTests` checks that a Spotify pick never
// times a song; `ListenStripUITests` launches with `-plState spotify=demo` (a connected account with a recording
// playing, nothing sent to Spotify) and checks that every chord ends above the strip, at the default text size and at
// the largest, where the chart scrolls and is first dragged to its end, and on an iPhone turned sideways at
// accessibility text sizes with either service's strip, that there a drummer's full tempo panel opens over the chart
// with its first row in reach and its other buttons a scroll away and a tap on the chart beside the tab bar reaches
// the chart's line, not a dock control scrolled out of sight (these two skip on an iPad, where on its side the dock
// never scrolls out of sight and the drummer's full panel fits the page), and that the strip pauses, shows the cover
// art, Stop and Open in Spotify, with `spotify=moved` offers Use for this song and Back to the pick, and with
// `spotify=lost` keeps the bar after the link dropped, offers Play and stays no taller than the playing bar at
// accessibility text sizes, and with `playing=1` that the click pauses the recording and the bar offers Play
// (PLS-786), and that a drummer's full tempo panel, opened over the strip at the default text size, draws Show
// chords, Sound and Display on its own card (issue #1004).

import StarterSongs
import XCTest

@testable import Domain
@testable import PraiseLineup

/// PLS-492 change 28 (Listen fixes): Listen's device-only picks follow a song's or date's id when it is renamed, the Spotify wake limit
/// counts only while the app is in front, a dropped link connects again on return, and a second tap opens no second sign-in.
@MainActor
final class ListenFixesTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let suite = "pl-listen-fixes-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        addTeardownBlock { d.removePersistentDomain(forName: suite) }
        return d
    }

    private let spotifyTrack = SpotifyTrack(uri: "spotify:track:abc", title: "T", artist: "A")
    private let apple = AppleMusicTrack(id: "1", title: "T", artist: "A", duration: 100)

    private func syncedDTO(id: UUID, title: String) -> SongDTO {
        SongDTO(
            id: id, starter: false, title: title, artist: "", writers: "W", copyright: "C", publisher: "", ccliSongNumber: "",
            chordpro: "{title: \(title)}\n{key: C}\n[C]Words", key: "C", tempo: 80, timeSignature: "4/4", stageNote: "", feel: "",
            countIn: true, archived: false, version: 1, deletedAt: nil)
    }

    private func fill(_ remembered: RememberedRecordings, _ id: String) {
        remembered.setTrack(spotifyTrack, for: id)
        remembered.setAppleTrack(apple, for: id)
        remembered.setSingAlongTrack(spotifyTrack, for: id)
        remembered.setAppleSingAlongTrack(apple, for: id)
        remembered.setMode(.singAlong, for: id)
    }

    // Intent (PLS-492 change 28 and PLS-529): a saved recording and the three sing-along keys stay with the song when its first save renames it.
    func testASongsFirstSaveKeepsEveryListenPick() {
        let d = defaults()
        let remembered = RememberedRecordings(defaults: d)
        let store = Store(directory: nil, listenDefaults: d)
        let local = "local-song"
        store.mutate { $0.sync = SyncState(churchID: UUID()) }
        fill(remembered, local)
        let server = UUID()
        store.applySaved(syncedDTO(id: server, title: "Renamed"), replacing: local)
        let id = server.uuidString
        XCTAssertEqual(remembered.track(for: id), spotifyTrack)
        XCTAssertEqual(remembered.appleTrack(for: id), apple)
        XCTAssertEqual(remembered.singAlongTrack(for: id), spotifyTrack)
        XCTAssertEqual(remembered.appleSingAlongTrack(for: id), apple)
        XCTAssertEqual(remembered.mode(for: id), .singAlong)
        XCTAssertNil(remembered.track(for: local), "nothing is left under the old id")
        XCTAssertEqual(remembered.mode(for: local), .recording)
    }

    // Owner's decision (review round 1): a bundled starter adopted by a group's first save keeps its picks, since Just me and other groups
    // still show it under its bundled id; the group's copy gets them too.
    func testAnAdoptedStarterKeepsItsPicks() throws {
        let d = defaults()
        let remembered = RememberedRecordings(defaults: d)
        let store = Store(directory: nil, listenDefaults: d)
        let starter = try XCTUnwrap(SampleGroup.bundled.first).id
        store.mutate { $0.sync = SyncState(churchID: UUID()) }
        fill(remembered, starter)
        let server = UUID()
        store.applySaved(syncedDTO(id: server, title: "Adopted"), replacing: starter)
        XCTAssertEqual(remembered.track(for: starter), spotifyTrack)
        XCTAssertEqual(remembered.appleSingAlongTrack(for: starter), apple)
        XCTAssertEqual(remembered.mode(for: starter), .singAlong)
        XCTAssertEqual(remembered.track(for: server.uuidString), spotifyTrack)
        XCTAssertEqual(remembered.mode(for: server.uuidString), .singAlong)
    }

    // Intent: a pasted link moves too, and a pick already kept under the new id is not overwritten.
    func testALinkMovesAndAPickUnderTheNewIDStays() {
        let d = defaults()
        d.set("https://open.spotify.com/track/old", forKey: "spotifyLink.a")
        d.set("https://open.spotify.com/track/new", forKey: "spotifyLink.b")
        d.set("https://open.spotify.com/track/only", forKey: "appleMusicTrack.a")
        DeviceKeys.renameSong(from: "a", to: "b", in: d)
        XCTAssertEqual(d.string(forKey: "spotifyLink.b"), "https://open.spotify.com/track/new")
        XCTAssertEqual(d.string(forKey: "appleMusicTrack.b"), "https://open.spotify.com/track/only")
        XCTAssertNil(d.object(forKey: "spotifyLink.a"))
    }

    // Intent: the playlist made for a date before its first save answered is still the date's playlist after, so the next tap updates it.
    func testADatesPlaylistFollowsItsRename() {
        let d = defaults()
        let store = Store(directory: nil, listenDefaults: d)
        store.mutate { $0.sync = SyncState(churchID: UUID()) }
        RememberedPlaylists(defaults: d).set("p1", for: "local-date")
        store.renameService("local-date", to: "server-date")
        XCTAssertEqual(RememberedPlaylists(defaults: d).id(for: "server-date"), "p1")
        XCTAssertNil(RememberedPlaylists(defaults: d).id(for: "local-date"))
    }

    // Intent (a leftover pasted link failed SongChartUITests.testListenSheetKeepsAPastedLink): Start over and an erasing sign-out forget every
    // song's and date's Listen keys, a pasted link included, and leaves the device's other settings as they are.
    func testAFreshStoreForgetsEveryListenKey() {
        let d = defaults()
        let remembered = RememberedRecordings(defaults: d)
        fill(remembered, "grace")
        remembered.set(SpotifyListen.parse("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=abc"), for: "grace")
        RememberedPlaylists(defaults: d).set("p1", for: "sunday")
        d.set("Chords", forKey: "myPart")
        DeviceKeys.forgetAll(in: d)
        XCTAssertNil(remembered.link(for: "grace"), "the pasted link outlived a fresh store")
        XCTAssertNil(remembered.track(for: "grace"))
        XCTAssertNil(remembered.appleTrack(for: "grace"))
        XCTAssertNil(remembered.singAlongTrack(for: "grace"))
        XCTAssertNil(remembered.appleSingAlongTrack(for: "grace"))
        XCTAssertEqual(remembered.mode(for: "grace"), .recording)
        XCTAssertNil(RememberedPlaylists(defaults: d).id(for: "sunday"))
        XCTAssertEqual(d.string(forKey: "myPart"), "Chords")
    }

    // Intent (the privacy page's "Start over erases everything on this device"): erasing this device forgets every Listen record kept on it,
    // as on a new install. A starter song keeps its id on every start, so a pick kept under it came back on the next start.
    func testErasingThisDeviceForgetsEveryListenRecord() throws {
        let d = defaults()
        let store = Store(directory: nil, listenDefaults: d)
        store.startJustMe(starterSongs: true)
        let starter = try XCTUnwrap(store.songs.first { $0.id == "mighty-fortress" }, "Just me starts with the starter songs")
        let remembered = RememberedRecordings(defaults: d)
        fill(remembered, starter.id)
        remembered.set(SpotifyListen.parse("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"), for: starter.id)
        RememberedPlaylists(defaults: d).set("p1", for: store.nextDate.id)
        let recording = RecordingTempo.Recording(title: "A Mighty Fortress Is Our God", artist: "Chris Rice", duration: 186)
        RecordingTempo.Store(defaults: d).keep(RecordingTempo.Entry(tempo: 92, asked: Date()), for: recording)
        let found = RecordingFinder.Found(title: "A Mighty Fortress Is Our God", artist: "Chris Rice", duration: 186, id: "spotify:track:abc")
        let searched = "search|a mighty fortress is our god|chris rice"
        RecordingFinder.Store(defaults: d).keep(RecordingFinder.Entry(found: found, asked: Date()), searched)
        var erasedOutside = 0
        store.onWiped = { erasedOutside += 1 }

        store.wipe()

        XCTAssertNil(remembered.link(for: starter.id), "the pasted link outlived Start over")
        XCTAssertNil(remembered.track(for: starter.id))
        XCTAssertNil(remembered.appleTrack(for: starter.id))
        XCTAssertNil(remembered.singAlongTrack(for: starter.id))
        XCTAssertNil(remembered.appleSingAlongTrack(for: starter.id))
        XCTAssertEqual(remembered.mode(for: starter.id), .recording)
        XCTAssertNil(RememberedPlaylists(defaults: d).id(for: store.nextDate.id))
        XCTAssertNil(RecordingTempo.Store(defaults: d).entry(for: recording), "the recording's tempo outlived Start over")
        XCTAssertNil(RecordingFinder.Store(defaults: d).entry(searched), "the recording found for the song outlived Start over")
        XCTAssertEqual(erasedOutside, 1, "what keeps records outside the store hears of the erase once")
    }

    // Intent: a recording playing when its song's first save answers keeps its strip, because the session follows the new id.
    func testAPlayingRecordingFollowsItsSongsNewID() {
        let session = RecordingSession()
        session.handle(.start(songID: "local", service: .spotify))
        session.handle(.playing(.spotify))
        session.handle(.songRenamed(from: "local", to: "server"))
        XCTAssertEqual(session.phase(for: "server"), .playing)
        XCTAssertEqual(session.phase(for: "local"), .idle)
        session.handle(.songRenamed(from: "other", to: "x"))
        XCTAssertEqual(session.songID, "server", "a rename of another song changes nothing")
    }

    // Intent: the Spotify start's limit counts while the app is in front only; a long first approval inside Spotify does not fail the start.
    func testTheStartLimitWaitsWhileTheAppIsAway() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true }, startLimit: .milliseconds(60), startTick: .milliseconds(10))
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.appActive(false, account: account)
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(playback.session.phase(for: "a"), .starting, "away for longer than the limit, still waiting")
        await playback.appActive(true, account: account)
        let deadline = ContinuousClock.now + .seconds(2)
        while playback.session.phase(for: "a").message == nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(playback.session.phase(for: "a").message, "back in front, the limit runs out")
    }

    // Intent: after the link drops while away, coming back connects again without playing the track from the start.
    func testAReturnReconnectsADroppedLink() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 5, duration: 100, isPaused: false, readAt: Date()))
        await playback.appActive(true, account: account)
        XCTAssertTrue(remote.reconnects.isEmpty, "a link that holds needs nothing")
        remote.onConnection?(false)
        XCTAssertEqual(playback.session.phase(for: "a"), .linkLost)
        await playback.appActive(false, account: account)
        await playback.appActive(true, account: account)
        XCTAssertEqual(remote.reconnects, ["access"])
        XCTAssertEqual(remote.plays, ["spotify:track:x"], "the track was played once, not again")
    }

    // Intent: a reconnect after the link dropped does not take another track playing in Spotify as this song's recording.
    func testAReconnectIgnoresAnotherTrack() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 5, duration: 100, isPaused: false, readAt: Date()))
        remote.onConnection?(false)
        await playback.appActive(false, account: account)
        await playback.appActive(true, account: account)
        XCTAssertEqual(remote.reconnects, ["access"])
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:other", title: "O", artist: "B", position: 1, duration: 200, isPaused: false, readAt: Date()))
        XCTAssertEqual(playback.session.phase(for: "a"), .linkLost, "another track is not this song's recording")
        XCTAssertEqual(playback.state?.uri, "spotify:track:x", "the bar keeps this song's track, paused, and never takes the other one")
        XCTAssertEqual(playback.state?.isPaused, true)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 9, duration: 100, isPaused: false, readAt: Date()))
        XCTAssertEqual(playback.session.phase(for: "a"), .playing)
        XCTAssertEqual(playback.state?.uri, "spotify:track:x")
    }

    // Intent (captain: resume where paused): when the link drops after a pause, the bar keeps the paused second; Play starts the same track
    // again with the bar still up, and moves it to that second once the track sounds, not on a paused snapshot, and only once.
    func testPlayAfterALostLinkResumesAtThePausedSecond() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        remote.onConnection?(false)
        XCTAssertEqual(playback.session.phase(for: "a"), .linkLost)
        XCTAssertEqual(playback.state?.position, 74, "the bar keeps the paused second")
        XCTAssertEqual(playback.session.keptSecond, 74)
        await playback.resumeAfterLinkLost(account: account)
        XCTAssertEqual(remote.plays, ["spotify:track:x", "spotify:track:x"])
        XCTAssertTrue(playback.session.showsBar(for: "a"), "the bar stays while Spotify answers")
        XCTAssertNotNil(playback.state)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        XCTAssertTrue(remote.seeks.isEmpty, "a paused snapshot of the track is not the track sounding")
        XCTAssertEqual(playback.session.phase(for: "a"), .starting)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 0, duration: 303, isPaused: false, readAt: Date()))
        XCTAssertEqual(remote.seeks, [74])
        XCTAssertEqual(playback.session.phase(for: "a"), .playing)
        XCTAssertNil(playback.session.keptSecond)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 80, duration: 303, isPaused: false, readAt: Date()))
        XCTAssertEqual(remote.seeks, [74], "the move happens once")
    }

    // Intent (captain: navigate the song): dragging the bar while the link is lost moves the second Play picks up at.
    func testDraggingALostLinkBarMovesTheKeptSecond() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        remote.onConnection?(false)
        playback.seek(to: 150)
        XCTAssertEqual(playback.state?.position, 150)
        XCTAssertTrue(remote.seeks.isEmpty, "nothing is sent over a lost link")
        await playback.resumeAfterLinkLost(account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 0, duration: 303, isPaused: false, readAt: Date()))
        XCTAssertEqual(remote.seeks, [150])
    }

    // Intent (main's behaviour kept): a link that drops while the song plays and a reconnect that finds it further on does not pull it back.
    func testAReconnectToAPlayingTrackDoesNotSeek() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 5, duration: 100, isPaused: false, readAt: Date()))
        remote.onConnection?(false)
        await playback.appActive(false, account: account)
        await playback.appActive(true, account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 40, duration: 100, isPaused: false, readAt: Date()))
        XCTAssertEqual(remote.seeks, [], "Spotify kept playing: no move back")
        XCTAssertEqual(playback.state?.position, 40)
    }

    // Intent (main's behaviour kept): a song paused elsewhere after the link dropped is not moved back by the reconnect.
    func testAReconnectToASongPausedElsewhereDoesNotSeek() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 5, duration: 100, isPaused: false, readAt: Date()))
        remote.onConnection?(false)
        await playback.appActive(false, account: account)
        await playback.appActive(true, account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 60, duration: 100, isPaused: true, readAt: Date()))
        XCTAssertEqual(remote.seeks, [], "nobody dragged the bar: Spotify's second stands")
        XCTAssertEqual(playback.state?.position, 60)
    }

    // Intent (captain: navigate the song): a bar dragged while the link was lost keeps that second when the app comes back and Spotify
    // reports its own paused second again.
    func testAReconnectKeepsTheDraggedSecond() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        remote.onConnection?(false)
        playback.seek(to: 150)
        await playback.appActive(false, account: account)
        await playback.appActive(true, account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        XCTAssertEqual(remote.seeks, [150], "Spotify is moved to the dragged second")
        XCTAssertEqual(playback.state?.position, 150)
        XCTAssertNil(playback.session.keptSecond)
    }

    // Intent (approved plan: Spotify's cover art on the bar): the cover Spotify gives for the playing track shows, and Stop takes it away.
    func testTheSpotifyCoverShowsAndStopClearsIt() async {
        let remote = StubRemote()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        remote.cover = image
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        XCTAssertNil(playback.cover)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 0, duration: 100, isPaused: false, readAt: Date()))
        let deadline = ContinuousClock.now + .seconds(2)
        while playback.cover == nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(playback.cover === image)
        playback.stop()
        XCTAssertNil(playback.cover)
    }

    // Intent (captain: stop in the app): Stop on a bar ends the recording, even one whose link was lost, and the bar goes.
    func testStopEndsALostLinkRecording() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 74, duration: 303, isPaused: true, readAt: Date()))
        remote.onConnection?(false)
        playback.stop()
        XCTAssertEqual(playback.session.phase(for: "a"), .idle)
        XCTAssertNil(playback.state)
        XCTAssertEqual(remote.disconnects, 1)
        await playback.resumeAfterLinkLost(account: account)
        XCTAssertEqual(remote.plays, ["spotify:track:x"], "nothing plays again after Stop")
    }

    // Intent: a start that never answers says so on the song even when the song's first save renamed it while Spotify woke.
    func testASpotifyStartRenamedMidwayStillFails() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true }, startLimit: .milliseconds(30), startTick: .milliseconds(10))
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
        await playback.play(uri: "spotify:track:x", songID: "local", account: account)
        playback.session.handle(.songRenamed(from: "local", to: "server"))
        let deadline = ContinuousClock.now + .seconds(2)
        while playback.session.phase(for: "server") == .starting, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(playback.session.phase(for: "server").message, "the limit ran out under the new id")
    }

    // Intent: an Apple Music start that fails after its song was renamed shows the problem under the new id.
    func testAnAppleStartRenamedMidwayStillFails() async {
        let service = RecordingSessionTests.Service()
        service.holdNext = true
        service.failNext = true
        let apple = AppleMusicPlayback(service: service)
        let start = Task { await apple.play(AppleMusicTrack(id: "1", title: "T", artist: "A", duration: 100), songID: "local") }
        await service.held()
        apple.session.handle(.songRenamed(from: "local", to: "server"))
        service.gate?.resume()
        await start.value
        XCTAssertNotNil(apple.session.phase(for: "server").message)
    }

    // Intent: a second tap on Connect while a sign-in runs does not open a second sign-in.
    func testASecondConnectWhileConnectingOpensNoSecondSignIn() async {
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(), transport: { _ in (Data(), 500) })
        var opened = 0
        let first = Task { @MainActor in
            await account.connect { _ in
                opened += 1
                try await Task.sleep(for: .milliseconds(100))
                throw CancellationError()
            }
        }
        while !account.isConnecting { await Task.yield() }
        await account.connect { _ in
            opened += 1
            throw CancellationError()
        }
        await first.value
        XCTAssertEqual(opened, 1)
        XCTAssertFalse(account.isConnecting)
    }

    private func state(_ uri: String, at position: TimeInterval, paused: Bool = false, readAt: Date = Date()) -> SpotifyPlayerState {
        SpotifyPlayerState(uri: uri, title: "T \(uri)", artist: "A", position: position, duration: 303, isPaused: paused, readAt: readAt)
    }

    private func linkedAccount() -> SpotifyAccount {
        SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(tokens: signedInTokens()), transport: { _ in (Data(), 500) })
    }

    // Intent (review finding): a link lost while the bar shows another track than the pick resumes that track, not the pick at its second.
    func testPlayAfterALostLinkOnAnotherTrackResumesThatTrack() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = linkedAccount()
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(state("spotify:track:x", at: 40))
        remote.onState?(state("spotify:track:other", at: 200, paused: true))
        remote.onConnection?(false)
        XCTAssertEqual(playback.session.phase(for: "a"), .linkLost)
        await playback.resumeAfterLinkLost(account: account)
        XCTAssertEqual(remote.plays, ["spotify:track:x", "spotify:track:other"])
    }

    // Intent (PLS-786 piece 1, Premium from the Spotify app): Spotify no longer says Premium in GET /me, so a sign-in without `product` works.
    func testSignInNeedsNoProductFromTheWebAPI() async {
        let account = SpotifyAccount(
            clientID: "cid", storage: MemorySpotifyStorage(),
            transport: { r in
                r.url!.host == "accounts.spotify.com"
                    ? (try! JSONSerialization.data(withJSONObject: ["access_token": "A", "refresh_token": "R", "expires_in": 3600]), 200)
                    : (try! JSONSerialization.data(withJSONObject: ["id": "u1", "display_name": "Roj"]), 200)
            })
        await account.connect { url in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
            return URL(string: "praiselineup-spotify://callback?code=c&state=\(state)")!
        }
        XCTAssertTrue(account.isConnected)
        XCTAssertNil(account.problem)
    }

    // Intent (PLS-786 piece 1): when the Spotify app says the account cannot choose a track, Play ends with the Premium message and stops.
    func testAFreeAccountIsRefusedWhenTheSpotifyAppSaysSo() async {
        let remote = StubRemote()
        remote.canPlay = false
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        await playback.play(uri: "spotify:track:x", songID: "a", account: linkedAccount())
        remote.onConnection?(true)
        while case .starting = playback.session.phase(for: "a") { await Task.yield() }
        XCTAssertEqual(playback.session.phase(for: "a"), .problem(.message(SpotifyFailure.notPremium.message)))
        XCTAssertEqual(remote.disconnects, 1)
    }

    // Intent (PLS-786 piece 1): a Premium account, or one the Spotify app does not judge, plays on.
    func testAPremiumAccountIsNotRefused() async {
        for canPlay in [true, nil] as [Bool?] {
            let remote = StubRemote()
            remote.canPlay = canPlay
            let playback = SpotifyPlayback(remote: remote, installed: { true })
            await playback.play(uri: "spotify:track:x", songID: "a", account: linkedAccount())
            remote.onConnection?(true)
            for _ in 0..<20 { await Task.yield() }
            XCTAssertEqual(playback.session.phase(for: "a"), .starting)
        }
    }

    // Intent (PLS-786 piece 1, end-of-pick pause): at the pick's end Spotify autoplays its next song; the app pauses it, keeps the pick on the
    // bar at its start, and Play plays the pick again.
    func testThePickEndingPausesSpotifyBeforeItsNextSongShows() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = linkedAccount()
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(state("spotify:track:x", at: 290, readAt: Date().addingTimeInterval(-12)))
        remote.onState?(state("spotify:track:next", at: 0))
        XCTAssertEqual(remote.pauses, 1)
        XCTAssertEqual(playback.state?.uri, "spotify:track:x", "the next song never shows under this chart")
        XCTAssertEqual(playback.state?.position, 0)
        XCTAssertTrue(playback.endedPick)
        XCTAssertFalse(playback.session.movedOn)
        XCTAssertTrue(playback.session.showsBar(for: "a"))
        await playback.resumeAfterLinkLost(account: account)
        XCTAssertEqual(remote.plays, ["spotify:track:x", "spotify:track:x"])
    }

    // Intent (PLS-786 piece 1, end-of-pick pause): Spotify's Crossfade setting (0 to 12 seconds, in Spotify's Playback settings) starts the
    // next song up to 12 seconds before the pick ends. That is still the pick's end, not the person moving on.
    func testThePickEndingUnderTheLongestCrossfadeStillPauses() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        await playback.play(uri: "spotify:track:x", songID: "a", account: linkedAccount())
        remote.onState?(state("spotify:track:x", at: 291))
        remote.onState?(state("spotify:track:next", at: 0))
        XCTAssertEqual(remote.pauses, 1)
        XCTAssertTrue(playback.endedPick)
        XCTAssertFalse(playback.session.movedOn)
        XCTAssertEqual(playback.state?.uri, "spotify:track:x")
    }

    // Intent (PLS-786 piece 1, end-of-pick pause): once the pick plays again from the Spotify app, a later dropped link is not the ended pick.
    func testThePickPlayedAgainAfterItsEndIsNoLongerEnded() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = linkedAccount()
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(state("spotify:track:x", at: 290, readAt: Date().addingTimeInterval(-12)))
        remote.onState?(state("spotify:track:next", at: 0))
        XCTAssertTrue(playback.endedPick)
        remote.onState?(state("spotify:track:x", at: 30))
        XCTAssertEqual(playback.session.phase(for: "a"), .playing)
        remote.onConnection?(false)
        XCTAssertEqual(playback.session.phase(for: "a"), .linkLost)
        XCTAssertFalse(playback.endedPick, "the link dropped mid-song, so Play picks it up where it was, not at the start")
    }

    // Intent (PLS-786 piece 1): a track change in the middle of the song is the person's: the bar names it and offers Use for this song or
    // Back to the pick. Use saves it as the pick; Back plays the pick again.
    func testAnotherTrackMidSongOffersUseOrBack() async {
        let remote = StubRemote()
        let playback = SpotifyPlayback(remote: remote, installed: { true })
        let account = linkedAccount()
        let defaults = UserDefaults(suiteName: "moved-on-\(UUID().uuidString)")!
        await playback.play(uri: "spotify:track:x", songID: "a", account: account)
        remote.onState?(state("spotify:track:x", at: 40))
        remote.onState?(state("spotify:track:other", at: 3))
        XCTAssertTrue(playback.session.movedOn)
        XCTAssertEqual(playback.state?.uri, "spotify:track:other")
        XCTAssertEqual(remote.pauses, 0, "the person's own choice keeps playing")
        playback.useMovedOn(songID: "a", mode: .recording, store: RememberedRecordings(defaults: defaults))
        XCTAssertEqual(RememberedRecordings(defaults: defaults).track(for: "a")?.uri, "spotify:track:other")
        XCTAssertFalse(playback.session.movedOn)
        remote.onState?(state("spotify:track:third", at: 2))
        XCTAssertTrue(playback.session.movedOn, "the saved track is now the pick, so a further change offers the choice again")
        await playback.backToPick(account: account)
        XCTAssertEqual(remote.plays, ["spotify:track:x", "spotify:track:other"])
        XCTAssertFalse(playback.session.movedOn)
    }

    private func signedInTokens() -> SpotifyTokens {
        SpotifyTokens(accessToken: "access", refreshToken: "refresh", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
    }

    final class StubRemote: SpotifyRemote {
        var onState: ((SpotifyPlayerState) -> Void)?
        var onConnection: ((Bool) -> Void)?
        var reconnects: [String] = []
        var plays: [String] = []
        var cover: UIImage?
        func fetchCover() async -> UIImage? { cover }
        /// What the Spotify app says about on-demand play (Premium); nil is "does not say".
        var canPlay: Bool?
        func canPlayOnDemand() async -> Bool? { canPlay }
        var pauses = 0
        var seeks: [TimeInterval] = []
        var disconnects = 0
        func play(uri: String, token: String) { plays.append(uri) }
        func pause() { pauses += 1 }
        func resume() {}
        func seek(to seconds: TimeInterval) { seeks.append(seconds) }
        func disconnect() { disconnects += 1 }
        func reconnect(token: String) { reconnects.append(token) }
        func handle(url: URL) -> Bool { false }
    }
}
