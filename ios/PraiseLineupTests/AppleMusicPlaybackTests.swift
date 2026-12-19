// `AppleMusicPlaybackTests` covers access (a failed subscription read is not read as no subscription, and does not
// take away a working recording), search, play and the per-service pick against a stand-in for MusicKit;
// `AppleMusicStripUITests` launches with `-plState appleMusic=demo` and checks the strip (cover art, Open in Apple
// Music, and Stop taking the bar away), and that the Listen sheet offers Allow Apple Music beside Open in Spotify.

import XCTest

@testable import PraiseLineup

/// PLS-64 piece three: Apple Music plays the practised song behind Listen for anyone with a subscription, with Apple's own sign-in and offer.
/// A stand-in plays the part of MusicKit; the real one needs a device signed in to Apple Music.
@MainActor
final class AppleMusicPlaybackTests: XCTestCase {
    final class FakeService: AppleMusicService {
        var isAuthorized: Bool?
        var subscribed = true
        var failSubscriptionRead = false
        var catalog: [AppleMusicTrack] = []
        var asked = 0
        var playing = false
        var position: TimeInterval = 0
        var playedIDs: [String] = []
        var failPlay = false
        var onChange: (() -> Void)?
        var artworkURL: URL?
        var songURL: URL?
        var isPlaying: Bool { playing }
        func requestAuthorization() async -> Bool {
            asked += 1
            isAuthorized = true
            return true
        }
        func canPlayCatalog() async throws -> Bool {
            if failSubscriptionRead { throw CocoaError(.fileReadUnknown) }
            return subscribed
        }
        func search(title: String) async throws -> [AppleMusicTrack] { catalog }
        func play(_ track: AppleMusicTrack) async throws {
            if failPlay { throw CocoaError(.fileNoSuchFile) }
            playedIDs.append(track.id)
            playing = true
        }
        func pause() { playing = false }
        func resume() { playing = true }
        func seek(to seconds: TimeInterval) { position = seconds }
        func stop() { playing = false }
    }

    private let track = AppleMusicTrack(id: "1", title: "Who You Say I Am", artist: "Hillsong Worship", duration: 303)

    // Intent: nobody is asked until they tap Allow; the answer decides what Listen offers (Apple's sheet, Settings, Apple's offer, or the picker).
    func testAccessFollowsApplesAnswerAndSubscription() async {
        let service = FakeService()
        let apple = AppleMusicPlayback(service: service)
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .notAsked)
        XCTAssertEqual(service.asked, 0, "reading must not show Apple's sheet")
        await apple.requestAccess()
        XCTAssertEqual(apple.access, .ready)
        service.subscribed = false
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .noSubscription)
        service.isAuthorized = false
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .denied)
        await apple.requestAccess()
        XCTAssertEqual(service.asked, 1, "a refusal is changed in Settings, not asked again")
    }

    // Intent: a subscription read that fails is not "no subscription" (nobody is offered Apple's plans), and it never takes away a working recording.
    func testFailedSubscriptionReadIsNotNoSubscription() async {
        let service = FakeService()
        service.isAuthorized = true
        service.failSubscriptionRead = true
        let apple = AppleMusicPlayback(service: service)
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .unreadable)
        service.failSubscriptionRead = false
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .ready)
        service.failSubscriptionRead = true
        await apple.refreshAccess()
        XCTAssertEqual(apple.access, .ready, "a failed read keeps what was known")
    }

    // Intent: the pick sheet shows at most 10 recordings, as Spotify's does.
    func testSearchShowsAtMostTen() async throws {
        let service = FakeService()
        service.catalog = (0..<14).map { AppleMusicTrack(id: "\($0)", title: "T\($0)", artist: "A", duration: 1) }
        let found = try await AppleMusicPlayback(service: service).search(title: "T")
        XCTAssertEqual(found.count, 10)
        XCTAssertEqual(found.first?.id, "0")
    }

    // Intent: the strip shows the playing recording, pauses and resumes it, and seeks.
    func testPlayTogglePauseAndSeek() async {
        let service = FakeService()
        let apple = AppleMusicPlayback(service: service)
        await apple.play(track, songID: "song-1")
        XCTAssertEqual(service.playedIDs, ["1"])
        XCTAssertEqual(apple.session.phase(for: "song-1"), .playing)
        XCTAssertEqual(apple.state?.title, "Who You Say I Am")
        XCTAssertEqual(apple.state?.duration, 303)
        XCTAssertTrue(apple.isPlaying)
        apple.toggle()
        XCTAssertFalse(apple.isPlaying)
        apple.toggle()
        XCTAssertTrue(apple.isPlaying)
        apple.seek(to: 120)
        XCTAssertEqual(apple.state?.position, 120)
        apple.pause()
        XCTAssertFalse(apple.isPlaying)
        XCTAssertTrue(apple.hasRecording)
        apple.stop()
        XCTAssertFalse(apple.hasRecording)
    }

    // Intent (captain: Spotify and Apple Music work the same): the bar shows the cover read from Apple's address for the song and opens the
    // song at Apple's own address; Stop takes both away.
    func testTheBarGetsApplesCoverAndSongAddress() async {
        let service = FakeService()
        service.artworkURL = URL(string: "https://example.invalid/cover.jpg")
        service.songURL = URL(string: "https://music.apple.com/us/song/who-you-say-i-am/1")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        var asked: [URL] = []
        let apple = AppleMusicPlayback(
            service: service,
            loadImage: {
                asked.append($0)
                return image
            })
        await apple.play(track, songID: "song-1")
        let deadline = ContinuousClock.now + .seconds(2)
        while apple.cover == nil, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(apple.cover === image)
        XCTAssertEqual(asked, [URL(string: "https://example.invalid/cover.jpg")!])
        XCTAssertEqual(apple.openLink?.absoluteString, "https://music.apple.com/us/song/who-you-say-i-am/1")
        apple.stop()
        XCTAssertNil(apple.cover)
        XCTAssertNil(apple.openLink)
        XCTAssertEqual(apple.session.phase(for: "song-1"), .idle)
    }

    // Intent: when Apple Music cannot play the pick, the person gets a plain message and no strip.
    func testFailedPlayShowsAMessageAndNoStrip() async {
        let service = FakeService()
        service.failPlay = true
        let apple = AppleMusicPlayback(service: service)
        await apple.play(track, songID: "song-1")
        XCTAssertNil(apple.state)
        if case .problem(.message) = apple.session.phase(for: "song-1") {} else { XCTFail("no message") }
    }

    // Intent: the pick is remembered per song on this device, one per service, so a Spotify pick and an Apple Music pick do not replace each other.
    func testPickIsRememberedPerSongAndServiceOnThisDevice() {
        let defaults = UserDefaults(suiteName: "AppleMusicPlaybackTests-\(UUID().uuidString)")!
        let store = RememberedRecordings(defaults: defaults)
        XCTAssertNil(store.appleTrack(for: "song-1"))
        store.setAppleTrack(track, for: "song-1")
        store.setTrack(SpotifyTrack(uri: "spotify:track:abc", title: "S", artist: "A"), for: "song-1")
        XCTAssertEqual(store.appleTrack(for: "song-1"), track)
        XCTAssertNil(store.appleTrack(for: "song-2"))
        XCTAssertEqual(store.playableURI(for: "song-1"), "spotify:track:abc")
        store.setAppleTrack(nil, for: "song-1")
        XCTAssertNil(store.appleTrack(for: "song-1"))
        XCTAssertNotNil(store.track(for: "song-1"))
    }
}
