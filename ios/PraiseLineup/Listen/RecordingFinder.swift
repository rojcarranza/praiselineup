import Domain
import Foundation

/// The recording a song is timed from when this phone has no Listen pick (PLS-767 part 4): the lineup's Spotify or Apple Music link, else the
/// tempo service's search by the song's title and artist. Nothing is saved to the team's chart or sent beyond what is named below.
///
/// A Spotify link is read through ReccoBeats (`GET /v1/track?ids=<Spotify track id>`, only the track id sent, no sign-in), an Apple Music link
/// through MusicKit's catalog once Apple Music is allowed (until then the link is passed over and nothing is kept for it), and the search sends the song's title only, as `RecordingTempo` does. Each answer, or a miss, is kept on the phone
/// so the song is timed again with no connection and a miss is asked again at most once a day; a failure keeps nothing.
@MainActor
struct RecordingFinder {
    typealias Recording = LRCLib.Recording

    /// A recording found, with the id that names it in a timing's key.
    struct Found: Codable, Equatable {
        var title: String
        var artist: String
        var duration: TimeInterval?
        var id: String

        var pick: TimingPick { TimingPick(recording: Recording(title: title, artist: artist, duration: duration), id: id) }
    }

    struct Unreadable: Error {}

    /// A title with one of these words is another version of the song, which does not line up with the timed lyrics of the studio one.
    static let otherVersions: Set<String> = ["live", "acoustic", "instrumental"]

    private let send: (URLRequest) async throws -> (Data, URLResponse)
    /// MusicKit's catalog, nil while Apple Music is not allowed.
    private let appleTracks: (([String]) async throws -> [AppleMusicTrack])?
    private let store: Store
    private let now: () -> Date

    init(
        store: Store = Store(),
        now: @escaping () -> Date = Date.init,
        send: @escaping (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.keepingNoAnswers.data(for: $0) },
        appleTracks: (([String]) async throws -> [AppleMusicTrack])?
    ) {
        self.store = store
        self.now = now
        self.send = send
        self.appleTracks = appleTracks
    }

    // MARK: Requests and answers

    /// The Spotify track a link names; nil for an album, a playlist, an artist or another service.
    static func spotifyTrackID(_ link: ReferenceLink) -> String? {
        guard link.service == .spotify else { return nil }
        let parts = link.url.pathComponents.filter { $0 != "/" }
        return parts.count == 2 && parts[0] == "track" ? parts[1] : nil
    }

    static func trackRequest(spotifyID: String) -> URLRequest {
        var c = URLComponents(string: "https://api.reccobeats.com/v1/track")!
        c.queryItems = [.init(name: "ids", value: spotifyID)]
        return RecordingTempo.get(c.url!)
    }

    private struct Tracks: Decodable {
        struct Artist: Decodable { var name: String? }
        struct Track: Decodable {
            var id: String?
            var trackTitle: String?
            var artists: [Artist]?
            var durationMs: Double?
        }
        var content: [Track]
    }

    private static func found(_ track: Tracks.Track, id: String) -> Found? {
        guard let title = track.trackTitle, !Recording.plain(title).isEmpty else { return nil }
        let artist = (track.artists ?? []).compactMap(\.name).joined(separator: ", ")
        return Found(title: title, artist: artist, duration: track.durationMs.map { $0 / 1000 }, id: id)
    }

    /// The recording a track answer names, nil when it names none. Throws `Unreadable`.
    static func track(from data: Data, id: String) throws -> Found? {
        guard let tracks = try? JSONDecoder().decode(Tracks.self, from: data) else { throw Unreadable() }
        return tracks.content.first.flatMap { found($0, id: id) }
    }

    /// Whether a track's title names a live, acoustic or instrumental version, which the song's own title does not.
    static func isOtherVersion(_ trackTitle: String, of songTitle: String) -> Bool {
        func count(_ word: String, in text: String) -> Int { text.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0 == word }.count }
        return otherVersions.contains { count($0, in: trackTitle) > count($0, in: songTitle) }
    }

    /// The recording a search answer holds for the song: a track with the song's title (or one that begins with it) and the song's first
    /// performer among its artists, skipping live, acoustic and instrumental versions; one titled exactly as the song first, then the answer's
    /// order. Throws `Unreadable`.
    static func search(from data: Data, title: String, artist: String) throws -> Found? {
        guard let tracks = try? JSONDecoder().decode(Tracks.self, from: data) else { throw Unreadable() }
        let wanted = Recording.plain(title)
        let performer = Recording(title: title, artist: artist).firstPerformer
        // A song with no artist is not looked up: its title alone names too many recordings.
        guard !wanted.isEmpty, !performer.isEmpty else { return nil }
        let matches = tracks.content.filter { track in
            let name = Recording.plain(track.trackTitle)
            return track.id != nil && !name.isEmpty && (name == wanted || name.hasPrefix(wanted))
                && !isOtherVersion(track.trackTitle ?? "", of: title)
                && (track.artists ?? []).contains { Recording.plain($0.name).contains(performer) }
        }
        let best = matches.first { Recording.plain($0.trackTitle) == wanted } ?? matches.first
        return best.flatMap { track in track.id.flatMap { found(track, id: "search:" + $0) } }
    }

    // MARK: Kept answers

    /// What is kept for one way of finding a recording: the recording, or that none was found, with the moment it was asked.
    struct Entry: Codable, Equatable {
        var found: Found?
        var asked: Date
    }

    /// Kept on this phone only, never synced.
    struct Store {
        private let defaults: UserDefaults
        private let sinceErase: SinceErase
        static let key = "recordingFinder.v1"

        init(defaults: UserDefaults = DataRoot.defaults) {
            self.defaults = defaults
            sinceErase = SinceErase(defaults)
        }

        /// False once this device was erased since this store was made: nothing is kept any more.
        var isWanted: Bool { sinceErase.holds }

        private func all() -> [String: Entry] {
            guard let data = defaults.data(forKey: Self.key), let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
            return entries
        }

        func entry(_ id: String) -> Entry? { all()[id] }

        func keep(_ entry: Entry, _ id: String) {
            var entries = all()
            entries[id] = entry
            if let data = PLLog.encoded(entries, "The recording finder's answers", in: PLLog.listen) {
                sinceErase.write { defaults.set(data, forKey: Self.key) }
            }
        }
    }

    // MARK: Finding

    /// The recording for the song, from the first of its links that names one this phone can read, else the search. nil when none is found.
    /// A way that fails (no connection, an answer that cannot be read) keeps nothing and the next way is tried.
    /// nil too when this device was erased meanwhile, so the song is not timed on the emptied phone.
    func find(songID: String, title: String, artist: String, links: [ReferenceLink]) async -> TimingPick? {
        var ways: [(id: String, resolve: () async throws -> Found?)] = []
        for link in links {
            if let track = Self.spotifyTrackID(link) {
                let id = "link:" + link.id
                ways.append((id, { try await self.spotifyTrack(track, id: id) }))
            } else if let song = link.appleMusicSongID, let appleTracks {
                let id = "link:" + link.id
                ways.append((id, { try await Self.appleTrack(song, id: id, from: appleTracks) }))
            }
        }
        // A song with no title or no artist is not searched: nothing is sent and nothing is kept.
        if !Recording.plain(title).isEmpty, !Recording(title: title, artist: artist).firstPerformer.isEmpty {
            let id = ["search", Recording.plain(title), Recording(title: title, artist: artist).firstPerformer].joined(separator: "|")
            ways.append((id, { try await self.searched(title: title, artist: artist) }))
        }
        for way in ways {
            guard store.isWanted else { return nil }
            if let kept = store.entry(way.id), kept.found != nil || now().timeIntervalSince(kept.asked) < RecordingTempo.retryAfter {
                if let found = kept.found { return found.pick }
                continue
            }
            let found: Found?
            do { found = try await way.resolve() } catch { continue }
            guard store.isWanted else { return nil }
            store.keep(Entry(found: found, asked: now()), way.id)
            if let found { return found.pick }
        }
        return nil
    }

    private func read(_ request: URLRequest) async throws -> Data {
        guard let (body, response) = try? await send(request), (response as? HTTPURLResponse)?.statusCode == 200 else { throw Unreadable() }
        return body
    }

    private func spotifyTrack(_ track: String, id: String) async throws -> Found? {
        try Self.track(from: try await read(Self.trackRequest(spotifyID: track)), id: id)
    }

    private static func appleTrack(_ song: String, id: String, from appleTracks: ([String]) async throws -> [AppleMusicTrack]) async throws -> Found? {
        let tracks = try await appleTracks([song])
        return tracks.first(where: { $0.id == song }).map { Found(title: $0.title, artist: $0.artist, duration: $0.duration, id: id) }
    }

    private func searched(title: String, artist: String) async throws -> Found? {
        let request = RecordingTempo.searchRequest(for: Recording(title: title, artist: artist))
        return try Self.search(from: try await read(request), title: title, artist: artist)
    }
}
