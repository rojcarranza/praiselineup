import Foundation

/// One song in a service's lineup with what the leader set for that Sunday (PRD 6.1 D): a key, tempo, time and note that are
/// this lineup's own. The song in the library is never changed by a lineup, and a later change of the song's own key, tempo or time leaves
/// the lineup as it was planned: the server keeps the three on the date, so a phone that let one follow the song would play another than
/// the rest of the team. A key, tempo or time of nil plays the song's own: in the sample lineup, and in one an older app saved until its
/// next save or whole read.
public struct LineupEntry: Hashable, Codable, Identifiable, Sendable {
    public var songID: String
    public var key: String?
    public var bpm: Int?
    public var time: String?
    public var note: String?
    /// Reference recordings for this song on this date (Spotify, Apple Music, YouTube), as https addresses; nil when none.
    public var links: [String]?
    /// Which set of a gig the song is in, from 0; nil is the first set.
    public var set: Int?
    /// The server's id for this song in this lineup, once the lineup has been saved there; ready marks and "Save for team" name it.
    public var lineupSongID: String?
    public var id: String { songID }

    public init(
        songID: String, key: String? = nil, bpm: Int? = nil, time: String? = nil, note: String? = nil, links: [String]? = nil, set: Int? = nil,
        lineupSongID: String? = nil
    ) {
        self.songID = songID
        self.key = key
        self.bpm = bpm
        self.time = time
        self.note = note
        self.links = links
        self.set = set
        self.lineupSongID = lineupSongID
    }

    /// The entry as planned: a key, tempo or time not chosen for the date is the one `song` has now, which is what the leader sees.
    public func planned(with song: Song) -> LineupEntry {
        var entry = self
        entry.key = key ?? song.key
        entry.bpm = bpm ?? song.bpm
        entry.time = time ?? song.time
        return entry
    }
}

/// A service's lineup: its songs in order, the leader's script note and a reference link (wireframe screen 8).
public struct Lineup: Hashable, Codable, Sendable {
    public var entries: [LineupEntry] = []
    public var scriptNote: String?
    public var link: String?

    public var songIDs: [String] { entries.map(\.songID) }
    public func contains(_ songID: String) -> Bool { entries.contains { $0.songID == songID } }

    /// The entries of one set, in order. Songs in a set that no longer exists count for the last set.
    public func entries(inSet index: Int, of count: Int) -> [LineupEntry] {
        entries.filter { min($0.set ?? 0, max(count - 1, 0)) == index }
    }

    /// Moves one song into a set, before another song of that set, or to the set's end when `before` is nil (a drag drop).
    /// A song dropped on itself stays where it is. The first set is stored as nil.
    public mutating func move(_ songID: String, toSet set: Int, of count: Int, before target: String?) {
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
    public func place(of songID: String, of count: Int) -> (index: Int, count: Int)? {
        guard let entry = entries.first(where: { $0.songID == songID }) else { return nil }
        let inSet = entries(inSet: min(entry.set ?? 0, max(count - 1, 0)), of: count)
        guard let index = inSet.firstIndex(where: { $0.songID == songID }) else { return nil }
        return (index, inSet.count)
    }

    /// Moves the songs of a set that is gone into the last set left, as the server does when it takes a date's sets. Says whether one moved.
    @discardableResult
    public mutating func keepInSets(_ count: Int) -> Bool {
        let last = max(count, 1) - 1
        let gone = entries.indices.filter { (entries[$0].set ?? 0) > last }
        for i in gone { entries[i].set = last == 0 ? nil : last }
        return !gone.isEmpty
    }

    /// The same entries set by set, so a song moved to another set takes its place there.
    public func ordered(bySets count: Int) -> [LineupEntry] {
        (0..<max(count, 1)).flatMap { entries(inSet: $0, of: count) }
    }

    public init(entries: [LineupEntry] = [], scriptNote: String? = nil, link: String? = nil) {
        self.entries = entries
        self.scriptNote = scriptNote
        self.link = link
    }
}

/// One saved version of a song, kept on this device for the song editor's revision history (PRD 6.1 B).
public struct SongRevision: Hashable, Codable, Identifiable, Sendable {
    /// When it was saved; nil on a server version whose server did not say.
    public var date: Date?
    public var song: Song
    /// The save's number, counted from the first save on this device or as the server numbers it; nil on a version kept for a sync conflict.
    public var number: Int?
    public var id: String { number.map { "v\($0)" } ?? "d\(date?.timeIntervalSince1970 ?? 0)" }

    /// The server's versions and the ones this device kept for a sync conflict that the server does not hold, newest first, so a losing edit
    /// stays restorable once the server's list replaces the device's.
    public static func merged(server: [SongRevision], device: [SongRevision]) -> [SongRevision] {
        let serverCharts = Set(server.map(\.song.chordPro))
        let kept = device.filter { $0.number == nil && !serverCharts.contains($0.song.chordPro) }
        return (server + kept).sorted { ($0.date ?? .distantPast, $0.number ?? 0) > ($1.date ?? .distantPast, $1.number ?? 0) }
    }

    public init(date: Date? = nil, song: Song, number: Int? = nil) {
        self.date = date
        self.song = song
        self.number = number
    }
}

extension SampleGroup {
    /// This Sunday's lineup as the design's sample data shows it, with Anna's script note.
    public static let defaultLineup = Lineup(entries: lineup.map { LineupEntry(songID: $0) }, scriptNote: scriptNote.text)
}
