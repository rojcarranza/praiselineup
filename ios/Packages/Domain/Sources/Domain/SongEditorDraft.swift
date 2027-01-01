import ChordKit
import Foundation

/// What the song editor holds (PRD 6.1 B, wireframe screen 12): the ChordPro chart as typed and the credits beside it.
/// Directives pasted or typed into the chart fill the fields (a pasted directive is lifted out of the text; a typed one fills
/// an empty field, and a typed key, tempo or time line is read once); on save the fields are written as directives above the chart.
/// The box keeps the text as written, chords above the words, ChordPro or both; the chart and the saved song are always its `SongTextReading`.
public struct SongEditorDraft: Equatable, Sendable {
    public var text = "" { didSet { read() } }
    public var title = ""
    public var writers = ""
    public var copyright = ""
    public var ccli = ""
    public var key = "G"
    /// The key of the recording, "" when nobody has set it.
    public var originalKey = ""
    /// The key each singer leads the song in, in the order they were added.
    public var singerKeys: [SingerKey] = []
    public var bpm = 80
    public var time = "4/4" { didSet { refreshBeats() } }
    /// Tags such as Communion or Fast (PLS-330), saved as `{tag: ...}` lines above the chart.
    public var tags: [String] = []

    /// What the text holds, read with the chart: the chord count and notation for the status line, a lone web address, and whether Beats per chord
    /// applies. The chart is parsed once each time the text changes rather than each time the editor reads it: a key typed into any field
    /// redraws the editor, which reads the chart for Save, the live preview and the beats per chord, and on a long song each read took a whole
    /// parse (issue #1209). Only `read()` writes it.
    public private(set) var reading = SongTextReading.read("")
    public var chart: ChordProSong { reading.chart }
    /// The chart's lines that have chords, but not bar rows, whose beats the bars already say: worked out with the chart and again when the
    /// time signature changes, as each guesses its beats from the words.
    public private(set) var beatsLines: [BeatsLine] = []

    /// The chart's header lines by name, as the song or a pasted text wrote them; one typed into the chart box stays in the text until the save.
    /// A line without a field, such as a subtitle, is saved as it came, and one that has a field while it says what the field shows (`isShown`).
    private var headers: [String: String] = [:]
    /// The tempo the field had once the song's or a typed or pasted text's tempo line was read.
    private var tempoWhenRead = 80

    /// What the song had when it was opened, so an unchanged credit keeps the song's own credit lines.
    private var loaded: (writers: String, copyright: String, ccli: String, chart: ChartCredits)?
    /// The song the editor opened on.
    private var opened: Song?
    /// The singer directives already read from pasted or typed ChordPro, so a typed line that stays in the text until save
    /// is read once: a singer removed afterwards stays removed when the text changes again.
    private var absorbedSingerKeys: Set<String> = []
    /// The singers whose key was set in this edit, the one they had picked again included: a corrected name of the song's key leaves theirs alone.
    /// Lower-case names, as `SingerKey.isFor` matches them. Two drafts that differ only here are not equal, since the screen hands the
    /// sitting only a draft that differs.
    private var singersSet: Set<String> = []
    /// The key, tempo and time lines the chart text held at the last read, so each typed line is read once: a key, tempo or time picked
    /// afterwards holds while the line stays in the text, and an edited line is a new line.
    private var absorbedFieldLines: Set<String> = []

    public static let timeOptions = ["3/4", "4/4", "6/8"]
    public var timeOptions: [String] { Self.timeOptions.contains(time) ? Self.timeOptions : [time] + Self.timeOptions }

    public init() {}

    /// The editor opened on a saved song: the chart without its meta directives, the credits taken from them.
    public init(song: Song) {
        let meta = song.chart.meta
        text = Self.body(of: song.chordPro)
        title = song.title
        writers = song.writersLine ?? song.artist
        copyright = meta["copyright"] ?? ""
        ccli = meta["ccli"] ?? Self.ccliNumber(in: song.credits) ?? ""
        key = song.key
        originalKey = song.originalKey ?? ""
        singerKeys = song.singerKeys
        bpm = song.bpm
        time = song.time
        tags = song.tags
        loaded = (writers, copyright, ccli, ChartCredits(meta: meta))
        opened = song
        headers = meta
        tempoWhenRead = bpm
        // An initialiser's own writes skip the observers, so the chart and its lines of chords are read here.
        read()
    }

    public static func == (a: SongEditorDraft, b: SongEditorDraft) -> Bool {
        a.text == b.text && a.title == b.title && a.writers == b.writers && a.copyright == b.copyright && a.ccli == b.ccli
            && a.key == b.key && a.originalKey == b.originalKey && a.singerKeys == b.singerKeys && a.singersSet == b.singersSet
            && a.bpm == b.bpm && a.time == b.time && a.tags == b.tags && a.headers == b.headers
    }

    // MARK: Header lines

    /// The header lines that have a field, or credits read into one.
    private static let fieldHeaders: Set<String> = [
        "title", "artist", "composer", "lyricist", "copyright", "ccli", "key", "original_key", "tempo", "time",
    ]

    /// Whether the key, recording key, tempo or time line says what its field shows: "Dbm" does for C♯m. A tempo that is not a whole number does for
    /// what the readers of files make of it: the whole beats of "68.5", or the 80 of a song with no tempo, unless 80 was picked after the line was read.
    private func isShown(_ line: String, for header: String) -> Bool {
        func names(_ key: String) -> Bool { Note.parse(line) != nil && KeyNames.normalized(line) == KeyNames.normalized(key) }
        switch header {
        case "key": return names(key)
        case "original_key": return originalKey.isEmpty ? Note.parse(line) == nil : names(originalKeyInMode)
        case "tempo": return Int(line).map { $0 == bpm } ?? (bpm == 80 && tempoWhenRead == 80 || Double(line).map { $0.rounded(.towardZero) } == Double(bpm))
        default: return line == time
        }
    }

    /// What a header line says on a save: the one in the chart box, else the one the song or the pasted text came with, else its field.
    private func headerLine(_ name: String) -> String? {
        let lines = [chart.meta[name], headers[name]].compactMap(\.self)
        let line: String
        if Self.fieldHeaders.contains(name) {
            let field =
                switch name {
                case "key": KeyNames.chordPro(key)
                case "original_key": originalKey.isEmpty ? "" : KeyNames.chordPro(originalKeyInMode)
                case "tempo": "\(bpm)"
                default: time
                }
            line = lines.first { isShown($0, for: name) } ?? field
        } else {
            line = lines.first ?? ""
        }
        return line.isEmpty ? nil : "{\(name): \(line)}"
    }

    // MARK: The chart

    public var hasChart: Bool { chart.sections.contains { !$0.lines.isEmpty } }

    /// Reads `text` once: the chart, the status and, only when the text holds nothing but bracket chords, the lines Beats per chord offers.
    private mutating func read() {
        reading = SongTextReading.read(text)
        refreshBeats()
    }

    /// Beats per chord is derived, never stored: it shows only for text that holds only bracket chords, since each beat is written into the
    /// bracket chord's own line of the text.
    private mutating func refreshBeats() {
        beatsLines = reading.holdsOnlyBracketChords ? Self.beatsLines(of: chart, beatsPerBar: beatsPerBar) : []
    }
    /// A title is always required. A text that is only a web address is not a chord sheet, so it never saves as a song. Writers and a copyright line are required for a new song (PRD 6.1 B) and for a song that has them,
    /// so an edit never removes a credit (PRD 8, rule 2); a song that came without one, such as a chord sheet read with no copyright
    /// line, saves without it. A public domain song has no CCLI number.
    public var isComplete: Bool {
        hasChart && !reading.isWebAddress && !Self.isBlank(title) && !(requiresWriters && Self.isBlank(writers))
            && !(requiresCopyright && Self.isBlank(copyright))
    }
    public var requiresWriters: Bool { loaded.map { !Self.isBlank($0.writers) } ?? true }
    public var requiresCopyright: Bool { loaded.map { !Self.isBlank($0.copyright) } ?? true }
    private static func isBlank(_ value: String) -> Bool { value.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Lines of ChordPro that are meta directives (title, key, tempo and the like), singers' keys and tags among them: the editor shows them as fields.
    public static func isMetaDirective(_ raw: String) -> Bool {
        guard let name = ChordPro.directive(raw)?.name else { return false }
        return ChordPro.metaDirectives[name] != nil || name == ChordPro.singerKeyDirective || name == SongTags.directive
    }

    /// The chart without its meta directives and the blank lines above it.
    public static func body(of chordPro: String) -> String {
        var lines = chordPro.components(separatedBy: .newlines).filter { !isMetaDirective($0) }
        while lines.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeFirst() }
        return lines.joined(separator: "\n")
    }

    public static func ccliNumber(in credits: [String]) -> String? { CCLINumber.find(in: credits) }

    // MARK: Beats per chord

    /// One chart line with chords, for entering how many beats each chord is played (`ChordTimeline`).
    public struct BeatsLine: Identifiable, Equatable, Sendable {
        /// The section and line as the chart is read, repeats not folded: where `setBeats` writes.
        public var section: Int
        public var line: Int
        public var sectionLabel: String?
        public var lyrics: String
        public var chords: [String]
        /// What each chord plays now: what was entered, else the guess from the words (`BeatGuess`).
        public var beats: [Int]
        /// Whether beats were entered for this line (else the guess shows).
        public var entered: Bool
        public var id: String { "\(section).\(line)" }
    }

    /// How many beats make a bar in this time signature, the beats a chord plays until the editor says otherwise.
    public var beatsPerBar: Int { max(Int(time.split(separator: "/").first ?? "4") ?? 4, 1) }

    private static func beatsLines(of chart: ChordProSong, beatsPerBar: Int) -> [BeatsLine] {
        var out: [BeatsLine] = []
        for (s, section) in chart.sections.enumerated() where section.repeatOf == nil {
            for (l, line) in section.lines.enumerated() {
                let chords = line.segments.compactMap(\.chord)
                guard !chords.isEmpty, BarRow(line, beatsPerBar: beatsPerBar) == nil else { continue }
                let entered = line.beats.flatMap { $0.count == chords.count ? $0 : nil }
                out.append(
                    BeatsLine(
                        section: s, line: l, sectionLabel: section.label, lyrics: line.lyrics.trimmingCharacters(in: .whitespaces), chords: chords,
                        beats: entered ?? BeatGuess.beats(for: line, beatsPerBar: beatsPerBar), entered: entered != nil))
            }
        }
        return out
    }

    /// Sets how many beats chord `index` of the line plays; the other chords of the line keep theirs, or the guess if none were entered.
    public mutating func setBeats(section: Int, line: Int, chord index: Int, to beats: Int) {
        guard let current = beatsLines.first(where: { $0.section == section && $0.line == line }), current.beats.indices.contains(index),
            ChordPro.beatsRange.contains(beats)
        else { return }
        var all = current.beats
        all[index] = beats
        text = ChordPro.settingBeats(in: text, section: section, line: line, to: all)
    }

    /// Takes the entered beats off a line, which plays the guess from its words again.
    public mutating func clearBeats(section: Int, line: Int) {
        text = ChordPro.settingBeats(in: text, section: section, line: line, to: nil)
    }

    // MARK: Typing and pasting

    /// Pasted text, in either notation: its directives go to the fields and the text joins what the box holds, as pasted.
    public mutating func paste(_ pasted: String) {
        let read = ChordPro.parse(ChordsAboveWords.convert(pasted).chordPro)
        absorb(read, fillOnly: false)
        headers.merge(read.meta) { $1 }
        absorb(read.singerKeys, fillOnly: false)
        let body = Self.body(of: pasted)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? body : text.trimmingCharacters(in: .newlines) + "\n\n" + body
    }

    /// Puts a chord page's song in the editor in place of the web address the box held when Read this page was tapped. Nothing is changed when the
    /// box holds anything else by now. The page fills only the fields that are empty, so a title, writers or copyright line already typed stay;
    /// the key is the page's own, the one the share panel would save, since a page that states none leaves it out of the ChordPro.
    @discardableResult
    public mutating func fill(from page: Song, replacing address: String) -> Bool {
        guard text.trimmingCharacters(in: .whitespacesAndNewlines) == address else { return false }
        let read = ChordPro.parse(ChordsAboveWords.convert(page.chordPro).chordPro)
        text = Self.body(of: page.chordPro)
        absorb(read, fillOnly: true)
        headers.merge(read.meta) { $1 }
        absorb(read.singerKeys, fillOnly: true)
        key = page.key
        return true
    }

    /// A directive typed into the chart fills the field it names once the line is complete, when that field is still empty.
    public mutating func textChanged() {
        let read = chart
        let lines = Self.fieldLines(of: read)
        let fresh = lines.subtracting(absorbedFieldLines)
        absorbedFieldLines = lines
        absorb(read, fillOnly: true, takesTags: false, freshLines: fresh)
        absorb(read.singerKeys, fillOnly: true)
    }

    /// The typed key, tempo and time lines of a chart, as `name=value`.
    private static func fieldLines(of chart: ChordProSong) -> Set<String> {
        Set(["key", "tempo", "time"].compactMap { name in chart.meta[name].map { "\(name)=\($0)" } })
    }

    /// Singers' keys read from ChordPro, each directive once: a pasted line sets that singer's key; a typed one adds a singer who has none yet.
    private mutating func absorb(_ sung: [SingerKey], fillOnly: Bool) {
        for singer in sung where absorbedSingerKeys.insert(singer.directive.lowercased()).inserted {
            if !fillOnly || !singerKeys.contains(where: { $0.isFor(singer.name) }) { setSingerKey(singer.name, to: singer.key) }
        }
    }

    // MARK: Singers' keys

    /// Saves the key a person leads the song in, in place of any key they had; a new singer goes at the end.
    public mutating func setSingerKey(_ name: String, to key: String) {
        let sung = SingerKey(name: name, key: key)
        guard !sung.name.isEmpty else { return }
        if let i = singerKeys.firstIndex(where: { $0.isFor(sung.name) }) { singerKeys[i] = sung } else { singerKeys.append(sung) }
        singersSet.insert(sung.name.lowercased())
    }

    public mutating func removeSingerKey(_ name: String) {
        for sung in singerKeys where sung.isFor(name) { singersSet.remove(sung.name.lowercased()) }
        singerKeys.removeAll { $0.isFor(name) }
    }

    /// The keys a singer's key can be: the 12 major keys, or the 12 minor ones for a song in a minor key.
    public var singerKeyOptions: [String] { KeyNames.names(like: key) }

    // MARK: The key and the original key

    /// One group of the Key menu: the 12 major keys or the 12 minor ones.
    public struct KeyGroup: Hashable, Sendable {
        public var minor: Bool
        public var keys: [String]
    }

    /// The Key menu sets the song's mode as well as its tonic, so it offers all 24 keys: the 12 in the song's own mode first, as the Key sheet
    /// shows them, then the 12 in the other mode.
    public var keyGroups: [KeyGroup] {
        let major = KeyGroup(minor: false, keys: KeyNames.all)
        let minor = KeyGroup(minor: true, keys: KeyNames.minor)
        return KeyNames.isMinor(key) ? [minor, major] : [major, minor]
    }

    /// The keys the recording can be in: the 12 in the song's mode, as for the singers' keys.
    public var originalKeyOptions: [String] { KeyNames.names(like: key) }

    /// The original key in the song's mode, "" when not set: what the Original key menu shows and the song saves. A key picked before the
    /// song's own key moved to the other mode follows it there.
    public var originalKeyInMode: String { originalKey.isEmpty ? "" : KeyNames.inMode(originalKey, of: key) }

    /// `freshLines` is nil for a paste, which sets every field it names; for typing it holds the key, tempo and time lines not read yet.
    private mutating func absorb(_ chart: ChordProSong, fillOnly: Bool, takesTags: Bool = true, freshLines: Set<String>? = nil) {
        let meta = chart.meta
        func take(_ field: inout String, _ value: String?) { if let value, !fillOnly || field.trimmingCharacters(in: .whitespaces).isEmpty { field = value } }
        take(&title, meta["title"])
        take(&writers, SongCredits.writersField(of: ChartCredits(meta: meta)))
        take(&copyright, meta["copyright"])
        take(&ccli, meta["ccli"])
        func isFresh(_ name: String, _ value: String) -> Bool { freshLines?.contains("\(name)=\(value)") ?? true }
        if let k = meta["key"], Note.parse(k) != nil, isFresh("key", k) { key = KeyNames.normalized(k) }
        if let k = meta["original_key"] {
            let trimmed = k.trimmingCharacters(in: .whitespaces)
            if Note.parse(trimmed) != nil, !fillOnly || originalKey.isEmpty { originalKey = KeyNames.normalized(trimmed) }
        }
        if let raw = meta["tempo"], isFresh("tempo", raw) {
            if let t = Int(raw), (30...300).contains(t) { bpm = t }
            tempoWhenRead = bpm
        }
        if let t = meta["time"], t.contains("/"), isFresh("time", t) { time = t }
        // Pasted tags join the song's. A tag typed into the chart joins them on save, so a tag line half edited never becomes a tag.
        if takesTags { for tag in chart.tags { tags = SongTags.adding(tag, to: tags) } }
    }

    /// Adds a typed tag; false when it is empty or the song has it already.
    @discardableResult public mutating func addTag(_ raw: String) -> Bool {
        let before = tags.count
        tags = SongTags.adding(raw, to: tags)
        return tags.count > before
    }

    public mutating func removeTag(_ tag: String) { tags.removeAll { SongTags.key($0) == SongTags.key(tag) } }

    /// Adds an empty section at the end: the next verse number, Chorus, or Bridge (wireframe "+ Verse", "+ Chorus", "+ Bridge").
    /// Returns where its empty line is, as a UTF-16 offset into the text.
    @discardableResult public mutating func addSection(_ kind: String) -> Int {
        let labels = chart.sections.compactMap(\.label)
        let label: String
        if kind == "verse" {
            label = "Verse \(labels.filter { $0.lowercased().hasPrefix("verse") }.count + 1)"
        } else {
            let same = labels.filter { $0.lowercased().hasPrefix(kind) }.count
            label = same == 0 ? kind.capitalized : "\(kind.capitalized) \(same + 1)"
        }
        let close = "\n{end_of_\(kind)}\n"
        let block = "{start_of_\(kind): \(label)}\n" + close
        let trimmed = text.trimmingCharacters(in: .newlines)
        text = trimmed.isEmpty ? block : trimmed + "\n\n" + block
        return text.utf16.count - close.utf16.count
    }

    // MARK: Saving

    /// The song this draft saves: the fields as directives above the chart as the text reads; what was not changed stays as it was.
    public func song(existing: Song?, id: String) -> Song {
        var head = ["{title: \(title.trimmingCharacters(in: .whitespaces))}"]
        head += ChordPro.headerNames.filter { !Self.fieldHeaders.contains($0) }.compactMap(headerLine)
        var named = ChartCredits(
            artist: writers.isEmpty ? nil : writers, copyright: copyright.isEmpty ? nil : copyright, ccli: ccli.isEmpty ? nil : ccli)
        let sameWriters = existing != nil && loaded?.writers == writers
        // Writers left alone keep the chart's own lines, so a composer and a lyricist stay two.
        if sameWriters, let chart = loaded?.chart, SongCredits.writersField(of: chart) != nil {
            (named.artist, named.composer, named.lyricist) = (chart.artist, chart.composer, chart.lyricist)
        }
        head += named.directives
        head += ["key", "original_key"].compactMap(headerLine)
        head += keptSingerKeys.map(\.directive)
        let tags = ChordPro.tags(in: text).reduce(self.tags) { SongTags.adding($1, to: $0) }
        head += ["tempo", "time"].compactMap(headerLine) + tags.map { "{\(SongTags.directive): \($0)}" } + [""]
        let chordPro = head.joined(separator: "\n") + "\n" + Self.body(of: reading.chordPro).trimmingCharacters(in: .newlines) + "\n"
        let credits: [String]
        if let existing, let loaded, sameWriters, loaded.copyright == copyright, loaded.ccli == ccli {
            credits = existing.credits
        } else {
            // The song prints what its chart now names; only the church's own licence line is not in the chart.
            credits = (existing?.credits ?? []).filter { $0.hasPrefix("CCLI Lic") }
        }
        return Song(
            id: id, title: title.trimmingCharacters(in: .whitespaces), artist: shortName(existing: existing, sameWriters: sameWriters), key: key, time: time,
            bpm: bpm,
            starter: false, combined: existing?.combined ?? false, credits: credits, chordPro: chordPro,
            stageNote: existing?.stageNote, feel: existing?.feel, subdivision: existing?.subdivision, countInBars: existing?.countInBars ?? 1,
            archived: existing?.archived)
    }

    /// The singers' keys as the editor shows and saves them, in the song's mode. One nobody set here takes a corrected name of the song's key along (`KeyCorrection`), so its singer
    /// keeps the chords they played.
    public var keptSingerKeys: [SingerKey] {
        var steps = 0
        if let opened, !singerKeys.isEmpty {
            var now = opened
            now.key = key
            now.chordPro = reading.chordPro
            steps = KeyCorrection.steps(from: opened, to: now) ?? 0
        }
        return singerKeys.map { singer in
            guard steps != 0, !singersSet.contains(singer.name.lowercased()) else { return singer.inMode(of: key) }
            return SingerKey(name: singer.name, key: KeyNames.corrected(singer.key, by: steps, in: key))
        }
    }

    /// The new song this draft saves once the song it opened has left the library: the same as an edit of that song would have saved, so what
    /// was not changed stays, under an id of its own.
    public func songAgain(of opened: Song, id: String) -> Song {
        var again = song(existing: opened, id: id)
        // An opened song out of the library, such as one a date still plays, would make a new song no list shows.
        again.archived = nil
        return again
    }

    /// The writers as lists show them. A song whose credits say more than its first writer's name, such as a Songbook hymn, keeps that name
    /// while the writers still hold it.
    private func shortName(existing: Song?, sameWriters: Bool) -> String {
        guard let name = existing?.artist, !name.isEmpty else { return writers }
        return sameWriters || (loaded?.writers != name && Self.holds(name, in: writers)) ? name : writers
    }

    /// Whether the name stands in the text as whole words: "Edward Perronet" in "Edward Perronet (1779)", and not "John Newto" in "John Newton"
    /// or "Ann" in "Ann-Marie".
    private static func holds(_ name: String, in text: String) -> Bool {
        func inWord(_ character: Character) -> Bool { character.isLetter || character.isNumber || "-'’".contains(character) }
        return text.ranges(of: name).contains { place in
            text[..<place.lowerBound].last.map(inWord) != true && text[place.upperBound...].first.map(inWord) != true
        }
    }

    /// PRD 7.5's Amazing Grace, as `-plState editor=sample` pastes it for pictures.
    public static let sampleChordPro = """
        {title: Amazing Grace}
        {lyricist: John Newton}
        {key: G}
        {tempo: 72}
        {time: 3/4}
        {start_of_verse}
        A[G]mazing [G7]grace, how [C]sweet the [G]sound
        That [G]saved a [Em]wretch like [D]me
        {end_of_verse}
        """
}
