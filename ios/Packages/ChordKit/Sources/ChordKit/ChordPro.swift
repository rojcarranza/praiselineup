import Foundation

// ChordPro is the single source of truth for a song (tech spec principle 2). These types are the parsed chart.

public struct ChartSegmentModel: Hashable, Sendable {
    /// The chord as written in the file ("G7"), nil for text before the first chord.
    public var chord: String?
    public var text: String
    /// This person's own mark on the chord (PLS-112), set when the chart is drawn for them; never written back to ChordPro.
    public var mark: ChordMarkKind?

    public init(chord: String?, text: String, mark: ChordMarkKind? = nil) {
        self.chord = chord
        self.text = text
        self.mark = mark
    }
}

public struct ChartLineModel: Hashable, Sendable {
    public var segments: [ChartSegmentModel]
    /// A `{comment}` after the line: "softly here".
    public var note: String?
    /// This person's own added chords, by where they stand in the line's words (PLS-171). Set when the chart is drawn for them, like a segment's
    /// mark; never written back to ChordPro. They sit inside a segment, so no segment is added and none is renumbered.
    public var added: [Int: String] = [:]
    /// How many beats each chord of the line is played, in the order they stand, from a `{x_beats: 4 2 2}` line after it. nil when none were entered,
    /// or when their number no longer matches the line's chords (a chord added or taken away since): the line then plays the guess from its words (`BeatGuess`).
    public var beats: [Int]?

    /// The chords a `{x_beats}` line counts: a bar row's bar lines and holds are not chords, so "| B / | Ema9 / |" has two; on any other line
    /// every bracketed chord counts, "[G]Holy [/]holy [D]Lord" three.
    var timedChordCount: Int {
        guard BarRow(self, beatsPerBar: 4) != nil else { return segments.filter { $0.chord != nil }.count }
        return segments.filter { seg in seg.chord.map { !BarRow.isBarMark($0) && !BarRow.isHold($0) } ?? false }.count
    }

    public var hasChords: Bool { !added.isEmpty || segments.contains { $0.chord != nil } }
    public var lyrics: String { segments.map(\.text).joined() }
    /// Back to ChordPro text: "A[G]mazing [G7]grace".
    public var chordPro: String { segments.map { ($0.chord.map { "[\($0)]" } ?? "") + $0.text }.joined() }

    public init(segments: [ChartSegmentModel], note: String? = nil) {
        self.segments = segments
        self.note = note
    }
    public init(_ text: String, note: String? = nil) { self.init(segments: ChordPro.parseLine(text), note: note) }

    /// The line cut where it may wrap: "[G]Lord God Al[D]mighty!" is "Lord ", "God ", "Al" and "mighty!", with G over the first and
    /// D over the last. Without chords (lyrics only) a chord mark still cuts its word, but a piece with nothing to draw is left out.
    public func pieces(showingChords: Bool) -> [ChartLinePiece] {
        var pieces: [ChartLinePiece] = []
        var offset = 0
        for (index, segment) in segments.enumerated() {
            var chord = showingChords ? segment.chord : nil
            var mark = showingChords ? segment.mark : nil
            for (number, word) in Self.words(of: segment.text).enumerated() {
                if chord == nil, showingChords, let own = added[offset] {
                    chord = own
                    mark = .added
                }
                if chord != nil || !word.isEmpty {
                    let afterSpace = pieces.last.map { $0.text.last?.isWhitespace == true } ?? true
                    pieces.append(
                        ChartLinePiece(
                            chord: chord, text: word, startsWord: afterSpace || word.first?.isWhitespace == true, segment: index, word: number,
                            offset: offset, mark: mark))
                }
                chord = nil
                mark = nil
                offset += word.count
            }
        }
        return pieces
    }

    // MARK: Editing (PLS-112)

    /// The line as words and the chords at their places: the chord over "mazing" in "A[G]mazing" sits at offset 1.
    var chordPlaces: [(offset: Int, chord: String)] {
        var places: [(Int, String)] = []
        var offset = 0
        for segment in segments {
            if let chord = segment.chord { places.append((offset, chord)) }
            offset += segment.text.count
        }
        return places
    }

    /// A line from its words and the chords at their places, the same way the parser reads "A[G]mazing [G7]grace".
    public init(lyrics: String, chords: [(offset: Int, chord: String)], note: String? = nil) {
        // Two chords at one place ("[G][C]word") keep their order.
        let sorted = chords.enumerated().sorted { ($0.element.offset, $0.offset) < ($1.element.offset, $1.offset) }.map(\.element)
        var segments: [ChartSegmentModel] = []
        let chars = Array(lyrics)
        var start = 0
        var chord: String?
        for place in sorted {
            let at = min(max(place.offset, 0), chars.count)
            if chord != nil || at > start || (segments.isEmpty && at > 0) { segments.append(ChartSegmentModel(chord: chord, text: String(chars[start..<at]))) }
            chord = place.chord
            start = at
        }
        if chord != nil || start < chars.count || segments.isEmpty { segments.append(ChartSegmentModel(chord: chord, text: String(chars[start...]))) }
        self.init(segments: segments, note: note)
    }

    /// The same line with the chord at `offset` replaced by `chord`; nil takes the chord away and its words join the chord before them.
    /// Two chords at one place ("[G][C]word") are told apart by the segment the tapped one is written on.
    public func settingChord(at offset: Int, segment: Int? = nil, to chord: String?) -> ChartLineModel {
        var places: [(offset: Int, chord: String, segment: Int)] = []
        var currentOffset = 0
        for (index, piece) in segments.enumerated() {
            if let placed = piece.chord { places.append((currentOffset, placed, index)) }
            currentOffset += piece.text.count
        }
        if let hit = places.firstIndex(where: { $0.offset == offset && (segment == nil || $0.segment == segment) }) {
            if let chord { places[hit].chord = chord } else { places.remove(at: hit) }
        } else if let chord {
            places.append((offset, chord, 0))
        }
        return ChartLineModel(lyrics: lyrics, chords: places.map { ($0.offset, $0.chord) }, note: note)
    }

    /// The chord at `from` moved to `to`, in place of any chord already there; one moved to the place it is at stays, and so do those beside it.
    /// Two chords at one place ("[G][C]word") are told apart by the segment the tapped one is written on.
    public func movingChord(from: Int, segment: Int? = nil, to: Int) -> ChartLineModel {
        var places: [(offset: Int, chord: String, segment: Int)] = []
        var currentOffset = 0
        for (index, piece) in segments.enumerated() {
            if let placed = piece.chord { places.append((currentOffset, placed, index)) }
            currentOffset += piece.text.count
        }
        guard to != from, let hit = places.firstIndex(where: { $0.offset == from && (segment == nil || $0.segment == segment) }) else { return self }
        let chord = places[hit].chord
        return settingChord(at: from, segment: segment, to: nil).settingChord(at: to, to: chord)
    }

    /// The word at `offset` (up to its trailing spaces) replaced by `word`; chords after it keep their words.
    public func replacingWord(at offset: Int, length: Int, with word: String) -> ChartLineModel {
        let chars = Array(lyrics)
        guard offset >= 0, offset + length <= chars.count else { return self }
        let new = String(chars[..<offset]) + word + String(chars[(offset + length)...])
        let shift = word.count - length
        let places = chordPlaces.map { ($0.offset > offset ? $0.offset + shift : $0.offset, $0.chord) }
        return ChartLineModel(lyrics: new, chords: places, note: note)
    }

    /// Where each segment of `old` is in this line: the segment its words now start in. A chord with no words of its own, as the first of two at
    /// one place ("[G][C]word"), is told from the others there by the chords written at that place.
    /// Ink and marks addressed by segment follow their words through a chord added, moved or taken away (PLS-112).
    public func segmentMap(from old: ChartLineModel) -> [Int: Int] {
        let moved = Self.places(of: Array(old.lyrics), in: Array(lyrics))
        let (theirs, mine) = (old.segmentStarts, segmentStarts)
        var map: [Int: Int] = [:]
        for (index, start) in theirs.enumerated() {
            map[index] = mine.lastIndex { $0 <= moved[start] } ?? 0
            guard old.segments[index].text.isEmpty else { continue }
            // The place is between the letter before it and the letter after it, which a rewritten word can put some way apart.
            let from = start == 0 ? 0 : min(moved[start - 1] + 1, moved[start])
            let before = theirs.indices.filter { theirs[$0] == start }
            let after = mine.indices.filter { mine[$0] >= from && mine[$0] <= moved[start] }
            guard !after.isEmpty else { continue }
            let chords = Self.chords(before.map { old.segments[$0].chord }, in: after.map { segments[$0].chord })
            map[index] = after[chords[index - before[0]]]
        }
        return map
    }

    /// Where each of the chords at one place is among those written there now. As many as before are the same ones, changed or not.
    private static func chords(_ before: [String?], in after: [String?]) -> [Int] {
        guard before.count != after.count else { return Array(after.indices) }
        return zip(before, places(of: before, in: after)).map { chord, place in
            let at = min(place, after.count - 1)
            // Of two alike side by side, the line does not say which one was taken away: both are the one that is left.
            return at > 0 && after[at] != chord && after[at - 1] == chord ? at - 1 : at
        }
    }

    /// Where each word of `old` is in this line: the word its first letter is now in. A chord taken away or added changes which segment a
    /// word is in and how many words come before it there, so ink drawn by a word is found by both.
    public func wordMap(from old: ChartLineModel) -> [InkSegmentWord: InkSegmentWord] {
        let moved = Self.places(of: Array(old.lyrics), in: Array(lyrics))
        let segments = segmentMap(from: old)
        let mine = placedWords
        var map: [InkSegmentWord: InkSegmentWord] = [:]
        for word in old.placedWords {
            if let letter = word.text.firstIndex(where: { !$0.isWhitespace }) {
                let at = moved[word.start + word.text.distance(from: word.text.startIndex, to: letter)]
                map[word.place] = mine.last { $0.start <= at }?.place
            } else {
                // A chord with no words under it goes where its segment goes.
                map[word.place] = InkSegmentWord(segment: segments[word.place.segment] ?? 0, word: 0)
            }
        }
        return map
    }

    /// Where each segment starts in the line's words, counted in characters.
    private var segmentStarts: [Int] {
        var starts: [Int] = []
        var offset = 0
        for segment in segments {
            starts.append(offset)
            offset += segment.text.count
        }
        return starts
    }

    private var placedWords: [(place: InkSegmentWord, start: Int, text: String)] {
        var out: [(InkSegmentWord, Int, String)] = []
        var offset = 0
        for (index, segment) in segments.enumerated() {
            for (number, word) in Self.words(of: segment.text).enumerated() {
                out.append((InkSegmentWord(segment: index, word: number), offset, word))
                offset += word.count
            }
        }
        return out
    }

    /// Where each of `before`, a line's letters or the chords at one place, is in `after`, and last where their end is. One that was written over
    /// keeps its place among those written instead of it.
    private static func places<Written: Equatable>(of before: [Written], in after: [Written]) -> [Int] {
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in after.difference(from: before) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        let kept = after.indices.filter { !inserted.contains($0) }
        var moved = [Int](repeating: after.count, count: before.count + 1)
        var next = 0
        var from = 0
        var run = 0
        for index in before.indices {
            if removed.contains(index) {
                let end = next < kept.count ? kept[next] : after.count
                moved[index] = min(from + run, max(from, end - 1))
                run += 1
            } else {
                moved[index] = kept[next]
                from = kept[next] + 1
                next += 1
                run = 0
            }
        }
        return moved
    }

    /// "Lord God Al" as "Lord ", "God " and "Al": spaces stay with the word before them. An empty text is one empty word, for a chord to sit over.
    private static func words(of text: String) -> [String] {
        var words: [String] = []
        var word = ""
        for ch in text {
            if !ch.isWhitespace, word.last?.isWhitespace == true, word.contains(where: { !$0.isWhitespace }) {
                words.append(word)
                word = ""
            }
            word.append(ch)
        }
        words.append(word)
        return words
    }
}

/// A part of a chart line: one word with the spaces after it, or the part of a word up to a chord mark inside it.
public struct ChartLinePiece: Hashable, Sendable {
    /// The chord over the piece's start, as written; only the first piece of a segment has one.
    public var chord: String?
    public var text: String
    /// False inside a word: the piece stays on the row of the piece before it while the word fits a row.
    public var startsWord: Bool
    /// The segment of the line this piece is cut from, which ink on the chart attaches to.
    public var segment = 0
    /// Which word of that segment it is, counted from 0.
    public var word = 0
    /// Where the piece starts in the line's words, counted in characters.
    public var offset = 0
    /// This person's mark on the piece's chord, if any.
    public var mark: ChordMarkKind?

    public init(chord: String?, text: String, startsWord: Bool, segment: Int = 0, word: Int = 0, offset: Int = 0, mark: ChordMarkKind? = nil) {
        self.chord = chord
        self.text = text
        self.startsWord = startsWord
        self.segment = segment
        self.word = word
        self.offset = offset
        self.mark = mark
    }
}

/// What a section name stands for, which sets the colour of its tag (PLS-585). The first word of the name decides, in any capitals:
/// verse, pre (pre-chorus), chorus or refrain, bridge; every other name is `other`. Only English names are read.
public enum SectionKind: Hashable, Sendable {
    case verse, preChorus, chorus, bridge, other

    public init(name: String) {
        let word = name.lowercased().split(whereSeparator: { !$0.isLetter }).first.map(String.init) ?? ""
        switch word {
        case "verse": self = .verse
        case "pre", "prechorus": self = .preChorus
        case "chorus", "refrain": self = .chorus
        case "bridge": self = .bridge
        default: self = .other
        }
    }
}

public struct ChartSectionModel: Hashable, Sendable {
    public var label: String?
    /// A `{comment}` right after the section starts, "build", or one right before a repeat.
    public var note: String?
    public var lines: [ChartLineModel] = []
    /// Set for a `{chorus: Verse 1}` reference, shown as "Verse 1 again" instead of lines.
    public var repeatOf: String?
    /// Where this section stands in the song's chart, and how many of that section's lines come before the ones here (a section the fit
    /// split over two columns): ink on the chart attaches to the line it was drawn by, whatever column or page the line is in.
    public var origin = 0
    public var lineOffset = 0
    /// The name of the section this part carries on, when the fit split a section over two columns or pages: the part's first line stands
    /// under a paler tag with that name and "continued" (PLS-585).
    public var continues: String?

    public init(
        label: String? = nil, note: String? = nil, lines: [ChartLineModel] = [], repeatOf: String? = nil, origin: Int = 0, lineOffset: Int = 0,
        continues: String? = nil
    ) {
        self.label = label
        self.note = note
        self.lines = lines
        self.repeatOf = repeatOf
        self.origin = origin
        self.lineOffset = lineOffset
        self.continues = continues
    }

    /// A repeat's label without its count: "Chorus 1 (2x)" is a repeat of "Chorus 1".
    public var repeatTarget: String? { repeatOf.map(Self.withoutCount) }
    /// "Chorus 1 (2x)" as "Chorus 1".
    public static func withoutCount(_ label: String) -> String { label.replacingOccurrences(of: #"\s*\(\d+x\)\s*$"#, with: "", options: .regularExpression) }
    /// How many times a repeat is played, from "(2x)" after its label.
    public var repeatCount: Int? {
        guard let again = repeatOf, let match = again.range(of: #"\((\d+)x\)\s*$"#, options: .regularExpression) else { return nil }
        return Int(again[match].filter(\.isNumber))
    }

    /// Every chord as written, in order of first appearance.
    public var chords: [String] {
        var seen: [String] = []
        for c in lines.flatMap({ $0.segments.compactMap(\.chord) }) where !seen.contains(c) { seen.append(c) }
        return seen
    }
}

extension Array where Element == ChartSectionModel {
    /// The sections in the order the band plays them: each section stands where `order` first names it and every later name is a repeat of it,
    /// which `ChordTimeline` plays again. Sections keep their `origin`, so ink and the click still find the chart's own lines. The chart as it is
    /// when the order no longer fits it: a name that is no section's, a name two sections share, or a section the order leaves out.
    public func playing(in order: [String]?) -> [ChartSectionModel] {
        guard let order, let index = places(in: order) else { return self }
        var seen = Set<String>()
        return order.map { name in
            if seen.insert(name).inserted { return self[index[name]!] }
            return ChartSectionModel(repeatOf: name)
        }
    }

    /// Where each section stands in the chart, in the order the band first plays them: as `order` first names them, then the sections it names
    /// none of (a repeat the chart writes, a section with no lines) as written. The chart's own order when `order` does not fit it (`playing(in:)`).
    func firstPlayed(in order: [String]?) -> [Int] {
        guard let order, let index = places(in: order) else { return [Int](indices) }
        var seen = Set<String>()
        let named = order.filter { seen.insert($0).inserted }.map { index[$0]! }
        return named + indices.filter { !named.contains($0) }
    }

    /// `order` when the sections are played in it; nil when there is none or it no longer fits them, as `playing(in:)` ignores it then.
    public func fitting(_ order: [String]?) -> [String]? {
        guard let order, places(in: order) != nil else { return nil }
        return order
    }

    /// Where the section of each name in `order` stands; nil when the order does not fit the chart.
    private func places(in order: [String]) -> [String: Int]? {
        guard !order.isEmpty else { return nil }
        let counted = enumerated().filter { $0.element.repeatOf == nil && !$0.element.lines.isEmpty }
        var index: [String: Int] = [:]
        for (i, section) in counted {
            guard let label = section.label, index[label] == nil else { return nil }
            index[label] = i
        }
        guard order.allSatisfy({ index[$0] != nil }), index.values.allSatisfy({ i in order.contains { index[$0] == i } }) else { return nil }
        return index
    }

    /// A labelled section whose lines repeat an earlier section of the same label is shown once: later ones become "Chorus again", which
    /// saves a guitarist a page turn in stage mode.
    public var collapsingRepeats: [ChartSectionModel] {
        var seen: [String: [ChartLineModel]] = [:]
        return map { section in
            guard let label = section.label, section.repeatOf == nil, !section.lines.isEmpty else { return section }
            if let first = seen[label] {
                let repeats =
                    first.count == section.lines.count
                    && zip(first, section.lines).allSatisfy { first, line in
                        var untimed = line
                        untimed.beats = first.beats
                        return untimed == first && (line.beats == nil || line.beats == first.beats)
                    }
                return repeats ? ChartSectionModel(repeatOf: label) : section
            }
            seen[label] = section.lines
            return section
        }
    }
}

/// The key one singer leads a song in ("Anna Visser" sings it in G), kept in the chart as `{x_singer_key: Anna Visser: G}`
/// so it travels with the song like its original key. ChordPro leaves directives that start with `x_` to the app that wrote them,
/// and other apps skip them.
public struct SingerKey: Hashable, Sendable {
    public var name: String
    /// The key in the design's spelling ("B♭"); a minor key keeps its "m".
    public var key: String

    public init(name: String, key: String) {
        self.name = name.trimmingCharacters(in: .whitespaces)
        self.key = KeyNames.normalized(key)
    }

    /// Reads a directive's argument, "Anna Visser: Bb": the name, then the key after the last colon. nil without a name or a key.
    public init?(directive argument: String) {
        guard let colon = argument.lastIndex(of: ":") else { return nil }
        let name = argument[..<colon].trimmingCharacters(in: .whitespaces)
        let key = argument[argument.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let (_, rest) = Note.parse(key), rest.isEmpty || rest == "m" else { return nil }
        self.init(name: name, key: key)
    }

    /// The chart line, with the key in ChordPro's ASCII spelling: `{x_singer_key: Anna Visser: Bb}`.
    public var directive: String { "{\(ChordPro.singerKeyDirective): \(name): \(KeyNames.chordPro(key))}" }

    /// The same singer with the key's tonic in the mode of `songKey`: minor when the song is in a minor key, major otherwise.
    public func inMode(of songKey: String) -> SingerKey { SingerKey(name: name, key: KeyNames.inMode(key, of: songKey)) }

    /// Whether this key is the one saved for that person: names match whatever their case and spacing.
    public func isFor(_ person: String) -> Bool {
        name.lowercased() == person.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The singer's first name, or the whole name where another of `all` has the same first name.
    public func shortName(among all: [SingerKey]) -> String {
        func first(_ name: String) -> String { String(name.split(separator: " ").first ?? Substring(name)) }
        let mine = first(name)
        return all.filter { first($0.name).lowercased() == mine.lowercased() }.count > 1 ? name : mine
    }
}

public struct ChordProSong: Hashable, Sendable {
    public var meta: [String: String] = [:]
    /// The key each singer leads the song in, in the order the chart lists them; one per name.
    public var singerKeys: [SingerKey] = []
    /// The song's `{tag: ...}` lines in order, once each (PLS-330).
    public var tags: [String] = []
    public var sections: [ChartSectionModel] = []
    /// The section names in the order the band plays them (`{x_order}`); nil when the chart says none.
    public var order: [String]?

    public init(meta: [String: String] = [:], singerKeys: [SingerKey] = [], tags: [String] = [], sections: [ChartSectionModel] = [], order: [String]? = nil) {
        self.meta = meta
        self.singerKeys = singerKeys
        self.tags = tags
        self.sections = sections
        self.order = order
    }

    public var title: String? { meta["title"] }
    public var key: String? { meta["key"] }
    public var chords: [String] {
        var seen: [String] = []
        for c in sections.flatMap(\.chords) where !seen.contains(c) { seen.append(c) }
        return seen
    }
}

public enum ChordPro: Sendable {
    public static let metaDirectives: [String: String] = [
        "title": "title", "t": "title", "subtitle": "subtitle", "st": "subtitle", "artist": "artist", "composer": "composer",
        "lyricist": "lyricist", "copyright": "copyright", "ccli": "ccli", "key": "key", "original_key": "original_key", "tempo": "tempo", "time": "time",
    ]
    /// The names a song's header lines are written under, in the order a written chart has them. A name read but not placed here is written last, so a
    /// header line the app learns to read is never lost on a save.
    public static let headerNames: [String] = {
        let placed = ["title", "subtitle", "artist", "composer", "lyricist", "copyright", "ccli", "key", "original_key", "tempo", "time"]
        return placed + Set(metaDirectives.values).subtracting(placed).sorted()
    }()
    /// A singer's key (`SingerKey`); one line for each singer.
    public static let singerKeyDirective = "x_singer_key"
    /// The beats of each chord of the chart line before it (`ChordTimeline`): `{x_beats: 4 2 2}`. ChordPro leaves `x_` directives to the app that
    /// wrote them, so other apps skip the line.
    static let beatsDirective = "x_beats"
    /// The order the band plays the sections in, by their names: `{x_order: Intro; Intro; Verse 1; Chorus; Verse 2; Chorus}`, which may play a
    /// section before the place the chart writes it (a chart that writes both verses, then the chorus once). The chart is drawn as
    /// written; only the timeline plays this order, so the click and the band backing both do (`ChartSectionModel` `playing(in:)`). Other apps skip the line.
    static let orderDirective = "x_order"
    /// The section names an `{x_order}` line's text holds.
    static func orderNames(_ arg: String) -> [String] {
        arg.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    /// Up to 64 bars of 4 beats, so an intro the band holds for many bars fits in one chord's beats.
    public static let beatsRange = 1...256

    /// Reads "4 2 2" (spaces or commas) as beats; nil when any is not a whole number in `beatsRange`.
    static func parseBeats(_ argument: String?) -> [Int]? {
        guard let argument else { return nil }
        let words = argument.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        let numbers = words.compactMap(Int.init)
        guard !words.isEmpty, numbers.count == words.count, numbers.allSatisfy(beatsRange.contains) else { return nil }
        return numbers
    }
    private static let sectionShortNames: [String: String] = ["sov": "verse", "soc": "chorus", "sob": "bridge", "sot": "tab", "sog": "grid"]
    private static let sectionEnds: Set<String> = ["eov", "eoc", "eob", "eot", "eog"]

    /// Splits "A[G]mazing [G7]grace" into segments, each with the chord that sits above its text.
    public static func parseLine(_ line: String) -> [ChartSegmentModel] {
        var segments: [ChartSegmentModel] = []
        var chord: String?
        var text = ""
        var buffer = ""
        var inChord = false
        for ch in line {
            if ch == "[" && !inChord {
                if chord != nil || !text.isEmpty { segments.append(ChartSegmentModel(chord: chord, text: text)) }
                text = ""
                buffer = ""
                inChord = true
            } else if ch == "]" && inChord {
                chord = buffer
                inChord = false
            } else if inChord {
                buffer.append(ch)
            } else {
                text.append(ch)
            }
        }
        if inChord { text += "[" + buffer }
        if chord != nil || !text.isEmpty || segments.isEmpty { segments.append(ChartSegmentModel(chord: chord, text: text)) }
        return segments
    }

    public static func parse(_ text: String) -> ChordProSong { parseWithSources(text).song }

    /// A directive line's lower-case name and its argument, `{key: G}` as ("key", "G"); nil for a line that is not a directive.
    public static func directive(_ raw: String) -> (name: String, arg: String?)? {
        let line = raw.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("{"), line.hasSuffix("}") else { return nil }
        let split = line.dropFirst().dropLast().split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = split[0].trimmingCharacters(in: .whitespaces).lowercased()
        guard split.count > 1 else { return (name, nil) }
        let arg = split[1].trimmingCharacters(in: .whitespaces)
        // `{meta: artist Jane Writer}` is ChordPro's long way to write `{artist: Jane Writer}`.
        if name == "meta", let space = arg.firstIndex(of: " "), metaDirectives[arg[..<space].lowercased()] != nil {
            return (arg[..<space].lowercased(), arg[space...].trimmingCharacters(in: .whitespaces))
        }
        return (name, arg)
    }

    /// The tags of a chart, read from its `{tag: ...}` lines alone: the Library reads every song's tags on every draw, and parsing whole charts
    /// for that would be slow.
    public static func tags(in text: String) -> [String] {
        var tags: [String] = []
        for raw in lines(naming: [Array(SongTags.directive.utf8)], in: text) {
            if let d = directive(raw), d.name == SongTags.directive, let arg = d.arg { tags = SongTags.adding(arg, to: tags) }
        }
        return tags
    }

    /// The song, and for each chart line the line of `text` it was read from (`sources[section][line]`), so an edit made on the
    /// chart can change that one line of the file and leave every other line as it was typed (PLS-112).
    static func parseWithSources(_ text: String) -> (song: ChordProSong, sources: [[Int]]) {
        var song = ChordProSong()
        var sources: [[Int]] = []
        var current: ChartSectionModel?
        var currentSources: [Int] = []
        var explicit = false
        /// Comments that stand between two sections. A section of their own would renumber the ones after it, which ink and marks count, so they go
        /// to the next section's start.
        var between: String?

        func joined(_ note: String?, _ next: String?) -> String? { note.map { note in next.map { "\(note) · \($0)" } ?? note } ?? next }
        func close() {
            if var s = current {
                if !s.lines.isEmpty || s.label != nil {
                    s.note = joined(between, s.note)
                    between = nil
                    song.sections.append(s)
                    sources.append(currentSources)
                } else {
                    between = joined(between, s.note)
                }
            }
            current = nil
            currentSources = []
            explicit = false
        }
        func open(_ label: String?) {
            close()
            current = ChartSectionModel(label: label)
            explicit = true
        }
        func attachNote(_ note: String) {
            if current == nil { current = ChartSectionModel() }
            if let last = current!.lines.indices.last {
                current!.lines[last].note = joined(current!.lines[last].note, note)
            } else {
                current!.note = joined(current!.note, note)
            }
        }

        for (index, raw) in rawLines(text).lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !explicit { close() }
                continue
            }
            if line.hasPrefix("#") { continue }
            if let found = directive(line) {
                let name = found.name
                let arg = found.arg
                if let key = metaDirectives[name] {
                    if let arg { take(arg, for: key, into: &song.meta) }
                    continue
                }
                if name == singerKeyDirective {
                    // A later line for the same person replaces the earlier one, so each singer has one key.
                    if let sung = arg.flatMap(SingerKey.init(directive:)) {
                        song.singerKeys.removeAll { $0.isFor(sung.name) }
                        song.singerKeys.append(sung)
                    }
                    continue
                }
                if name == orderDirective {
                    let names = orderNames(arg ?? "")
                    song.order = names.isEmpty ? nil : names
                    continue
                }
                if name == beatsDirective {
                    // The beats go to the line just above; the line keeps them only while they are one per chord.
                    if let beats = parseBeats(arg), var last = current?.lines.last, last.timedChordCount == beats.count {
                        last.beats = beats
                        current!.lines[current!.lines.count - 1] = last
                    }
                    continue
                }
                if name == SongTags.directive {
                    if let arg { song.tags = SongTags.adding(arg, to: song.tags) }
                    continue
                }
                if name == "comment" || name == "c" || name == "ci" || name == "cb" || name == "comment_italic" || name == "comment_box" {
                    if let arg { attachNote(arg) }
                    continue
                }
                if name == "chorus" {
                    close()
                    song.sections.append(ChartSectionModel(note: between, repeatOf: arg ?? "Chorus"))
                    between = nil
                    sources.append([])
                    continue
                }
                if let kind = sectionShortNames[name] {
                    open(arg ?? kind.capitalized)
                    continue
                }
                if name.hasPrefix("start_of_") {
                    open(arg ?? String(name.dropFirst(9)).capitalized)
                    continue
                }
                if sectionEnds.contains(name) || name.hasPrefix("end_of_") {
                    close()
                    continue
                }
                continue  // unknown directives are ignored
            }
            if current == nil { current = ChartSectionModel() }
            current!.lines.append(ChartLineModel(line))
            currentSources.append(index)
        }
        close()
        // Comments after the last section stay with the last words of the song, or with the repeat it ends on.
        if let s = song.sections.indices.last, let between {
            if let l = song.sections[s].lines.indices.last {
                song.sections[s].lines[l].note = joined(song.sections[s].lines[l].note, between)
            } else {
                song.sections[s].note = joined(song.sections[s].note, between)
            }
        }
        return (song, sources)
    }

    /// `text` with the chart line at `section`, `line` written as `newLine` and nothing else changed: the directives, comments, blank lines
    /// and the other lines stay as typed, keeping their line endings as they were.
    public static func replacingLine(in text: String, section: Int, line: Int, with newLine: ChartLineModel) -> String {
        let (_, sources) = parseWithSources(text)
        guard sources.indices.contains(section), sources[section].indices.contains(line) else { return text }
        let (lines, separators) = rawLines(text)
        var raws = lines
        let index = sources[section][line]
        guard raws.indices.contains(index) else { return text }
        let indent = raws[index].prefix { $0.isWhitespace }
        raws[index] = indent + newLine.chordPro
        return joining(raws, separators)
    }

    /// The lines of `text` and the line break after each, a "\r\n" counted as one break, so a chart written on any system reads the same
    /// and is written back with its own breaks.
    static func rawLines(_ text: String) -> (lines: [String], separators: [String]) {
        var lines: [String] = []
        var separators: [String] = []
        var current = ""
        for ch in text {
            if ch.isNewline {
                lines.append(current)
                separators.append(String(ch))
                current = ""
            } else {
                current.append(ch)
            }
        }
        lines.append(current)
        return (lines, separators)
    }

    static func joining(_ lines: [String], _ separators: [String]) -> String {
        var out = ""
        for (i, line) in lines.enumerated() {
            out += line
            if i < separators.count { out += separators[i] }
        }
        return out
    }

    /// `text` with the beats of the chart line at `section`, `line` set, replaced or (nil) taken away, and nothing else changed. The `{x_beats}` line
    /// stands right after its chart line, before any comment.
    public static func settingBeats(in text: String, section: Int, line: Int, to beats: [Int]?) -> String {
        let (_, sources) = parseWithSources(text)
        guard sources.indices.contains(section), sources[section].indices.contains(line) else { return text }
        var (raws, separators) = rawLines(text)
        let at = sources[section][line]
        guard raws.indices.contains(at) else { return text }
        // The line's own `{x_beats}` is among the directive lines that follow it, up to the next chart line.
        var existing: Int?
        var next = at + 1
        let notes: Set<String> = ["comment", "c", "ci", "cb", "comment_italic", "comment_box", beatsDirective]
        while raws.indices.contains(next), let found = directive(raws[next]), notes.contains(found.name) {
            if found.name == beatsDirective { existing = next }
            next += 1
        }
        let new = beats.map { "{\(beatsDirective): \($0.map(String.init).joined(separator: " "))}" }
        switch (existing, new) {
        case (let i?, let new?): raws[i] = new
        case (let i?, nil):
            raws.remove(at: i)
            separators.remove(at: i - 1)
        case (nil, let new?):
            raws.insert(new, at: at + 1)
            separators.insert(separators.indices.contains(at) ? separators[at] : separators.last ?? "\n", at: at)
        case (nil, nil): return text
        }
        return joining(raws, separators)
    }

    /// `text` with the song's play order set, replaced or (nil) taken away, and nothing else changed: a new line stands after the header directives
    /// at the top (title, key, tempo).
    public static func settingOrder(in text: String, to order: [String]?) -> String {
        var (raws, separators) = rawLines(text)
        let isOrder = { (raw: String) in directive(raw)?.name == orderDirective }
        let line = order.map { "{\(orderDirective): \($0.joined(separator: "; "))}" }
        let kept = line == nil ? nil : raws.firstIndex(where: isOrder)
        if let kept, let line { raws[kept] = line }
        // Every other order line goes, since the last one is the one read; each takes its own line end, or the one before it when it ends the text.
        while let at = raws.indices.first(where: { $0 != kept && isOrder(raws[$0]) }) {
            raws.remove(at: at)
            if separators.indices.contains(at) { separators.remove(at: at) } else if at > 0 { separators.remove(at: at - 1) }
        }
        guard let new = line, kept == nil else { return joining(raws, separators) }
        // After the leading directives, so a title stays the first line.
        var at = 0
        while raws.indices.contains(at), let found = directive(raws[at]),
            metaDirectives[found.name] != nil || found.name == singerKeyDirective || found.name == SongTags.directive
        { at += 1 }
        raws.insert(new, at: at)
        separators.insert(separators.indices.contains(at) ? separators[at] : separators.last ?? "\n", at: min(at, separators.count))
        return joining(raws, separators)
    }

    /// Writes a song back out as ChordPro, with notes as comments.
    public static func write(_ song: ChordProSong) -> String {
        var out: [String] = []
        for key in headerNames {
            if let v = song.meta[key] { out.append("{\(key): \(v)}") }
        }
        out += song.singerKeys.map(\.directive)
        out += song.tags.map { "{\(SongTags.directive): \($0)}" }
        if let order = song.order { out.append("{\(orderDirective): \(order.joined(separator: "; "))}") }
        if !out.isEmpty { out.append("") }
        for section in song.sections {
            if let again = section.repeatOf {
                if let note = section.note { out.append("{comment: \(note)}") }
                out.append("{chorus: \(again)}")
                out.append("")
                continue
            }
            let lower = section.label?.lowercased() ?? ""
            let kind = lower.hasPrefix("chorus") ? "chorus" : lower.hasPrefix("bridge") ? "bridge" : "verse"
            // A section without a name stands between blank lines alone: `{start_of_verse}` would read back as one named Verse.
            if let label = section.label { out.append("{start_of_\(kind): \(label)}") }
            if let note = section.note { out.append("{comment: \(note)}") }
            for line in section.lines {
                out.append(line.chordPro)
                if let beats = line.beats { out.append("{\(beatsDirective): \(beats.map(String.init).joined(separator: " "))}") }
                if let note = line.note { out.append("{comment: \(note)}") }
            }
            if section.label != nil { out.append("{end_of_\(kind)}") }
            out.append("")
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    /// The same song with every chord moved; the written chords are rewritten in ASCII ChordPro spelling.
    public static func transposed(_ song: ChordProSong, by t: Transposition) -> ChordProSong {
        var copy = song
        copy.sections = song.sections.map { transposed($0, by: t) }
        if let key = song.meta["key"], let (note, rest) = Note.parse(key) { copy.meta["key"] = t.apply(note).simplified.name(ascii: true) + rest }
        return copy
    }

    public static func transposed(_ section: ChartSectionModel, by t: Transposition) -> ChartSectionModel {
        var copy = section
        copy.lines = section.lines.map { line in
            var l = line
            l.segments = line.segments.map { seg in
                var s = seg
                if let c = seg.chord { s.chord = transposed(chord: c, by: t) }
                return s
            }
            return l
        }
        return copy
    }

    /// One written chord moved, in ASCII ChordPro spelling; text that is not a chord ("N.C.") stays as it is.
    public static func transposed(chord: String, by t: Transposition) -> String {
        Chord.moved(chord, by: t, ascii: true)
    }

    /// `text` with each bracketed chord under the name charts print, "D#/G" for "D#/F##", and nothing else changed.
    public static func plainlyNamed(_ text: String) -> String {
        let (lines, separators) = rawLines(text)
        let named = lines.map { line -> String in
            guard directive(line) == nil else { return line }
            var model = ChartLineModel(line)
            for i in model.segments.indices { model.segments[i].chord = model.segments[i].chord.map { transposed(chord: $0, by: .identity) } }
            return model.chordPro
        }
        return joining(named, separators)
    }
}

// MARK: Bar rows

/// A chart line written as bars, "| C / / / | Dsus / D / |", read as chords on their beats. Imported sheets store one per line, and
/// charts stored before the reader understood bars hold the "/" and "|" as chords of their own; both read the same here.
public struct BarRow: Hashable, Sendable {
    /// One bar per entry, one slot per beat: the chord struck there, nil where the chord before it holds.
    public var bars: [[String?]]
    /// What the sheet printed beside the bars, such as "x2".
    public var extra: String?

    public static func isBarMark(_ token: String) -> Bool { !token.isEmpty && token.contains("|") && token.allSatisfy { "|:".contains($0) } }
    static func isHold(_ token: String) -> Bool { !token.isEmpty && token.allSatisfy { "/-.%–".contains($0) } }
    private static func isCount(_ token: String) -> Bool { token.range(of: #"^\(?[xX]?\d+[xX]?\)?$"#, options: .regularExpression) != nil }

    /// The bars of `line`, or nil when it is not a bar row: it needs a bar line or a held beat, and nothing printed among them but a count.
    /// A row with no bar lines is cut every `beatsPerBar` beats, except a row held only with dashes ("B – Ema9 –"), which is one box a bar: a chord
    /// or a dash each fills a bar. The slash ("C / / /") still holds one beat.
    public init?(_ line: ChartLineModel, beatsPerBar: Int) {
        enum Token {
            case chord(String)
            case hold, dash, bar
        }
        var tokens: [Token] = []
        var extras: [String] = []
        func hold(_ token: String) -> Token { token.allSatisfy { "-–".contains($0) } ? .dash : .hold }
        for seg in line.segments {
            if let chord = seg.chord {
                if Self.isBarMark(chord) { tokens.append(.bar) } else if Self.isHold(chord) { tokens.append(hold(chord)) } else { tokens.append(.chord(chord)) }
            }
            for word in seg.text.split(whereSeparator: \.isWhitespace).map(String.init) {
                if Self.isBarMark(word) {
                    tokens.append(.bar)
                } else if Self.isHold(word) {
                    tokens.append(hold(word))
                } else if Self.isCount(word) {
                    extras.append(word)
                } else {
                    return nil
                }
            }
        }
        let hasBar = tokens.contains { if case .bar = $0 { true } else { false } }
        let hasHold = tokens.contains {
            switch $0 {
            case .hold, .dash: true
            default: false
            }
        }
        let hasSlash = tokens.contains { if case .hold = $0 { true } else { false } }
        let boxABar = !hasBar && !hasSlash
        let bar = max(beatsPerBar, 1)
        let hasChord = tokens.contains { if case .chord = $0 { true } else { false } }
        guard hasBar || hasHold, hasChord || hasBar else { return nil }
        var bars: [[String?]] = []
        var current: [String?] = []
        func close() {
            if !current.isEmpty {
                bars.append(current)
                current = []
            }
        }
        for token in tokens {
            switch token {
            case .bar: close()
            case .chord(let c): current.append(c)
            case .hold: current.append(nil)
            case .dash: current.append(nil)
            }
            if boxABar {
                current += Array(repeating: nil, count: bar - 1)
                close()
            } else if !hasBar, current.count == bar {
                close()
            }
        }
        close()
        guard !bars.isEmpty else { return nil }
        self.bars = bars
        self.extra = extras.isEmpty ? nil : extras.joined(separator: " ")
    }

    /// What one bar shows: nothing but a dash when every beat holds, the chord alone when it is struck on the first beat and held, and
    /// otherwise a cell for each beat with a dash where the chord holds.
    public static func cells(of bar: [String?]) -> [String?] {
        if bar.allSatisfy({ $0 == nil }) { return [nil] }
        if bar.first! != nil, bar.dropFirst().allSatisfy({ $0 == nil }) { return [bar[0]] }
        return bar
    }
}
