import ChordKit
import Foundation

/// What a person set on one song, kept on this device (PRD 6.1 C: key, capo, text size and lyrics-only are personal).
public struct SongPrefs: Codable, Hashable, Sendable {
    /// The key this person plays in; nil means the team key.
    public var key: String?
    public var capo = 0
    /// nil follows My part: vocals and drums start with lyrics only.
    public var lyricsOnly: Bool?
    public var showNotes = true
    /// The strip of chord diagrams above the chart.
    public var showDiagrams = false
    /// Chords as Nashville numbers on this device (song page and stage mode).
    public var nashville = false
    /// Fit to screen picks the size; A−/A+ turn it off and set `size` (tech spec 9).
    public var fit = true
    public var size: Int?
    /// 0 auto, 1 or 2.
    public var columns = 0
    /// A personal practice tempo; nil means the team tempo.
    public var practiceBpm: Int?
    public var autoScroll = false
    /// The person's own choice for the chord light and the follow that goes with it (PLS-706 part 5); nil until they press the pill, so a song with
    /// timed chords is lit by default and a choice they made stays. `autoScroll` is kept so a pill pressed on before is still read as on.
    public var light: Bool?
    /// This person's own marks on the team's chart (PLS-112): chords hidden, struck through or played as another; nil is none.
    public var marks: [ChordMark]?
    /// Chords this person added over words of the team's chart (PLS-171); nil is none.
    public var addedChords: [AddedChord]?
    /// The backing band on this song's click (PLS-489); `BandPrefs.on` false is off.
    public var band = BandPrefs()
    /// One line about marks the team's change took away, shown once on the song page and kept on this device only.
    public var markNotice: String?
    /// How well the person knows the song (PLS-975); nil is no mark. Private, sent only with their own settings.
    public var progress: SongProgress?
    /// The song page's one-tap Can play offer, kept on this device only; read it through `shownOffer`.
    public var canPlayOffer: CanPlayOffer?

    public init(
        key: String? = nil, capo: Int = 0, lyricsOnly: Bool? = nil, showNotes: Bool = true, showDiagrams: Bool = false, nashville: Bool = false,
        fit: Bool = true, size: Int? = nil, columns: Int = 0, practiceBpm: Int? = nil, autoScroll: Bool = false, light: Bool? = nil, marks: [ChordMark]? = nil,
        addedChords: [AddedChord]? = nil, band: BandPrefs = BandPrefs(), markNotice: String? = nil, progress: SongProgress? = nil,
        canPlayOffer: CanPlayOffer? = nil
    ) {
        self.key = key
        self.capo = capo
        self.lyricsOnly = lyricsOnly
        self.showNotes = showNotes
        self.showDiagrams = showDiagrams
        self.nashville = nashville
        self.fit = fit
        self.size = size
        self.columns = columns
        self.practiceBpm = practiceBpm
        self.autoScroll = autoScroll
        self.light = light
        self.marks = marks
        self.addedChords = addedChords
        self.band = band
        self.markNotice = markNotice
        self.progress = progress
        self.canPlayOffer = canPlayOffer
    }
}

extension SongPrefs {
    /// Every key keeps its name. A field added to `SongPrefs` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decodeIfPresent(String.self, forKey: .key)
        capo = try c.decode(Int.self, forKey: .capo)
        lyricsOnly = try c.decodeIfPresent(Bool.self, forKey: .lyricsOnly)
        showNotes = try c.decode(Bool.self, forKey: .showNotes)
        showDiagrams = try c.decode(.showDiagrams, default: false)
        nashville = try c.decode(.nashville, default: false)
        fit = try c.decode(Bool.self, forKey: .fit)
        size = try c.decodeIfPresent(Int.self, forKey: .size)
        columns = try c.decode(Int.self, forKey: .columns)
        practiceBpm = try c.decodeIfPresent(Int.self, forKey: .practiceBpm)
        autoScroll = try c.decode(Bool.self, forKey: .autoScroll)
        light = try c.decodeIfPresent(Bool.self, forKey: .light)
        marks = try c.decodeIfPresent([ChordMark].self, forKey: .marks)
        addedChords = try c.decodeIfPresent([AddedChord].self, forKey: .addedChords)
        band = try c.decode(.band, default: BandPrefs())
        markNotice = try c.decodeIfPresent(String.self, forKey: .markNotice)
        progress = try c.decodeIfPresent(SongProgress.self, forKey: .progress)
        canPlayOffer = try c.decodeIfPresent(CanPlayOffer.self, forKey: .canPlayOffer)
    }
}

extension Song {
    /// The key this person's chart of the song plays in, which the Key button, stage mode and the drawings name: their own key in the
    /// song's mode, else the song's key.
    public func chartKey(_ prefs: SongPrefs) -> String { prefs.key.map { KeyNames.inMode($0, of: key) } ?? key }
}

extension SongPrefs {
    /// Whether the chord light and the chart's follow are on for a song: the person's choice, else on for a song whose chords all have timing
    /// (`ChordTimeline.isTimed`), else what Auto-scroll was set to before the choice existed.
    public func lightOn(timed: Bool) -> Bool { light ?? (autoScroll || timed) }

    /// Plays the song in `key`, named in the song's mode. The song's own key is kept as none, so the chart follows the team when it changes key.
    public mutating func choose(_ key: String, on song: Song) {
        let chosen = KeyNames.inMode(key, of: song.key)
        self.key = chosen == song.key ? nil : chosen
    }
}
