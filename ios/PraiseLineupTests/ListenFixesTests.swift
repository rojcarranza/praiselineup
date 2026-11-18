import XCTest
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
        SongDTO(id: id, starter: false, title: title, artist: "", writers: "W", copyright: "C", publisher: "", ccliSongNumber: "",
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
        let store = ChurchStore(directory: nil, listenDefaults: d)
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
        let store = ChurchStore(directory: nil, listenDefaults: d)
        let starter = try XCTUnwrap(SampleChurch.bundled.first).id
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

    // Review round 2: the starter's picks are copied once, at adoption; a pick then cleared on the group's copy stays cleared after a relaunch.
    func testAPickClearedOnAnAdoptedStarterStaysClearedOnOpen() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-listen-\(UUID().uuidString)")
        let d = defaults()
        let remembered = RememberedRecordings(defaults: d)
        let store = ChurchStore(directory: dir, listenDefaults: d)
        let starter = try XCTUnwrap(SampleChurch.bundled.first).id
        store.mutate { $0.sync = SyncState(churchID: UUID()) }
        fill(remembered, starter)
        let server = UUID()
        store.markAdopted(starter)
        store.applySaved(syncedDTO(id: server, title: "Adopted"), replacing: starter)
        remembered.setMode(.recording, for: server.uuidString)
        _ = ChurchStore(directory: dir, listenDefaults: d)
        XCTAssertEqual(remembered.mode(for: server.uuidString), .recording)
        XCTAssertEqual(remembered.mode(for: starter), .singAlong)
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
        let store = ChurchStore(directory: nil, listenDefaults: d)
        store.mutate { $0.sync = SyncState(churchID: UUID()) }
        RememberedPlaylists(defaults: d).set("p1", for: "local-date")
        store.renameService("local-date", to: "server-date")
        XCTAssertEqual(RememberedPlaylists(defaults: d).id(for: "server-date"), "p1")
        XCTAssertNil(RememberedPlaylists(defaults: d).id(for: "local-date"))
    }

    // Intent: a pick stranded by an earlier rename (before this fix) comes back when the app opens, unless another song now uses the old id.
    func testAPickStrandedByAnEarlierRenameIsMovedOnOpen() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-listen-\(UUID().uuidString)")
        let d = defaults()
        let first = ChurchStore(directory: dir, listenDefaults: defaults())
        let local = "local-song"
        first.mutate { $0.sync = SyncState(churchID: UUID()) }
        first.renameSong(local, to: "server-song")
        d.set("https://open.spotify.com/track/x", forKey: "spotifyLink.\(local)")
        _ = ChurchStore(directory: dir, listenDefaults: d)
        XCTAssertEqual(d.string(forKey: "spotifyLink.server-song"), "https://open.spotify.com/track/x")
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
        XCTAssertFalse(playback.hasRecording)
        remote.onState?(SpotifyPlayerState(uri: "spotify:track:x", title: "S", artist: "A", position: 9, duration: 100, isPaused: false, readAt: Date()))
        XCTAssertEqual(playback.session.phase(for: "a"), .playing)
        XCTAssertEqual(playback.state?.uri, "spotify:track:x")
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
        let service = RecordingSessionTests.Service(); service.holdNext = true; service.failNext = true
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
            await account.connect { _ in opened += 1; try await Task.sleep(for: .milliseconds(100)); throw CancellationError() }
        }
        while !account.isConnecting { await Task.yield() }
        await account.connect { _ in opened += 1; throw CancellationError() }
        await first.value
        XCTAssertEqual(opened, 1)
        XCTAssertFalse(account.isConnecting)
    }

    private func signedInTokens() -> SpotifyTokens {
        SpotifyTokens(accessToken: "access", refreshToken: "refresh", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
    }

    final class StubRemote: SpotifyRemote {
        var onState: ((SpotifyPlayerState) -> Void)?
        var onConnection: ((Bool) -> Void)?
        var reconnects: [String] = []
        var plays: [String] = []
        func play(uri: String, token: String) { plays.append(uri) }
        func pause() {}
        func resume() {}
        func seek(to seconds: TimeInterval) {}
        func disconnect() {}
        func reconnect(token: String) { reconnects.append(token) }
        func handle(url: URL) -> Bool { false }
    }
}
