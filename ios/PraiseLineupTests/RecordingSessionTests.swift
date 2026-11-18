import XCTest
@testable import PraiseLineup

/// PLS-400 candidate 8: each song's recording has its own phase, and both players report to one session.
@MainActor
final class RecordingSessionTests: XCTestCase {
    private let track = AppleMusicTrack(id: "1", title: "Who You Say I Am", artist: "Hillsong Worship", duration: 303)
    private let other = AppleMusicTrack(id: "2", title: "Another", artist: "Someone", duration: 200)

    final class Service: AppleMusicService {
        var isAuthorized: Bool? = true
        var playing = false
        var stops = 0
        /// The tracks given to the player, in order: the last one is what sounds while `playing`.
        var queued: [String] = []
        var failNext = false
        /// A start waits here until the test lets it go, to play a song change mid-start.
        var gate: CheckedContinuation<Void, Never>?
        var holdNext = false
        var onChange: (() -> Void)?
        var position: TimeInterval { 0 }
        var isPlaying: Bool { playing }
        func requestAuthorization() async -> Bool { true }
        func canPlayCatalog() async -> Bool { true }
        func search(title: String) async throws -> [AppleMusicTrack] { [] }
        func play(_ track: AppleMusicTrack) async throws {
            if holdNext { holdNext = false; await withCheckedContinuation { gate = $0 } }
            if failNext { failNext = false; throw CocoaError(.fileNoSuchFile) }
            queued.append(track.id)
            playing = true
        }
        func pause() { playing = false }
        func resume() { playing = true }
        func seek(to seconds: TimeInterval) {}
        func stop() { playing = false; stops += 1 }
        /// Waits until a held start is waiting at the gate.
        func held() async { while gate == nil { await Task.yield() } }
    }

    final class Remote: SpotifyRemote {
        var onState: ((SpotifyPlayerState) -> Void)?
        var onConnection: ((Bool) -> Void)?
        var pauses = 0
        var disconnects = 0
        var reconnects: [String] = []
        var plays: [String] = []
        func play(uri: String, token: String) { plays.append(uri) }
        func reconnect(token: String) { reconnects.append(token) }
        func pause() { pauses += 1 }
        func resume() {}
        func seek(to seconds: TimeInterval) {}
        func disconnect() { disconnects += 1 }
        func handle(url: URL) -> Bool { false }
    }

    // Intent: one song's error shows on that song only (it showed on every song).
    func testAFailureBelongsToItsSong() async {
        let service = Service(); service.failNext = true
        let apple = AppleMusicPlayback(service: service)
        await apple.play(track, songID: "a")
        XCTAssertNotNil(apple.session.phase(for: "a").message)
        XCTAssertEqual(apple.session.phase(for: "b"), .idle)
    }

    // Intent: a failed start stops the recording that played before it, so no recording sounds with no control.
    func testFailedStartStopsTheOldRecording() async {
        let service = Service()
        let apple = AppleMusicPlayback(service: service)
        await apple.play(track, songID: "a")
        XCTAssertTrue(service.playing)
        service.failNext = true
        await apple.play(other, songID: "b")
        XCTAssertFalse(service.playing)
        XCTAssertNil(apple.state)
        XCTAssertEqual(apple.session.phase(for: "a"), .idle)
    }

    // Intent: nothing shows while starting is wrong: the song reads Starting, and the old song's title is not under the new song.
    func testStartingIsShownAndNeverWithTheOldTitle() async {
        let service = Service()
        let apple = AppleMusicPlayback(service: service)
        await apple.play(track, songID: "a")
        XCTAssertEqual(apple.state?.title, "Who You Say I Am")
        service.holdNext = true
        let start = Task { await apple.play(other, songID: "b") }
        await service.held()
        XCTAssertEqual(apple.session.phase(for: "b"), .starting)
        XCTAssertNil(apple.state, "the last song's title waits for the new one")
        service.gate?.resume()
        await start.value
        XCTAssertEqual(apple.session.phase(for: "b"), .playing)
        XCTAssertEqual(apple.state?.title, "Another")
    }

    // Intent: a start that answers after the person moved to another song does not take over the session or the sound.
    func testALateStartDoesNotReplaceANewerOne() async {
        let service = Service()
        let apple = AppleMusicPlayback(service: service)
        service.holdNext = true
        let late = Task { await apple.play(track, songID: "a") }
        await service.held()
        let newer = Task { await apple.play(other, songID: "b") }
        for _ in 0..<20 { await Task.yield() }
        service.gate?.resume()
        await late.value
        await newer.value
        XCTAssertEqual(apple.session.phase(for: "b"), .playing)
        XCTAssertEqual(apple.session.phase(for: "a"), .idle)
        XCTAssertEqual(apple.state?.title, "Another")
        XCTAssertTrue(service.playing)
        XCTAssertEqual(service.queued.last, other.id, "the newer song is the one that sounds")
    }

    // Intent: an Apple Music start that answers after a Spotify start took over does not sound with no strip to stop it.
    func testALateAppleStartAfterSpotifyTookOverStaysSilent() async {
        let service = Service()
        let apple = AppleMusicPlayback(service: service)
        service.holdNext = true
        let late = Task { await apple.play(track, songID: "a") }
        await service.held()
        apple.session.handle(.start(songID: "b", service: .spotify))
        service.gate?.resume()
        await late.value
        XCTAssertFalse(service.playing)
        XCTAssertNil(apple.state)
        XCTAssertEqual(apple.session.phase(for: "b"), .starting)
    }

    // Intent: a Spotify start that failed is dropped, and a late answer from Spotify is paused instead of sounding with no control.
    func testAFailedSpotifyStartNeverSounds() async {
        let remote = Remote()
        let spotify = SpotifyPlayback(remote: remote, installed: { true })
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(), transport: { _ in (Data(), 500) })
        await spotify.play(uri: "spotify:track:x", songID: "a", account: account)
        XCTAssertNotNil(spotify.session.phase(for: "a").message)
        XCTAssertEqual(remote.disconnects, 1, "the connect that was asked for is dropped")
        let pauses = remote.pauses
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 0, duration: 100, isPaused: false, readAt: Date()))
        XCTAssertEqual(remote.pauses, pauses + 1)
        XCTAssertNil(spotify.state)
        XCTAssertNotNil(spotify.session.phase(for: "a").message)
    }

    // Intent: trying Spotify on a phone without it stops Apple Music with its strip, so nothing sounds without a control, and says so on that song.
    func testSpotifyNotInstalledStopsTheOtherPlayerAndSaysSo() async {
        let service = Service()
        let apple = AppleMusicPlayback(service: service)
        let spotify = SpotifyPlayback(remote: Remote(), installed: { false }, session: apple.session)
        await apple.play(track, songID: "a")
        let account = SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage(), transport: { _ in (Data(), 500) })
        await spotify.play(uri: "spotify:track:x", songID: "b", account: account)
        XCTAssertEqual(service.stops, 1)
        XCTAssertFalse(service.playing)
        XCTAssertNil(apple.state)
        XCTAssertEqual(apple.session.phase(for: "a"), .idle)
        XCTAssertEqual(apple.session.phase(for: "b"), .problem(.notInstalled))
    }

    // Intent: the Spotify app closing under a recording that plays says so; a stop afterwards is silent.
    func testLinkLostAndStop() {
        let session = RecordingSession()
        session.handle(.start(songID: "a", service: .spotify))
        session.handle(.playing(.spotify))
        session.handle(.linkLost(.spotify))
        XCTAssertEqual(session.phase(for: "a"), .linkLost)
        XCTAssertNotNil(session.phase(for: "a").message)
        session.handle(.stopped(.spotify))
        XCTAssertEqual(session.phase(for: "a"), .idle)
        session.handle(.linkLost(.spotify))
        XCTAssertEqual(session.phase(for: "a"), .idle)
    }

    // Intent: a recording from the other service stops when another starts, and a push from the replaced one is not heard.
    func testStartingOneServiceStopsTheOther() {
        let session = RecordingSession()
        var stopped: [RecordingService] = []
        session.register(.spotify) { stopped.append(.spotify) }
        session.register(.appleMusic) { stopped.append(.appleMusic) }
        session.handle(.start(songID: "a", service: .spotify))
        session.handle(.start(songID: "b", service: .appleMusic))
        XCTAssertEqual(stopped, [.spotify])
        session.handle(.playing(.spotify))
        XCTAssertEqual(session.phase(for: "b"), .starting)
    }

    // Intent: the rule for which service plays a song is written once: Spotify when connected with a pick, else Apple Music when ready.
    func testSourceRule() {
        let defaults = UserDefaults(suiteName: "RecordingSessionTests-\(UUID().uuidString)")!
        let remembered = RememberedRecordings(defaults: defaults)
        remembered.setAppleTrack(track, for: "a")
        XCTAssertEqual(RecordingSession.source(for: "a", spotifyConnected: false, appleReady: true, remembered: remembered), .appleMusic(track))
        XCTAssertNil(RecordingSession.source(for: "a", spotifyConnected: true, appleReady: true, remembered: remembered), "connected Spotify without a Spotify pick plays nothing, as before")
        XCTAssertNil(RecordingSession.source(for: "a", spotifyConnected: false, appleReady: false, remembered: remembered))
        remembered.setTrack(SpotifyTrack(uri: "spotify:track:x", title: "S", artist: "A"), for: "a")
        XCTAssertEqual(RecordingSession.source(for: "a", spotifyConnected: true, appleReady: true, remembered: remembered), .spotify(uri: "spotify:track:x"))
    }
}
