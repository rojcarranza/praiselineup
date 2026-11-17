import Foundation

/// One song in a service's lineup with what the leader set for that Sunday (PRD 6.1 D): a key, tempo, time and note that are
/// this lineup's own. nil means the song's own value; the song in the library is never changed by a lineup.
struct LineupEntry: Hashable, Codable, Identifiable {
    var songID: String
    var key: String?
    var bpm: Int?
    var time: String?
    var note: String?
    /// Reference recordings for this song on this date (Spotify, Apple Music, YouTube), as https addresses; nil when none.
    var links: [String]?
    /// Which set of a gig the song is in, from 0; nil is the first set.
    var set: Int?
    /// The server's id for this song in this lineup, once the lineup has been saved there; ready marks and "Save for team" name it.
    var lineupSongID: String?
    var id: String { songID }
}

/// A service's lineup: its songs in order, the leader's script note and a reference link (wireframe screen 8).
struct Lineup: Hashable, Codable {
    var entries: [LineupEntry] = []
    var scriptNote: String?
    var link: String?

    var songIDs: [String] { entries.map(\.songID) }
    func contains(_ songID: String) -> Bool { entries.contains { $0.songID == songID } }

    /// The entries of one set, in order. Songs in a set that no longer exists count for the last set.
    func entries(inSet index: Int, of count: Int) -> [LineupEntry] {
        entries.filter { min($0.set ?? 0, max(count - 1, 0)) == index }
    }

    /// Moves one song into a set, before another song of that set, or to the set's end when `before` is nil (a drag drop).
    /// A song dropped on itself stays where it is. The first set is stored as nil.
    mutating func move(_ songID: String, toSet set: Int, of count: Int, before target: String?) {
        guard let from = entries.firstIndex(where: { $0.songID == songID }), target != songID else { return }
        var moved = entries.remove(at: from)
        moved.set = set == 0 ? nil : set
        let last = max(count - 1, 0)
        if let target, let at = entries.firstIndex(where: { $0.songID == target }) {
            entries.insert(moved, at: at)
        } else if let end = entries.lastIndex(where: { min($0.set ?? 0, last) == set }) {
            entries.insert(moved, at: end + 1)
        } else {
            entries.append(moved)
        }
    }

    /// Where a song sits in its set, 0-based, and how many songs the set has (for "1 of 4").
    func place(of songID: String, of count: Int) -> (index: Int, count: Int)? {
        guard let entry = entries.first(where: { $0.songID == songID }) else { return nil }
        let inSet = entries(inSet: min(entry.set ?? 0, max(count - 1, 0)), of: count)
        guard let index = inSet.firstIndex(where: { $0.songID == songID }) else { return nil }
        return (index, inSet.count)
    }

    /// The same entries set by set, so a song moved to another set takes its place there.
    func ordered(bySets count: Int) -> [LineupEntry] {
        (0..<max(count, 1)).flatMap { entries(inSet: $0, of: count) }
    }
}

/// One saved version of a song, kept on this device for the song editor's revision history (PRD 6.1 B).
struct SongRevision: Hashable, Codable, Identifiable {
    /// When it was saved; nil on a server version whose server did not say.
    var date: Date?
    var song: Song
    /// The save's number, counted from the first save on this device or as the server numbers it; nil on a version kept for a sync conflict.
    var number: Int?
    var id: String { number.map { "v\($0)" } ?? "d\(date?.timeIntervalSince1970 ?? 0)" }

    /// The server's versions and the ones this device kept for a sync conflict that the server does not hold, newest first, so a losing edit
    /// stays restorable once the server's list replaces the device's.
    static func merged(server: [SongRevision], device: [SongRevision]) -> [SongRevision] {
        let serverCharts = Set(server.map(\.song.chordPro))
        let kept = device.filter { $0.number == nil && !serverCharts.contains($0.song.chordPro) }
        return (server + kept).sorted { ($0.date ?? .distantPast, $0.number ?? 0) > ($1.date ?? .distantPast, $1.number ?? 0) }
    }
}

extension SampleChurch {
    /// This Sunday's lineup as the design's sample data shows it, with Anna's script note.
    static let defaultLineup = Lineup(entries: lineup.map { LineupEntry(songID: $0) }, scriptNote: scriptNote.text)
}
