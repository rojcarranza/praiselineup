import ChordKit
import Foundation

/// A song as the church keeps it. The chart is ChordPro text (tech spec principle 2); every view is computed from it.
public struct Song: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var title: String { didSet { if GodRule.text(title) != title { title = GodRule.text(title) } } }
    public var artist: String
    /// The written key, in the design's names (`KeyNames.all`, or `KeyNames.minor` for a song in a minor key). Read through `KeyNames.normalized`
    /// whenever a song is made, so a key saved in another spelling, such as "D♭m" by an older version or "Eb" in the starter library, reads as the
    /// Key sheet names it.
    public var key: String
    /// Time signature, "3/4".
    public var time: String
    /// The team tempo.
    public var bpm: Int
    public var starter = false
    public var combined = false
    /// Writers, copyright line, CCLI lines, printed under the chart. The chart's own credit lines name the same (`SongCredits`), so they
    /// change only with it.
    public private(set) var credits: [String]
    /// Sections, chords, lyrics and notes in ChordPro. Setting it reads the chart's credits and tags again.
    public var chordPro: String {
        didSet {
            if GodRule.chart(chordPro) != chordPro { chordPro = GodRule.chart(chordPro) }
            if !isCatalog {
                let named = ChordPro.credits(in: chordPro)
                let settled = SongCredits(printed: credits, chart: ChordPro.credits(in: oldValue), replacedBy: named)
                if settled.chart != named { chordPro = ChordPro.settingCredits(in: chordPro, to: settled.chart) }
                credits = settled.printed
            }
            tags = ChordPro.tags(in: chordPro)
            parsed = ParsedChart()
        }
    }
    /// The song's tags, from its chart's `{tag: ...}` lines in the order written. Kept with the song and read from the chart only when the
    /// chart is set, so a list of 5,000 songs asks each chart for its tags once (PLS-743); never saved, as the chart holds them.
    public private(set) var tags: [String] = []
    /// The chart read from `chordPro`, filled the first time `chart` is asked and shared by every copy of the song that holds the same text.
    private var parsed = ParsedChart()
    /// The leader's note for Sunday, shown to drummers and in stage mode.
    public var stageNote: String? { didSet { if let note = stageNote, GodRule.text(note) != note { stageNote = GodRule.text(note) } } }
    /// Drummer's feel line and subdivision ("8ths").
    public var feel: String?
    public var subdivision: String?
    public var countInBars = 1
    /// Added by a Just me player for themselves: it counts toward the 30 free songs and never goes to a group on its own.
    public var own: Bool?
    /// When a Just me player last saved this own song, to the second; Plus sync gives what two devices both changed to the later save.
    public var changedAt: Date?
    /// On an own song: the copy each group got of it, the copy's song id by the group's id. A group date's setlist plays that copy
    /// whenever the song is picked again, instead of a new copy each time (PLS-517). It travels with the own song to the person's other devices.
    public var groupCopies: [String: String]?
    /// Taken out of the library but still used by a setlist or lineup, which keeps playing it. Hidden from lists; never counts toward the 30 free songs.
    public var archived: Bool?
    /// On a song of the licensed catalog: who licensed it and until when (`SongLicence`). nil on every other song.
    public var licence: SongLicence?
    /// When the song was added to its library: stamped on this phone for a new song, and read from the server's `createdAt` when it sends one.
    /// nil on a song saved before this was kept; Library's Recently added puts those after every dated song.
    public var addedAt: Date?

    public init(
        id: String, title: String, artist: String, key: String, time: String, bpm: Int, starter: Bool = false, combined: Bool = false,
        credits: [String] = [], chordPro: String, stageNote: String? = nil, feel: String? = nil, subdivision: String? = nil, countInBars: Int = 1,
        own: Bool? = nil, changedAt: Date? = nil, groupCopies: [String: String]? = nil, archived: Bool? = nil, licence: SongLicence? = nil, addedAt: Date? = nil
    ) {
        self.id = id
        self.title = GodRule.text(title)
        self.artist = artist
        self.key = KeyNames.normalized(key)
        self.time = time
        self.bpm = bpm
        self.starter = starter
        self.combined = combined
        let chart = GodRule.chart(chordPro)
        // Nobody in a group saves a catalog song, and its credits end with a line about its licence, so they stay as the server gave them.
        if licence == nil {
            let named = ChordPro.credits(in: chart)
            let settled = SongCredits(printed: credits, chart: named, songbook: starter)
            self.credits = settled.printed
            self.chordPro = settled.chart == named ? chart : ChordPro.settingCredits(in: chart, to: settled.chart)
        } else {
            self.credits = credits
            self.chordPro = chart
        }
        tags = ChordPro.tags(in: self.chordPro)
        self.stageNote = stageNote.map(GodRule.text)
        self.feel = feel
        self.subdivision = subdivision
        self.countInBars = countInBars
        self.own = own
        self.changedAt = changedAt
        self.groupCopies = groupCopies
        self.archived = archived
        self.licence = licence
        self.addedAt = addedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, artist, key, time, bpm, starter, combined, credits, chordPro, stageNote, feel, subdivision, countInBars, own, changedAt,
            groupCopies, archived, licence, addedAt
    }

    /// Reads the keys a saved song has; a key a file lacks takes the default the song starts with, as the synthesized reader did.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id), title: try c.decode(String.self, forKey: .title), artist: try c.decode(String.self, forKey: .artist),
            key: try c.decode(String.self, forKey: .key), time: try c.decode(String.self, forKey: .time), bpm: try c.decode(Int.self, forKey: .bpm),
            starter: try c.decodeIfPresent(Bool.self, forKey: .starter) ?? false, combined: try c.decodeIfPresent(Bool.self, forKey: .combined) ?? false,
            credits: try c.decodeIfPresent([String].self, forKey: .credits) ?? [], chordPro: try c.decode(String.self, forKey: .chordPro),
            stageNote: try c.decodeIfPresent(String.self, forKey: .stageNote), feel: try c.decodeIfPresent(String.self, forKey: .feel),
            subdivision: try c.decodeIfPresent(String.self, forKey: .subdivision), countInBars: try c.decodeIfPresent(Int.self, forKey: .countInBars) ?? 1,
            own: try c.decodeIfPresent(Bool.self, forKey: .own), changedAt: try c.decodeIfPresent(Date.self, forKey: .changedAt),
            groupCopies: try c.decodeIfPresent([String: String].self, forKey: .groupCopies), archived: try c.decodeIfPresent(Bool.self, forKey: .archived),
            licence: try c.decodeIfPresent(SongLicence.self, forKey: .licence), addedAt: try c.decodeIfPresent(Date.self, forKey: .addedAt))
    }

    public var beatsPerBar: Int { Int(time.split(separator: "/").first ?? "4") ?? 4 }
    /// The parsed chart. It is read from the text once, the first time anything asks, and not again for this text: a list that asks every song's
    /// original key or sections used to parse each chart on every redraw. Setting `chordPro` drops it, and it is never saved.
    public var chart: ChordProSong { parsed.value(of: chordPro) }
    /// The key of the recording people play along with, when a leader has set it (`{original_key: ...}` in the chart, so it syncs with the song).
    /// `key` stays the written key of the chart. A recording plays the song in the song's mode, so the key is read in that mode, as the singers'
    /// keys are: before the song editor offered minor keys it saved a minor song's recording key as a major name ("F#" for a song in Em).
    public var originalKey: String? {
        guard let raw = chart.meta["original_key"] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard Note.parse(trimmed) != nil else { return nil }
        return KeyNames.inMode(trimmed, of: key)
    }
    /// The key each singer leads this song in ("Anna Visser: G"), kept in the chart like the original key so it syncs with the song.
    public var singerKeys: [SingerKey] { chart.singerKeys.map { $0.inMode(of: key) } }
    /// The key saved for this person, if any.
    public func singerKey(for person: String?) -> SingerKey? {
        guard let person else { return nil }
        return singerKeys.first { $0.isFor(person) }
    }
    /// A web search for the song's original key, for the leader to read off and set by hand.
    public var originalKeySearch: URL? { Self.originalKeySearch(title: title, writers: artist) }
    public static func originalKeySearch(title: String, writers: String) -> URL? {
        var c = URLComponents(string: "https://duckduckgo.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: [title, writers, "original key"].filter { !$0.isEmpty }.joined(separator: " "))]
        return c?.url
    }
    /// "John Newton · 3/4 · 72 BPM"; a song without writers reads "4/4 · 80 BPM" (PLS-50).
    public var subtitle: String { [artist, time, "\(bpm) BPM"].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// The parsed chart a `Song` keeps beside its text. A class, so the copies of a song a list makes share one parse; equal to every other
/// instance, since the text it was read from is the song's own value and is already compared.
public final class ParsedChart: Hashable, @unchecked Sendable {
    private let lock = NSLock()
    private var song: ChordProSong?

    public func value(of text: String) -> ChordProSong {
        lock.lock()
        defer { lock.unlock() }
        if let song { return song }
        let parsed = ChordPro.parse(text)
        song = parsed
        return parsed
    }

    public static func == (_: ParsedChart, _: ParsedChart) -> Bool { true }
    public func hash(into _: inout Hasher) {}
}
