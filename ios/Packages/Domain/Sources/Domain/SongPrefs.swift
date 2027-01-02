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
    /// This person's own marks on the team's chart (PLS-112): chords hidden, struck through or played as another; nil is none. They are set
    /// through `chords`, with the chart they are on.
    public internal(set) var marks: [ChordMark]?
    /// Chords this person added over words of the team's chart (PLS-171); nil is none. Set through `chords`, like the marks.
    public internal(set) var addedChords: [AddedChord]?
    /// The texts of the charts the marks and the added chords are on (`MyChords`), kept on this device only.
    var marksChart: String?
    var addedChart: String?
    /// The marks and added chords as they were before a changed chart last moved them (`match`): the server, or another device of the person,
    /// can still have them so.
    var chordsBefore: MyChords?
    /// The backing band on this song's click (PLS-489); `BandPrefs.on` false is off.
    public var band = BandPrefs()
    /// One line about marks the team's change took away, shown once on the song page and kept on this device only.
    public var markNotice: String?
    /// How well the person knows the song (PLS-975); nil is no mark. Private, sent only with their own settings.
    public var progress: SongProgress?
    /// The song page's one-tap Can play offer, kept on this device only; read it through `shownOffer`.
    public var canPlayOffer: CanPlayOffer?
    /// The person's changes the server has not answered yet, kept on this device only.
    public private(set) var unsent: UnsentSettings?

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
        marksChart = try c.decodeIfPresent(String.self, forKey: .marksChart)
        addedChart = try c.decodeIfPresent(String.self, forKey: .addedChart)
        chordsBefore = try c.decodeIfPresent(MyChords.self, forKey: .chordsBefore)
        band = try c.decode(.band, default: BandPrefs())
        markNotice = try c.decodeIfPresent(String.self, forKey: .markNotice)
        progress = try c.decodeIfPresent(SongProgress.self, forKey: .progress)
        canPlayOffer = try c.decodeIfPresent(CanPlayOffer.self, forKey: .canPlayOffer)
        unsent = try c.decodeIfPresent(UnsentSettings.self, forKey: .unsent)
    }
}

/// How often the person changed each setting since the server last answered it; one that is missing has nothing to send. A count and not a
/// switch, so a change made while an earlier one is on its way still goes. A count of 0 is a value the person did not choose here since, and
/// what the server has goes before it: a setting that was already here when the app was updated, which nobody knows whether the server has, or
/// chords that a changed chart moved (`SongPrefs.match`). It is sent only after the server was read.
public struct UnsentSettings: Codable, Hashable, Sendable {
    /// By name, so a store saved by a newer version of the app, with a setting this one does not have, still opens.
    private var counts: [String: Int] = [:]

    init() {}

    public init(from decoder: Decoder) throws { counts = try decoder.singleValueContainer().decode([String: Int].self) }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(counts)
    }

    subscript(setting: SongPrefs.KeptSetting) -> Int? {
        get { counts[setting.rawValue] }
        set { counts[setting.rawValue] = newValue }
    }

    var holdsFound: Bool { counts.values.contains(0) }

    var holdsChanges: Bool { counts.values.contains { $0 > 0 } }
}

extension SongPrefs {
    /// The settings the server keeps for the person. A save changes only those changed here: sent from a device that has not read the server
    /// since, any other value is an old one, which would undo what the person did on another device. The rest of `SongPrefs` stays on this
    /// device. The names are saved (`UnsentSettings`), so a case keeps its name.
    public enum KeptSetting: String, CaseIterable, Sendable {
        /// `textSize` is `fit` and `size`, which one tap sets together.
        case key, capo, lyricsOnly, textSize, columns, showNotes, showDiagrams, practiceBpm, progress, marks, addedChords
    }

    private func holds(_ setting: KeptSetting, as other: SongPrefs) -> Bool {
        switch setting {
        case .key: key == other.key
        case .capo: capo == other.capo
        case .lyricsOnly: lyricsOnly == other.lyricsOnly
        case .textSize: fit == other.fit && size == other.size
        case .columns: columns == other.columns
        case .showNotes: showNotes == other.showNotes
        case .showDiagrams: showDiagrams == other.showDiagrams
        case .practiceBpm: practiceBpm == other.practiceBpm
        case .progress: progress == other.progress
        case .marks: (marks ?? []) == (other.marks ?? [])
        case .addedChords: (addedChords ?? []) == (other.addedChords ?? [])
        }
    }

    public func isUnsent(_ setting: KeptSetting) -> Bool { unsent?[setting] != nil }

    /// The person changed the setting on this device.
    public mutating func changed(_ setting: KeptSetting) {
        var now = unsent ?? UnsentSettings()
        now[setting] = (now[setting] ?? 0) + 1
        unsent = now
    }

    /// A changed chart moved the person's chords on this device, which is no choice of theirs.
    mutating func moved(_ setting: KeptSetting) {
        guard unsent?[setting] ?? 0 == 0 else { return changed(setting) }
        var now = unsent ?? UnsentSettings()
        now[setting] = 0
        unsent = now
    }

    /// Marks as changed what differs from `before`.
    public mutating func noteChanges(since before: SongPrefs) {
        for setting in KeptSetting.allCases where !holds(setting, as: before) { changed(setting) }
    }

    /// The server's copy of the setting replaced this device's.
    public mutating func replaced(_ setting: KeptSetting) {
        unsent?[setting] = nil
        if unsent == UnsentSettings() { unsent = nil }
    }

    /// The server took or refused `sent`, these settings as they were when the save began. A setting changed since then stays unsent.
    public mutating func settled(_ sent: SongPrefs) {
        for setting in KeptSetting.allCases where sent.isUnsent(setting) && sent.unsent?[setting] == unsent?[setting] {
            // Moving chords counts nothing, so their places tell whether the chart moved them again meanwhile.
            if unsent?[setting] == 0, !holds(setting, as: sent) { remember(setting, of: sent.chords) } else { replaced(setting) }
        }
    }

    /// The song has a new id, under which the server may hold none of these settings yet: every one goes with the next save.
    public mutating func movedToNewSong() {
        let untouched = SongPrefs()
        for setting in KeptSetting.allCases where !isUnsent(setting) && !holds(setting, as: untouched) { changed(setting) }
    }

    // MARK: Settings the server's own go before

    /// Whether some setting waits for a read of the server to say if it has one of its own.
    public var holdsFound: Bool { unsent?.holdsFound == true }

    /// Whether the person changed a setting on this device that the server has not answered.
    public var holdsChanges: Bool { unsent?.holdsChanges == true }

    /// Those of `settings` that are not as on a song nobody touched were here when the app was updated.
    public mutating func found(_ settings: [KeptSetting]) {
        let untouched = SongPrefs()
        var now = unsent ?? UnsentSettings()
        for setting in settings where !isUnsent(setting) && !holds(setting, as: untouched) { now[setting] = 0 }
        if now != UnsentSettings() { unsent = now }
    }

    /// The server was read and has none of what was found here: it goes with the next save.
    public mutating func serverLacksFound() {
        for setting in KeptSetting.allCases where unsent?[setting] == 0 { changed(setting) }
    }

    /// The server's settings are in place, over `held`: what the person had changed there stays.
    public mutating func keepChanges(of held: SongPrefs) {
        for setting in KeptSetting.allCases {
            guard let count = held.unsent?[setting], count > 0 else { continue }
            take(setting, from: held)
            var now = unsent ?? UnsentSettings()
            now[setting] = count
            unsent = now
        }
    }

    private mutating func take(_ setting: KeptSetting, from other: SongPrefs) {
        switch setting {
        case .key: key = other.key
        case .capo: capo = other.capo
        case .lyricsOnly: lyricsOnly = other.lyricsOnly
        case .textSize: (fit, size) = (other.fit, other.size)
        case .columns: columns = other.columns
        case .showNotes: showNotes = other.showNotes
        case .showDiagrams: showDiagrams = other.showDiagrams
        case .practiceBpm: practiceBpm = other.practiceBpm
        case .progress: progress = other.progress
        case .marks: (marks, marksChart) = (other.marks, other.marksChart)
        case .addedChords: (addedChords, addedChart) = (other.addedChords, other.addedChart)
        }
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
