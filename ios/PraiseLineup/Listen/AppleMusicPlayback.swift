import Combine
import Domain
import Foundation
import MusicKit
import UIKit

/// One Apple Music recording found for a song, or the one a song remembers on this device (PLS-64 piece three).
struct AppleMusicTrack: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var duration: TimeInterval

    /// The song's catalog address, which opens it in the Music app.
    var openURL: URL? { URL(string: "https://music.apple.com/song/\(id)") }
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
    /// Allowed, but Apple would not say whether there is a subscription (no connection, privacy terms not accepted): nothing is known, so no
    /// offer is made and the person can try again.
    case unreadable
    case ready
}

/// Apple's MusicKit. The real one talks to Apple Music with the person's own account (no key or secret of ours); tests use a stand-in.
@MainActor
protocol AppleMusicService: AnyObject {
    /// nil until Apple's permission sheet has been answered.
    var isAuthorized: Bool? { get }
    func requestAuthorization() async -> Bool
    /// Throws when Apple cannot say; that is not the same answer as no subscription.
    func canPlayCatalog() async throws -> Bool
    /// The catalog's songs for a title, at most 10, in Apple's order.
    func search(title: String) async throws -> [AppleMusicTrack]
    func play(_ track: AppleMusicTrack) async throws
    func pause()
    func resume()
    func seek(to seconds: TimeInterval)
    func stop()
    var position: TimeInterval { get }
    var isPlaying: Bool { get }
    /// Where the cover art of the song in the player is read from; nil when it has none.
    var artworkURL: URL? { get }
    /// Apple's own address of the song in the player, which opens it in the Music app; nil when Apple gives none.
    var songURL: URL? { get }
    /// Called when Apple's player starts, pauses or stops.
    var onChange: (() -> Void)? { get set }
}

extension AppleMusicService {
    var artworkURL: URL? { nil }
    var songURL: URL? { nil }
}

/// A playlist this app made in the person's Apple Music library.
struct AppleMusicPlaylist: Equatable {
    var id: String
    /// Where it opens in Apple Music; nil when Apple gives no address for it.
    var url: URL?
}

/// The person's own Apple Music library, for a date's playlist (PLS-333): the catalog's songs by id or title, and the playlists this app made.
/// MusicKit lets an app change only the playlists it made itself.
@MainActor
protocol AppleMusicLibrary: AnyObject {
    /// The catalog's songs for a title, at most 10, in Apple's order.
    func search(title: String) async throws -> [AppleMusicTrack]
    /// The catalog's songs with these ids; an id the person's country does not have is left out.
    func tracks(ids: [String]) async throws -> [AppleMusicTrack]
    /// Gives the playlist this app made with that id these songs, name and description when it is still in the library; otherwise makes a
    /// new playlist. Returns the playlist saved.
    func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist
}

/// The recording that plays from Apple Music while the chart stays on screen. Shaped like `SpotifyPlayback` so the strip and stage control show either.
@MainActor @Observable
final class AppleMusicPlayback {
    static let searchLimit = 10

    private(set) var access: AppleMusicAccess = .unknown
    private(set) var state: SpotifyPlayerState?
    /// The cover art of the song in `state`, once it is read.
    private(set) var cover: UIImage?
    private var coverURL: URL?
    /// Where the song in `state` opens in the Music app.
    private(set) var openLink: URL?
    /// Reads a cover from its address; a test gives a stand-in.
    private let loadImage: (URL) async -> UIImage?
    /// What each song's recording is doing; the strip, the stage control and Listen read it.
    let session: RecordingSession
    private var current: AppleMusicTrack?
    private var lastStart: Task<Void, Never>?
    private let service: AppleMusicService
    /// Where a date's playlist is made: MusicKit, or the stand-in a test or the demo launch gives.
    let library: AppleMusicLibrary
    /// Where an artist's releases are read: MusicKit's catalog, or the stand-in a test or the demo launch gives.
    let releases: AppleMusicReleases

    init(
        service: AppleMusicService? = nil, library: AppleMusicLibrary? = nil, releases: AppleMusicReleases? = nil,
        session: RecordingSession = RecordingSession(),
        loadImage: @escaping (URL) async -> UIImage? = { url in (try? await URLSession.keepingNoAnswers.data(from: url)).flatMap { UIImage(data: $0.0) } }
    ) {
        self.session = session
        self.loadImage = loadImage
        let musicKit = MusicKitService()
        self.service = service ?? musicKit
        self.library = library ?? musicKit
        self.releases = releases ?? musicKit
        self.service.onChange = { [weak self] in self?.refresh() }
        session.register(.appleMusic, stop: { [weak self] in self?.stop() }, pause: { [weak self] in self?.pause() })
    }

    var isPlaying: Bool { state.map { !$0.isPaused } ?? false }
    var hasRecording: Bool { state != nil }

    /// Reads where Apple Music stands without showing anything: the permission and, when allowed, the subscription.
    func refreshAccess() async {
        switch service.isAuthorized {
        case nil: access = .notAsked
        case false?: access = .denied
        case true?:
            do {
                access = try await service.canPlayCatalog() ? .ready : .noSubscription
            } catch is CancellationError {
                // The read was cut short (a sheet closed); what was known stays.
            } catch {
                // A read that fails once must not take away a recording that already works.
                if access != .ready { access = .unreadable }
            }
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

    func play(_ track: AppleMusicTrack, songID: String, mode: RecordingMode = .recording) async {
        // The last song's title and position must not show under this song while Apple Music starts.
        state = nil
        current = track
        let start = session.handle(.start(songID: songID, service: .appleMusic, mode: mode))
        // Starts run one at a time, so the newest start is the last to give Apple's player its queue.
        let previous = lastStart
        previous?.cancel()
        let run = Task {
            await previous?.value
            await begin(track, start: start)
        }
        lastStart = run
        await run.value
    }

    private func begin(_ track: AppleMusicTrack, start: Int) async {
        do {
            try await service.play(track)
            guard session.isCurrent(start), session.plays(.appleMusic) else {
                // The recording was stopped or another player took over while this one waited: it must not sound.
                if !session.plays(.appleMusic) { service.stop() }
                return
            }
            refresh()
            session.handle(.playing(.appleMusic))
        } catch {
            guard session.isCurrent(start), session.plays(.appleMusic) else { return }
            // The old recording must not go on sounding with no strip to stop it.
            service.stop()
            current = nil
            state = nil
            session.handle(
                .failed(
                    start: start, service: .appleMusic,
                    .message(String(localized: "Apple Music could not play that recording. Check your connection and try again."))))
        }
    }

    func toggle() {
        guard let state else { return }
        state.isPaused ? service.resume() : service.pause()
        refresh()
    }
    func pause() {
        if isPlaying {
            service.pause()
            refresh()
        }
    }
    func seek(to seconds: TimeInterval) {
        service.seek(to: seconds)
        refresh()
    }

    func stop() {
        lastStart?.cancel()
        service.stop()
        current = nil
        state = nil
        cover = nil
        coverURL = nil
        openLink = nil
        session.handle(.stopped(.appleMusic))
    }

    /// Rebuilds what the strip shows from Apple's player.
    func refresh() {
        guard let current else {
            state = nil
            return
        }
        state = SpotifyPlayerState(
            uri: current.id, title: current.title, artist: current.artist, position: service.position, duration: current.duration,
            isPaused: !service.isPlaying, readAt: Date())
        openLink = service.songURL
        loadCover(from: service.artworkURL)
    }

    private func loadCover(from url: URL?) {
        guard url != coverURL else { return }
        coverURL = url
        cover = nil
        guard let url else { return }
        Task { [weak self] in
            guard let self, let image = await loadImage(url), coverURL == url else { return }
            cover = image
        }
    }

    #if DEBUG
        /// Test launches only (`-plState appleMusic=demo`): a recording already playing for the song, so the strip and stage control can be seen without Apple Music.
        func showDemo(songID: String) {
            access = .ready
            session.showDemo(songID: songID, service: .appleMusic)
            // `current` is what `refresh()` rebuilds the state from: without it a seek in the demo would clear the strip.
            current = AppleMusicTrack(id: "demo", title: "Who You Say I Am", artist: "Hillsong Worship", duration: 303)
            state = SpotifyPlayerState(
                uri: "demo", title: "Who You Say I Am", artist: "Hillsong Worship", position: 74, duration: 303, isPaused: false, readAt: Date())
            cover = DemoCover.image
            openLink = URL(string: "https://music.apple.com/")
        }
    #endif
}

#if DEBUG
    /// A service that does nothing, for the `-plState appleMusic=demo` test launch.
    @MainActor final class DemoAppleMusic: AppleMusicService {
        var isAuthorized: Bool? { true }
        func requestAuthorization() async -> Bool { true }
        func canPlayCatalog() async -> Bool { true }
        /// A sing-along search finds three versions of the title, two with a key in their title; a recording search finds none.
        func search(title: String) async throws -> [AppleMusicTrack] {
            guard let word = SingAlong.words.first(where: { title.hasSuffix(" " + $0) }) else { return [] }
            let base = String(title.dropLast(word.count + 1))
            return [
                AppleMusicTrack(
                    id: "demo-\(base)-low", title: "\(base) (Low Key - E - Performance Backing Track)", artist: "Demo backing tracks", duration: 240),
                AppleMusicTrack(
                    id: "demo-\(base)-medium", title: "\(base) (Medium Key - G - Performance Backing Track)", artist: "Demo backing tracks", duration: 240),
                AppleMusicTrack(id: "demo-\(base)-plain", title: "\(base) (Instrumental)", artist: "Demo instrumentals", duration: 240),
            ]
        }
        func play(_ track: AppleMusicTrack) async throws {}
        func pause() {}
        func resume() {}
        /// The demo recording plays on from the second it is moved to, so a test sees where a button took the bar.
        func seek(to seconds: TimeInterval) {
            position = seconds
            isPlaying = true
        }
        func stop() {}
        private(set) var position: TimeInterval = 0
        private(set) var isPlaying = false
        var onChange: (() -> Void)?
    }
#endif

#if DEBUG
    /// The `-plState appleMusic=demo` stand-in for the library, for pictures and UI tests: Apple Music finds every title but Come Thou Fount and
    /// every linked song, and a playlist is saved without reaching Apple Music.
    @MainActor final class DemoAppleMusicLibrary: AppleMusicLibrary {
        func search(title: String) async throws -> [AppleMusicTrack] {
            title.localizedCaseInsensitiveContains("Fount") ? [] : [AppleMusicTrack(id: "demo-\(title)", title: title, artist: "Demo recording", duration: 240)]
        }
        func tracks(ids: [String]) async throws -> [AppleMusicTrack] {
            ids.map { AppleMusicTrack(id: $0, title: "Linked recording", artist: "Demo recording", duration: 240) }
        }
        func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist {
            AppleMusicPlaylist(id: id ?? "demo-playlist", url: nil)
        }
    }
#endif

#if DEBUG
    /// The `-plState appleMusic=demo` stand-in for artists' releases: every artist has one single out this month and an album from last year.
    @MainActor final class DemoAppleMusicReleases: AppleMusicReleases {
        func releases(ofArtist name: String) async throws -> [ArtistRelease] {
            let now = Date()
            return [
                ArtistRelease(id: "demo-new-\(name)", title: "New Mercies", artist: name, date: now.addingTimeInterval(-86_400 * 9), kind: .single, url: nil),
                ArtistRelease(id: "demo-old-\(name)", title: "Older Songs", artist: name, date: now.addingTimeInterval(-86_400 * 400), kind: .album, url: nil),
            ]
        }
    }
#endif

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

    func canPlayCatalog() async throws -> Bool {
        try await MusicSubscription.current.canPlayCatalogContent
    }

    func search(title: String) async throws -> [AppleMusicTrack] {
        var request = MusicCatalogSearchRequest(term: title.trimmingCharacters(in: .whitespacesAndNewlines), types: [MusicKit.Song.self])
        request.limit = AppleMusicPlayback.searchLimit
        return try await request.response().songs.map(AppleMusicTrack.init)
    }

    func play(_ track: AppleMusicTrack) async throws {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(track.id))
        guard let song = try await request.response().items.first else { throw CocoaError(.fileNoSuchFile) }
        try Task.checkCancellation()
        player.queue = [song]
        artworkURL = song.artwork?.url(width: 600, height: 600)
        songURL = song.url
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
    private(set) var artworkURL: URL?
    private(set) var songURL: URL?
}

extension AppleMusicTrack {
    init(_ song: MusicKit.Song) { self.init(id: song.id.rawValue, title: song.title, artist: song.artistName, duration: song.duration ?? 0) }
}

/// A date's playlist through MusicKit: the songs come from the catalog, so Apple keeps them in the person's library as Apple Music songs.
extension MusicKitService: AppleMusicLibrary {
    func tracks(ids: [String]) async throws -> [AppleMusicTrack] { try await catalogSongs(ids).map(AppleMusicTrack.init) }

    func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist {
        let songs = try await catalogSongs(trackIDs)
        nonisolated(unsafe) let library = MusicLibrary.shared
        if let id, let playlist = try await ownPlaylist(id) {
            // Edit replaces the playlist's songs with these; it works only on a playlist this app made.
            let saved = try await library.edit(playlist, name: name, description: description, items: songs)
            return AppleMusicPlaylist(id: saved.id.rawValue, url: saved.url)
        }
        let made = try await library.createPlaylist(name: name, description: description, items: songs)
        return AppleMusicPlaylist(id: made.id.rawValue, url: made.url)
    }

    /// The catalog's songs with these ids, in that order.
    private func catalogSongs(_ ids: [String]) async throws -> [MusicKit.Song] {
        guard !ids.isEmpty else { return [] }
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, memberOf: ids.map { MusicItemID($0) })
        let found = try await request.response().items
        return ids.compactMap { id in found.first { $0.id.rawValue == id } }
    }

    /// The playlist with that id in the person's library; nil once they have deleted it.
    private func ownPlaylist(_ id: String) async throws -> MusicKit.Playlist? {
        var request = MusicLibraryRequest<MusicKit.Playlist>()
        request.filter(matching: \.id, equalTo: MusicItemID(id))
        return try await request.response().items.first
    }
}

/// An artist's releases through MusicKit's public catalog: the artist is found by name, then its latest release, albums and singles are read.
extension MusicKitService: AppleMusicReleases {
    func releases(ofArtist name: String) async throws -> [ArtistRelease] {
        var search = MusicCatalogSearchRequest(term: name.trimmingCharacters(in: .whitespacesAndNewlines), types: [MusicKit.Artist.self])
        search.limit = 5
        let artists = Array(try await search.response().artists)
        guard let index = ArtistReleases.sameArtist(artists.map(\.name), as: name) else { return [] }
        let detailed = try await artists[index].with([.latestRelease, .fullAlbums, .singles])
        let albums = try await recent(detailed.fullAlbums)
        let singles = try await recent(detailed.singles)
        return ([detailed.latestRelease].compactMap { $0 } + albums + singles).compactMap { album in
            album.releaseDate.map {
                ArtistRelease(
                    id: album.id.rawValue, title: album.title, artist: album.artistName, date: $0,
                    kind: album.isSingle == true ? .single : .album, url: album.url)
            }
        }
    }

    /// The albums of a view, reading up to three batches while the batch read last still reaches into the last `recentDays` days.
    private func recent(_ first: MusicItemCollection<MusicKit.Album>?) async throws -> [MusicKit.Album] {
        guard var batch = first else { return [] }
        let from = Calendar.current.date(byAdding: .day, value: -ArtistReleases.recentDays, to: Date()) ?? .distantPast
        var albums = Array(batch)
        for _ in 1..<3 {
            guard batch.hasNextBatch, let oldest = batch.compactMap(\.releaseDate).min(), oldest >= from,
                let next = try await batch.nextBatch()
            else { break }
            albums += next
            batch = next
        }
        return albums
    }
}
