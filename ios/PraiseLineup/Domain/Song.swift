import Foundation

/// A song as the church keeps it. The chart is ChordPro text (tech spec principle 2); every view is computed from it.
struct Song: Identifiable, Hashable, Codable {
    var id: String
    var title: String
    var artist: String
    /// The written key, one of the design's 12 names.
    var key: String
    /// Time signature, "3/4".
    var time: String
    /// The team tempo.
    var bpm: Int
    var starter = false
    var combined = false
    /// Writers, copyright line, CCLI lines, printed under the chart.
    var credits: [String] = []
    /// Sections, chords, lyrics and notes in ChordPro.
    var chordPro: String
    /// The leader's note for Sunday, shown to drummers and in stage mode.
    var stageNote: String?
    /// Drummer's feel line and subdivision ("8ths").
    var feel: String?
    var subdivision: String?
    var countInBars = 1
    /// Added by a Just me player for themselves: it counts toward the 30 free songs and never goes to a group on its own.
    var own: Bool?
    /// When a Just me player last saved this own song, to the second; Plus sync keeps the newest copy across devices.
    var changedAt: Date?
    /// On an own song: the copy each group got of it, the copy's song id by the group's id. A group date's setlist plays that copy
    /// whenever the song is picked again, instead of a new copy each time (PLS-517). It travels with the own song to the person's other devices.
    var groupCopies: [String: String]?
    /// Taken out of the library but still used by a setlist or lineup, which keeps playing it. Hidden from lists; never counts toward the 30 free songs.
    var archived: Bool?
    /// On a song of the licensed catalog: who licensed it and until when (`SongLicence`). nil on every other song.
    var licence: SongLicence?

    var beatsPerBar: Int { Int(time.split(separator: "/").first ?? "4") ?? 4 }
    var chart: ChordProSong { ChordPro.parse(chordPro) }
    /// The key of the recording people play along with, when a leader has set it (`{original_key: ...}` in the chart, so it syncs with the song).
    /// `key` stays the written key of the chart.
    var originalKey: String? {
        guard let raw = chart.meta["original_key"] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard Note.parse(trimmed) != nil else { return nil }
        return KeyNames.normalized(trimmed)
    }
    /// The key each singer leads this song in ("Anna Visser: G"), kept in the chart like the original key so it syncs with the song.
    var singerKeys: [SingerKey] { chart.singerKeys.map { $0.inMode(of: key) } }
    /// The key saved for this person, if any.
    func singerKey(for person: String?) -> SingerKey? {
        guard let person else { return nil }
        return singerKeys.first { $0.isFor(person) }
    }
    /// A web search for the song's original key, for the leader to read off and set by hand.
    var originalKeySearch: URL? { Self.originalKeySearch(title: title, writers: artist) }
    static func originalKeySearch(title: String, writers: String) -> URL? {
        var c = URLComponents(string: "https://duckduckgo.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: [title, writers, "original key"].filter { !$0.isEmpty }.joined(separator: " "))]
        return c?.url
    }
    /// "John Newton · 3/4 · 72 BPM"; a song without writers reads "4/4 · 80 BPM" (PLS-50).
    var subtitle: String { [artist, time, "\(bpm) BPM"].filter { !$0.isEmpty }.joined(separator: " · ") }
}
