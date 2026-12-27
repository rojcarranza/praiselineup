import Domain
import Foundation

/// ReccoBeats (reccobeats.com): a free tempo-by-track service, read with no key and no sign-in. A recording's tempo is what lets a phone fit a
/// chart to the recording's timed lyrics at the pace the band plays, not the pace the chart says (PLS-767 part 1). The app sends the recording's
/// title, and then the ids of the tracks the answer holds for it, nothing else: no artist, account, team or chart.
enum RecordingTempo {
    /// The recording a tempo is wanted for, as `LRCLib` asks for its lyrics.
    typealias Recording = LRCLib.Recording

    /// An answer that could not be read, as against one that holds no match: it keeps nothing, where a no-match is kept for a day.
    struct Unreadable: Error {}

    /// How far a track's length may be from the recording's (seconds): beyond it the track is another version.
    static let lengthTolerance: TimeInterval = 3
    /// A recording with no tempo is asked about again after this long (seconds), so the service is not asked on every look at the song.
    static let retryAfter: TimeInterval = 24 * 60 * 60

    static func searchRequest(for recording: Recording) -> URLRequest {
        var c = URLComponents(string: "https://api.reccobeats.com/v1/track/search")!
        c.queryItems = [.init(name: "searchText", value: recording.title), .init(name: "size", value: "25")]
        return get(c.url!)
    }

    static func featuresRequest(ids: [String]) -> URLRequest {
        var c = URLComponents(string: "https://api.reccobeats.com/v1/audio-features")!
        c.queryItems = [.init(name: "ids", value: ids.joined(separator: ","))]
        return get(c.url!)
    }

    static func get(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("PraiseLineup (iOS)", forHTTPHeaderField: "User-Agent")
        return request
    }

    private static func plain(_ text: String?) -> String { LRCLib.Recording.plain(text) }

    /// The ids of the tracks of a search answer that are this recording: the title is its title (or one begins with the other), the first performer is
    /// among the track's artists, and, when the length is known, the track is within `lengthTolerance` of it. Closest length first, then a track with
    /// exactly the recording's title before one that only begins with it (a live version), then the answer's order. Throws `Unreadable`.
    static func candidates(from data: Data, for recording: Recording) throws -> [String] {
        struct Artist: Decodable { var name: String? }
        struct Track: Decodable {
            var id: String?
            var trackTitle: String?
            var artists: [Artist]?
            var durationMs: Double?
        }
        struct Answer: Decodable { var content: [Track] }
        guard let tracks = try? JSONDecoder().decode(Answer.self, from: data).content else { throw Unreadable() }
        let title = plain(recording.title)
        let firstArtist = recording.firstPerformer
        // A song with no artist is not looked up: its title alone names too many recordings.
        guard !title.isEmpty, !firstArtist.isEmpty else { return [] }
        var found: [(id: String, gap: TimeInterval, exact: Bool)] = []
        for track in tracks {
            let name = plain(track.trackTitle)
            guard let id = track.id, !name.isEmpty, name == title || name.hasPrefix(title) || title.hasPrefix(name),
                (track.artists ?? []).contains(where: { plain($0.name).contains(firstArtist) })
            else { continue }
            let length = track.durationMs.map { $0 / 1000 }
            var gap = 0.0
            if let wanted = recording.duration {
                guard let length, abs(wanted - length) <= lengthTolerance else { continue }
                gap = abs(wanted - length)
            }
            found.append((id, gap, name == title))
        }
        return found.enumerated().sorted { a, b in
            if a.element.gap != b.element.gap { return a.element.gap < b.element.gap }
            if a.element.exact != b.element.exact { return a.element.exact }
            return a.offset < b.offset
        }.map(\.element.id)
    }

    /// The tempo (beats a minute) of the first of `ids` an audio-features answer gives one for: above zero, as the service says 0 for none.
    /// Throws `Unreadable`.
    static func tempo(from data: Data, preferring ids: [String]) throws -> Double? {
        struct Features: Decodable {
            var id: String?
            var tempo: Double?
        }
        struct Answer: Decodable { var content: [Features] }
        guard let features = try? JSONDecoder().decode(Answer.self, from: data).content else { throw Unreadable() }
        let byID = Dictionary(features.compactMap { f in f.id.map { ($0, f.tempo) } }, uniquingKeysWith: { first, _ in first })
        for id in ids {
            if let tempo = byID[id] ?? nil, tempo.isFinite, tempo > 0 { return tempo }
        }
        return nil
    }

    /// What is kept for a recording: its tempo, or that none was found, with the moment it was asked.
    struct Entry: Codable, Equatable {
        var tempo: Double?
        var asked: Date
    }

    /// Kept on this phone only, never synced, per recording: its title, first performer and length.
    struct Store {
        private let defaults: UserDefaults
        private let sinceErase: SinceErase
        static let key = "recordingTempo.v1"

        init(defaults: UserDefaults = DataRoot.defaults) {
            self.defaults = defaults
            sinceErase = SinceErase(defaults)
        }

        /// False once this device was erased since this store was made: nothing is kept any more.
        var isWanted: Bool { sinceErase.holds }

        static func id(for recording: Recording) -> String {
            return [plain(recording.title), recording.firstPerformer, String(Int((recording.duration ?? 0).rounded()))].joined(separator: "|")
        }

        private func all() -> [String: Entry] {
            guard let data = defaults.data(forKey: Self.key), let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
            return entries
        }

        func entry(for recording: Recording) -> Entry? { all()[Self.id(for: recording)] }

        func keep(_ entry: Entry, for recording: Recording) {
            var entries = all()
            entries[Self.id(for: recording)] = entry
            if let data = PLLog.encoded(entries, "The recording tempo answers", in: PLLog.listen) {
                sinceErase.write { defaults.set(data, forKey: Self.key) }
            }
        }
    }

    /// The recording's tempo, nil when there is none. A kept tempo is used as it is; a kept miss is used for a day, then asked again. Any failure
    /// (no connection, an error answer, an answer that cannot be read) throws `Unreadable` and keeps nothing. An erase of this device
    /// meanwhile throws `CancellationError` and keeps nothing. `send` is the network, so a test hands it an answer.
    static func lookup(
        for recording: Recording,
        store: Store = Store(),
        now: Date = Date(),
        send: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.keepingNoAnswers.data(for: $0) }
    ) async throws -> Double? {
        // A song with no title or no artist is not looked up: nothing is sent and nothing is kept.
        guard !Recording.plain(recording.title).isEmpty, !recording.firstPerformer.isEmpty else { return nil }
        if let kept = store.entry(for: recording), kept.tempo != nil || now.timeIntervalSince(kept.asked) < retryAfter { return kept.tempo }
        func read(_ request: URLRequest) async throws -> Data {
            guard let (body, response) = try? await send(request), (response as? HTTPURLResponse)?.statusCode == 200 else { throw Unreadable() }
            return body
        }
        let search = try await read(searchRequest(for: recording))
        guard store.isWanted else { throw CancellationError() }
        var tempo: Double?
        let ids = try candidates(from: search, for: recording)
        if !ids.isEmpty { tempo = try Self.tempo(from: try await read(featuresRequest(ids: ids)), preferring: ids) }
        store.keep(Entry(tempo: tempo, asked: now), for: recording)
        return tempo
    }
}
