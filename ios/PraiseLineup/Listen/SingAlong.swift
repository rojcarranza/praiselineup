import ChordKit
import Foundation

/// Which of a song's two picks plays in Listen: the recording itself, or a sing-along version of it (the same song without the lead singer).
enum RecordingMode: String, Codable, CaseIterable, Equatable {
    case recording, singAlong

    var other: RecordingMode { self == .recording ? .singAlong : .recording }
}

/// A search result a sing-along list can sort: the Spotify and Apple Music tracks.
protocol SingAlongCandidate: Identifiable where ID == String {
    var title: String { get }
}

extension SpotifyTrack: SingAlongCandidate {}
extension AppleMusicTrack: SingAlongCandidate {}

/// A key named in a version's title, such as "(High Key - Bb - Performance Backing Track)" or "(Performance Track In Key of G)".
struct SingAlongKey: Equatable {
    /// What the row shows: "High key · B♭", "G" or "Low key".
    var label: String
    /// The keys it names in the app's spelling ("Key of C-D" names both); empty for "Low Key" with no letter.
    var keys: [String]

    private static let note = "([A-Ga-g][b#♭♯]?m?)"
    /// "Key of G", "Key in Eb-F": the note may be lower case after "of" or "in".
    private static let ofKey = try! NSRegularExpression(
        pattern: #"\bkey\s+(?:of|in)\s+\#(note)(?:\s*[-–/]\s*\#(note))?(?![A-Za-z])"#, options: .caseInsensitive)
    /// "Key - Bb", "Key: C": the note is upper case, so "Key Performance Track" names no key.
    private static let dashKey = try! NSRegularExpression(pattern: #"\b(?i:key)\s*[-:–]\s*([A-G][b#♭♯]?m?)(?:\s*[-–/]\s*([A-G][b#♭♯]?m?))?(?![A-Za-z])"#)
    private static let band = try! NSRegularExpression(pattern: #"\b(High|Medium|Low|Original|Female|Male)\s+key\b"#, options: .caseInsensitive)

    private static func capitalized(_ note: String) -> String { note.prefix(1).uppercased() + note.dropFirst() }

    static func read(_ title: String) -> SingAlongKey? {
        let range = NSRange(title.startIndex..., in: title)
        var keys: [String] = []
        for regex in [ofKey, dashKey] {
            guard let match = regex.firstMatch(in: title, range: range) else { continue }
            keys = (1...2).compactMap { Range(match.range(at: $0), in: title).map { KeyNames.normalized(capitalized(String(title[$0]))) } }
            break
        }
        var descriptor: String?
        if let match = band.firstMatch(in: title, range: range), let r = Range(match.range(at: 1), in: title) {
            switch String(title[r]).lowercased() {
            case "high": descriptor = String(localized: "High key")
            case "medium": descriptor = String(localized: "Medium key")
            case "low": descriptor = String(localized: "Low key")
            case "original": descriptor = String(localized: "Original key")
            case "female": descriptor = String(localized: "Female key")
            default: descriptor = String(localized: "Male key")
            }
        }
        switch (descriptor, keys.isEmpty) {
        case (nil, true): return nil
        case (let d?, true): return SingAlongKey(label: d, keys: [])
        case (nil, false): return SingAlongKey(label: keys.joined(separator: "-"), keys: keys)
        case (let d?, false): return SingAlongKey(label: d + " · " + keys.joined(separator: "-"), keys: keys)
        }
    }
}

/// How a version's key compares with the key the chart shows.
enum SingAlongMatch: Int {
    case chartKey = 0
    case singerKey = 1
    case other = 2
}

/// One version in the sing-along list.
struct SingAlongResult<Track: SingAlongCandidate>: Identifiable {
    var track: Track
    var key: SingAlongKey?
    var match: SingAlongMatch
    var id: String { track.id }
}

extension SingAlongResult: Equatable where Track: Equatable {}
extension SingAlongResult: Sendable where Track: Sendable {}

/// Sing-along search: three title searches ("instrumental", "backing track", "karaoke") merged into one list (PLS-490).
enum SingAlong {
    static let limit = 10
    static let words = ["instrumental", "backing track", "karaoke"]

    /// The three searches for a song's title.
    static func queries(title: String) -> [String] {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.map { "\(title) \($0)" }
    }

    /// Runs the three searches together. One that fails is left out; only when all three fail does the first failure reach the caller.
    static func gather<Track: Sendable>(_ queries: [String], fetch: @escaping @Sendable (String) async throws -> [Track]) async throws -> [[Track]] {
        try await gatherCounting(queries, fetch: fetch).lists
    }

    /// `gather`, and how many of the three failed: with none found, a failed search is not "no version found".
    static func gatherCounting<Track: Sendable>(_ queries: [String], fetch: @escaping @Sendable (String) async throws -> [Track]) async throws -> (
        lists: [[Track]], failed: Int
    ) {
        precondition(queries.count == 3)
        async let first = attempt(queries[0], fetch)
        async let second = attempt(queries[1], fetch)
        async let third = attempt(queries[2], fetch)
        let outcomes = await [first, second, third]
        let lists = outcomes.compactMap { try? $0.get() }
        if lists.isEmpty, case .failure(let error)? = outcomes.first { throw error }
        return (lists, outcomes.count - lists.count)
    }

    private static func attempt<Track: Sendable>(_ query: String, _ fetch: @Sendable (String) async throws -> [Track]) async -> Result<[Track], Error> {
        do { return .success(try await fetch(query)) } catch { return .failure(error) }
    }

    /// Letters and digits only, folded for case and accents, so "Way Maker (Live)" holds "way maker" and "Holy, Holy, Holy" holds "holy holy holy".
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }

    private static let markers = ["instrumental", "backing", "karaoke", "playback", "minus one", "performance track", "without vocals", "no vocals"]

    /// Merges the lists: duplicates dropped, only titles holding the song's title kept, versions in the chart's key first, then a singer's key,
    /// then titles that say they are a sing-along version, at most 10. `singerKeys` are the keys the song lists for its singers.
    static func merge<Track: SingAlongCandidate>(_ lists: [[Track]], songTitle: String, chartKey: String, singerKeys: [String] = []) -> [SingAlongResult<Track>]
    {
        let wanted = fold(songTitle)
        let chart = KeyNames.normalized(chartKey)
        let singers = Set(singerKeys.map(KeyNames.normalized))
        var seen = Set<String>()
        let kept = lists.flatMap { $0 }.filter { seen.insert($0.id).inserted && fold($0.title).contains(wanted) }
        let results = kept.map { track -> SingAlongResult<Track> in
            let key = SingAlongKey.read(track.title)
            let keys = key?.keys ?? []
            let match: SingAlongMatch = keys.contains(chart) ? .chartKey : keys.contains { singers.contains($0) } ? .singerKey : .other
            return SingAlongResult(track: track, key: key, match: match)
        }
        func says(_ r: SingAlongResult<Track>) -> Bool {
            let t = r.track.title.lowercased()
            return markers.contains { t.contains($0) }
        }
        // A stable sort: ties keep the order the searches gave.
        let ordered = results.enumerated().sorted { a, b in
            if a.element.match != b.element.match { return a.element.match.rawValue < b.element.match.rawValue }
            if says(a.element) != says(b.element) { return says(a.element) }
            return a.offset < b.offset
        }
        return ordered.prefix(limit).map(\.element)
    }
}
