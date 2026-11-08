import Foundation
import MusicKit
import Combine

/// One Apple Music recording found for a song, or the one a song remembers on this device (PLS-64 piece three).
struct AppleMusicTrack: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var duration: TimeInterval
}

/// What this person can do with Apple Music in the app.
enum AppleMusicAccess: Equatable {
    /// Not read yet.
    case unknown
    /// Apple's permission sheet has not been shown.
    case notAsked
    /// The person said no (or Screen Time forbids it); only Settings can change that.
    case denied
    /// Allowed, but no Apple Music subscription: full songs cannot play, and Apple has an offer.
    case noSubscription
    case ready
}

/// Apple's MusicKit. The real one talks to Apple Music with the person's own account (no key or secret of ours); tests use a stand-in.
@MainActor
protocol AppleMusicService: AnyObject {
    /// nil until Apple's permission sheet has been answered.
    var isAuthorized: Bool? { get }
    func requestAuthorization() async -> Bool
    func canPlayCatalog() async -> Bool
    /// The catalog's songs for a title, at most 10, in Apple's order.
    func search(title: String) async throws -> [AppleMusicTrack]
    func play(_ track: AppleMusicTrack) async throws
    func pause()
    func resume()
    func seek(to seconds: TimeInterval)
    func stop()
    var position: TimeInterval { get }
    var isPlaying: Bool { get }
    /// Called when Apple's player starts, pauses or stops.
    var onChange: (() -> Void)? { get set }
}

/// The recording that plays from Apple Music while the chart stays on screen. Shaped like `SpotifyPlayback` so the strip and stage control show either.
@MainActor @Observable
final class AppleMusicPlayback {
    enum Status: Equatable { case idle, failed(String) }

    static let searchLimit = 10

    private(set) var access: AppleMusicAccess = .unknown
    private(set) var state: SpotifyPlayerState?
    private(set) var status: Status = .idle
    /// The song whose recording was started, so stage mode can tell a song change from the same song.
    private(set) var songID: String?
    private var current: AppleMusicTrack?
    private let service: AppleMusicService

    init(service: AppleMusicService? = nil) {
        self.service = service ?? MusicKitService()
        self.service.onChange = { [weak self] in self?.refresh() }
    }

    var isPlaying: Bool { state.map { !$0.isPaused } ?? false }
    var hasRecording: Bool { state != nil }

    /// Reads where Apple Music stands without showing anything: the permission and, when allowed, the subscription.
    func refreshAccess() async {
        switch service.isAuthorized {
        case nil: access = .notAsked
        case false?: access = .denied
        case true?: access = await service.canPlayCatalog() ? .ready : .noSubscription
        }
    }

    /// Shows Apple's permission sheet once; later calls only read the answer.
    func requestAccess() async {
        if service.isAuthorized == nil { _ = await service.requestAuthorization() }
        await refreshAccess()
    }

    func search(title: String) async throws -> [AppleMusicTrack] {
        Array(try await service.search(title: title).prefix(Self.searchLimit))
    }

    func play(_ track: AppleMusicTrack, songID: String) async {
        status = .idle
        do {
            current = track
            self.songID = songID
            try await service.play(track)
            refresh()
        } catch {
            current = nil; state = nil; self.songID = nil
            status = .failed("Apple Music could not play that recording. Check your connection and try again.")
        }
    }

    func toggle() { guard let state else { return }; state.isPaused ? service.resume() : service.pause(); refresh() }
    func pause() { if isPlaying { service.pause(); refresh() } }
    func seek(to seconds: TimeInterval) { service.seek(to: seconds); refresh() }

    func stop() { service.stop(); current = nil; state = nil; songID = nil; status = .idle }

    /// Rebuilds what the strip shows from Apple's player.
    func refresh() {
        guard let current else { state = nil; return }
        state = SpotifyPlayerState(uri: current.id, title: current.title, artist: current.artist, position: service.position, duration: current.duration,
                                   isPaused: !service.isPlaying, readAt: Date())
    }

    /// Test launches only (`-peState appleMusic=demo`): a recording already playing for the song, so the strip and stage control can be seen without Apple Music.
    func showDemo(songID: String) {
        access = .ready
        self.songID = songID
        state = SpotifyPlayerState(uri: "demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: false, readAt: Date())
    }
}

/// A service that does nothing, for the `-peState appleMusic=demo` test launch.
@MainActor final class DemoAppleMusic: AppleMusicService {
    var isAuthorized: Bool? { true }
    func requestAuthorization() async -> Bool { true }
    func canPlayCatalog() async -> Bool { true }
    func search(title: String) async throws -> [AppleMusicTrack] { [] }
    func play(_ track: AppleMusicTrack) async throws {}
    func pause() {}
    func resume() {}
    func seek(to seconds: TimeInterval) {}
    func stop() {}
    var position: TimeInterval { 0 }
    var isPlaying: Bool { false }
    var onChange: (() -> Void)?
}

/// The real service: MusicKit's catalog search and the app's own Apple Music player.
@MainActor
final class MusicKitService: AppleMusicService {
    var onChange: (() -> Void)?
    private var observation: AnyCancellable?
    private var player: ApplicationMusicPlayer { .shared }

    var isAuthorized: Bool? {
        switch MusicAuthorization.currentStatus {
        case .notDetermined: nil
        case .authorized: true
        default: false
        }
    }

    func requestAuthorization() async -> Bool { await MusicAuthorization.request() == .authorized }

    func canPlayCatalog() async -> Bool {
        (try? await MusicSubscription.current.canPlayCatalogContent) ?? false
    }

    func search(title: String) async throws -> [AppleMusicTrack] {
        var request = MusicCatalogSearchRequest(term: title.trimmingCharacters(in: .whitespacesAndNewlines), types: [MusicKit.Song.self])
        request.limit = AppleMusicPlayback.searchLimit
        return try await request.response().songs.map { AppleMusicTrack(id: $0.id.rawValue, title: $0.title, artist: $0.artistName, duration: $0.duration ?? 0) }
    }

    func play(_ track: AppleMusicTrack) async throws {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(track.id))
        guard let song = try await request.response().items.first else { throw CocoaError(.fileNoSuchFile) }
        player.queue = [song]
        if observation == nil {
            // MusicKit tells before the change lands, so read the player on the next turn.
            observation = player.state.objectWillChange.sink { [weak self] _ in Task { @MainActor in self?.onChange?() } }
        }
        try await startPlayer()
    }

    /// MusicKit's play() is not tied to the main actor; this player is only ever used from it.
    private func startPlayer() async throws {
        nonisolated(unsafe) let player = player
        try await player.play()
    }

    func pause() { player.pause() }
    func resume() { Task { try? await startPlayer() } }
    func seek(to seconds: TimeInterval) { player.playbackTime = seconds }
    func stop() { player.stop() }
    var position: TimeInterval { player.playbackTime }
    var isPlaying: Bool { player.state.playbackStatus == .playing }
}
