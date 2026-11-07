import Foundation

// ChordPro is the single source of truth for a song (tech spec principle 2). These types are the parsed chart.

struct ChartSegmentModel: Hashable {
    /// The chord as written in the file ("G7"), nil for text before the first chord.
    var chord: String?
    var text: String
}

struct ChartLineModel: Hashable {
    var segments: [ChartSegmentModel]
    /// A `{comment}` after the line: "softly here".
    var note: String?

    var hasChords: Bool { segments.contains { $0.chord != nil } }
    var lyrics: String { segments.map(\.text).joined() }
    /// Back to ChordPro text: "A[G]mazing [G7]grace".
    var chordPro: String { segments.map { ($0.chord.map { "[\($0)]" } ?? "") + $0.text }.joined() }

    init(segments: [ChartSegmentModel], note: String? = nil) { self.segments = segments; self.note = note }
    init(_ text: String, note: String? = nil) { self.init(segments: ChordPro.parseLine(text), note: note) }

    /// The line cut where it may wrap: "[G]Lord God Al[D]mighty!" is "Lord ", "God ", "Al" and "mighty!", with G over the first and
    /// D over the last. Without chords (lyrics only) a chord mark still cuts its word, but a piece with nothing to draw is left out.
    func pieces(showingChords: Bool) -> [ChartLinePiece] {
        var pieces: [ChartLinePiece] = []
        for (index, segment) in segments.enumerated() {
            var chord = showingChords ? segment.chord : nil
            for word in Self.words(of: segment.text) where chord != nil || !word.isEmpty {
                let afterSpace = pieces.last.map { $0.text.last?.isWhitespace == true } ?? true
                pieces.append(ChartLinePiece(chord: chord, text: word, startsWord: afterSpace || word.first?.isWhitespace == true, segment: index))
                chord = nil
            }
        }
        return pieces
    }

    /// "Lord God Al" as "Lord ", "God " and "Al": spaces stay with the word before them. An empty text is one empty word, for a chord to sit over.
    private static func words(of text: String) -> [String] {
        var words: [String] = []
        var word = ""
        for ch in text {
            if !ch.isWhitespace, word.last?.isWhitespace == true, word.contains(where: { !$0.isWhitespace }) { words.append(word); word = "" }
            word.append(ch)
        }
        words.append(word)
        return words
    }
}

/// A part of a chart line: one word with the spaces after it, or the part of a word up to a chord mark inside it.
struct ChartLinePiece: Hashable {
    /// The chord over the piece's start, as written; only the first piece of a segment has one.
    var chord: String?
    var text: String
    /// False inside a word: the piece stays on the row of the piece before it while the word fits a row.
    var startsWord: Bool
    /// The segment of the line this piece is cut from, which ink on the chart attaches to.
    var segment = 0
}

struct ChartSectionModel: Hashable {
    var label: String?
    /// A `{comment}` right after the section starts: "build".
    var note: String?
    var lines: [ChartLineModel] = []
    /// Set for a `{chorus: Verse 1}` reference, shown as "Verse 1 again" instead of lines.
    var repeatOf: String?
    /// Where this section stands in the song's chart, and how many of that section's lines come before the ones here (a section the fit
    /// split over two columns): ink on the chart attaches to the line it was drawn by, whatever column or page the line is in.
    var origin = 0
    var lineOffset = 0

    /// A repeat's label without its count: "Chorus 1 (2x)" is a repeat of "Chorus 1".
    var repeatTarget: String? { repeatOf.map(Self.withoutCount) }
    /// "Chorus 1 (2x)" as "Chorus 1".
    static func withoutCount(_ label: String) -> String { label.replacingOccurrences(of: #"\s*\(\d+x\)\s*$"#, with: "", options: .regularExpression) }
    /// How many times a repeat is played, from "(2x)" after its label.
    var repeatCount: Int? {
        guard let again = repeatOf, let match = again.range(of: #"\((\d+)x\)\s*$"#, options: .regularExpression) else { return nil }
        return Int(again[match].filter(\.isNumber))
    }

    /// Every chord as written, in order of first appearance.
    var chords: [String] {
        var seen: [String] = []
        for c in lines.flatMap({ $0.segments.compactMap(\.chord) }) where !seen.contains(c) { seen.append(c) }
        return seen
    }
}

extension Array where Element == ChartSectionModel {
    /// A labelled section whose lines repeat an earlier section of the same label is shown once: later ones become "Chorus again", which
    /// saves a guitarist a page turn in stage mode.
    var collapsingRepeats: [ChartSectionModel] {
        var seen: [String: [ChartLineModel]] = [:]
        return map { section in
            guard let label = section.label, section.repeatOf == nil, !section.lines.isEmpty else { return section }
            if seen[label] == section.lines { return ChartSectionModel(repeatOf: label) }
            if seen[label] == nil { seen[label] = section.lines }
            return section
        }
    }
}

struct ChordProSong: Hashable {
    var meta: [String: String] = [:]
    var sections: [ChartSectionModel] = []

    var title: String? { meta["title"] }
    var key: String? { meta["key"] }
    var chords: [String] {
        var seen: [String] = []
        for c in sections.flatMap(\.chords) where !seen.contains(c) { seen.append(c) }
        return seen
    }
}

enum ChordPro {
    static let metaDirectives: [String: String] = [
        "title": "title", "t": "title", "subtitle": "subtitle", "st": "subtitle", "artist": "artist", "composer": "composer",
        "lyricist": "lyricist", "copyright": "copyright", "ccli": "ccli", "key": "key", "tempo": "tempo", "time": "time",
    ]
    private static let sectionShortNames: [String: String] = ["sov": "verse", "soc": "chorus", "sob": "bridge", "sot": "tab", "sog": "grid"]
    private static let sectionEnds: Set<String> = ["eov", "eoc", "eob", "eot", "eog"]

    /// Splits "A[G]mazing [G7]grace" into segments, each with the chord that sits above its text.
    static func parseLine(_ line: String) -> [ChartSegmentModel] {
        var segments: [ChartSegmentModel] = []
        var chord: String?
        var text = ""
        var buffer = ""
        var inChord = false
        for ch in line {
            if ch == "[" && !inChord {
                if chord != nil || !text.isEmpty { segments.append(ChartSegmentModel(chord: chord, text: text)) }
                text = ""; buffer = ""; inChord = true
            } else if ch == "]" && inChord {
                chord = buffer; inChord = false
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

    static func parse(_ text: String) -> ChordProSong {
        var song = ChordProSong()
        var current: ChartSectionModel?
        var explicit = false

        func close() {
            if let s = current, !s.lines.isEmpty || s.repeatOf != nil || s.label != nil { song.sections.append(s) }
            current = nil; explicit = false
        }
        func open(_ label: String?) { close(); current = ChartSectionModel(label: label); explicit = true }
        func attachNote(_ note: String) {
            if current == nil { current = ChartSectionModel() }
            if current!.lines.isEmpty { current!.note = note } else { current!.lines[current!.lines.count - 1].note = note }
        }

        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { if !explicit { close() }; continue }
            if line.hasPrefix("#") { continue }
            if line.hasPrefix("{"), line.hasSuffix("}") {
                let body = line.dropFirst().dropLast()
                let split = body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                let name = split[0].trimmingCharacters(in: .whitespaces).lowercased()
                let arg = split.count > 1 ? split[1].trimmingCharacters(in: .whitespaces) : nil
                if let key = metaDirectives[name] { if let arg { song.meta[key] = arg }; continue }
                if name == "comment" || name == "c" || name == "ci" || name == "cb" || name == "comment_italic" || name == "comment_box" {
                    if let arg { attachNote(arg) }; continue
                }
                if name == "chorus" { close(); song.sections.append(ChartSectionModel(repeatOf: arg ?? "Chorus")); continue }
                if let kind = sectionShortNames[name] { open(arg ?? kind.capitalized); continue }
                if name.hasPrefix("start_of_") { open(arg ?? String(name.dropFirst(9)).capitalized); continue }
                if sectionEnds.contains(name) || name.hasPrefix("end_of_") { close(); continue }
                continue // unknown directives are ignored
            }
            if current == nil { current = ChartSectionModel() }
            current!.lines.append(ChartLineModel(line))
        }
        close()
        return song
    }

    /// Writes a song back out as ChordPro, with notes as comments.
    static func write(_ song: ChordProSong) -> String {
        var out: [String] = []
        for key in ["title", "subtitle", "artist", "composer", "lyricist", "copyright", "ccli", "key", "tempo", "time"] {
            if let v = song.meta[key] { out.append("{\(key): \(v)}") }
        }
        if !out.isEmpty { out.append("") }
        for section in song.sections {
            if let again = section.repeatOf { out.append("{chorus: \(again)}"); out.append(""); continue }
            let lower = section.label?.lowercased() ?? ""
            let kind = lower.hasPrefix("chorus") ? "chorus" : lower.hasPrefix("bridge") ? "bridge" : "verse"
            out.append(section.label.map { "{start_of_\(kind): \($0)}" } ?? "{start_of_\(kind)}")
            if let note = section.note { out.append("{comment: \(note)}") }
            for line in section.lines {
                out.append(line.chordPro)
                if let note = line.note { out.append("{comment: \(note)}") }
            }
            out.append("{end_of_\(kind)}")
            out.append("")
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    /// The same song with every chord moved; the written chords are rewritten in ASCII ChordPro spelling.
    static func transposed(_ song: ChordProSong, by t: Transposition) -> ChordProSong {
        var copy = song
        copy.sections = song.sections.map { transposed($0, by: t) }
        if let key = song.meta["key"], let (note, rest) = Note.parse(key) { copy.meta["key"] = t.apply(note).name(ascii: true) + rest }
        return copy
    }

    static func transposed(_ section: ChartSectionModel, by t: Transposition) -> ChartSectionModel {
        var copy = section
        copy.lines = section.lines.map { line in
            var l = line
            l.segments = line.segments.map { seg in
                var s = seg
                if let c = seg.chord, let bass = Chord.bassOnly(c) { s.chord = "/" + t.apply(bass).name(ascii: true) }
                else if let c = seg.chord, let chord = Chord.parse(c) { s.chord = chord.transposed(t).name(ascii: true) }
                return s
            }
            return l
        }
        return copy
    }
}

// MARK: Bar rows

/// A chart line written as bars, "| C / / / | Dsus / D / |", read as chords on their beats. Imported sheets store one per line, and
/// charts stored before the reader understood bars hold the "/" and "|" as chords of their own; both read the same here.
struct BarRow: Hashable {
    /// One bar per entry, one slot per beat: the chord struck there, nil where the chord before it holds.
    var bars: [[String?]]
    /// What the sheet printed beside the bars, such as "x2".
    var extra: String?

    static func isBarMark(_ token: String) -> Bool { !token.isEmpty && token.contains("|") && token.allSatisfy { "|:".contains($0) } }
    static func isHold(_ token: String) -> Bool { !token.isEmpty && token.allSatisfy { "/-.%–".contains($0) } }
    private static func isCount(_ token: String) -> Bool { token.range(of: #"^\(?[xX]?\d+[xX]?\)?$"#, options: .regularExpression) != nil }

    /// The bars of `line`, or nil when it is not a bar row: it needs a bar line or a held beat, and nothing printed among them but a count.
    /// A row with no bar lines is cut every `beatsPerBar` beats.
    init?(_ line: ChartLineModel, beatsPerBar: Int) {
        enum Token { case chord(String), hold, bar }
        var tokens: [Token] = []
        var extras: [String] = []
        for seg in line.segments {
            if let chord = seg.chord {
                if Self.isBarMark(chord) { tokens.append(.bar) } else if Self.isHold(chord) { tokens.append(.hold) } else { tokens.append(.chord(chord)) }
            }
            for word in seg.text.split(whereSeparator: \.isWhitespace).map(String.init) {
                if Self.isBarMark(word) { tokens.append(.bar) } else if Self.isHold(word) { tokens.append(.hold) } else if Self.isCount(word) { extras.append(word) } else { return nil }
            }
        }
        let hasBar = tokens.contains { if case .bar = $0 { true } else { false } }
        let hasHold = tokens.contains { if case .hold = $0 { true } else { false } }
        let hasChord = tokens.contains { if case .chord = $0 { true } else { false } }
        guard hasBar || hasHold, hasChord || hasBar else { return nil }
        var bars: [[String?]] = [], current: [String?] = []
        func close() { if !current.isEmpty { bars.append(current); current = [] } }
        for token in tokens {
            switch token {
            case .bar: close()
            case .chord(let c): current.append(c)
            case .hold: current.append(nil)
            }
            if !hasBar, current.count == max(beatsPerBar, 1) { close() }
        }
        close()
        guard !bars.isEmpty else { return nil }
        self.bars = bars
        self.extra = extras.isEmpty ? nil : extras.joined(separator: " ")
    }

    /// What one bar shows: nothing but a dash when every beat holds, the chord alone when it is struck on the first beat and held, and
    /// otherwise a cell for each beat with a dash where the chord holds.
    static func cells(of bar: [String?]) -> [String?] {
        if bar.allSatisfy({ $0 == nil }) { return [nil] }
        if bar.first! != nil, bar.dropFirst().allSatisfy({ $0 == nil }) { return [bar[0]] }
        return bar
    }
}
