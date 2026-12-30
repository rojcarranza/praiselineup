import Foundation

/// Chords-above-words text, as copied from any chord sheet, turned into ChordPro (PRD 6.1 J, piece 2).
///
///     Verse 1
///     G         G7        C      G
///     Amazing grace, how sweet the sound
///
/// A line of chord names alone sits over the lyric line below it, each chord at its column. A label such as "Verse 1" or
/// "Chorus" opens a section. A chord line with no lyric under it, like an intro, stays a chord line.
public enum ChordsAboveWords: Sendable {
    public struct Result: Equatable, Sendable {
        public var chordPro: String
        /// Lines that look like chords but have a word the app could not read as one; they are kept as plain text.
        public var unreadable: [String]
        /// How the converter read each line it did not leave as words: chord lines it laid over the words below, lines already in ChordPro with
        /// bracket chords, and labels it turned into sections. The song editor's status and Beats per chord read these, so no second pass
        /// sorts the lines differently from the one that makes the chart.
        public var chordLines = 0
        public var bracketLines = 0
        public var labelLines = 0

        public init(chordPro: String, unreadable: [String], chordLines: Int = 0, bracketLines: Int = 0, labelLines: Int = 0) {
            self.chordPro = chordPro
            self.unreadable = unreadable
            self.chordLines = chordLines
            self.bracketLines = bracketLines
            self.labelLines = labelLines
        }
    }

    private static let chordPattern = try! NSRegularExpression(
        pattern: #"^[A-G][#b♯♭]?(maj|min|dim|aug|sus|add|m|M|\+|°|ø|-|\d|\(|\)|#|b)*(/[A-G][#b♯♭]?)?$"#)
    private static let labelPattern = try! NSRegularExpression(
        pattern:
            #"^\[?\s*(verse|chorus|pre[- ]?chorus|bridge|intro|outro|tag|interlude|instrumental|refrain|ending|turnaround|vamp|coda)\s*\d*\s*\]?\s*:?\s*$"#,
        options: .caseInsensitive)

    public static func isChord(_ token: String) -> Bool {
        var t = Substring(token)
        if t.hasPrefix("("), t.hasSuffix(")"), t.count > 2 { t = t.dropFirst().dropLast() }  // SongSelect's optional chord, "(D/F#)"
        let s = String(t)
        if chordPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil || s == "N.C." || Chord.bassOnly(s) != nil { return true }
        guard s.first?.isUppercase == true, let chord = Chord.parse(s) else { return false }
        return ChordQuality.read(chord.quality) != nil
    }

    public static func isLabel(_ line: String) -> Bool {
        labelPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
    }

    /// A line of nothing but chord names.
    public static func isChordLine(_ line: String) -> Bool {
        let words = line.split(separator: " ").map(String.init).filter { $0 != "|" }
        return !words.isEmpty && words.allSatisfy(isChord)
    }

    /// Words with the column each starts at.
    private static func tokens(_ line: String) -> [(text: String, column: Int)] {
        var out: [(String, Int)] = []
        var word = ""
        var start = 0
        for (i, ch) in line.enumerated() {
            if ch == " " {
                if !word.isEmpty {
                    out.append((word, start))
                    word = ""
                }
            } else {
                if word.isEmpty { start = i }
                word.append(ch)
            }
        }
        if !word.isEmpty { out.append((word, start)) }
        return out
    }

    private enum Kind {
        case blank
        case label
        case chords([(text: String, column: Int)])
        /// A row of bars with held beats, "| C / / / | Dsus / D / |", which stands on its own line with its bars.
        case bars(String)
        case lyrics
    }

    private static func classify(_ line: String, unreadable: inout [String]) -> Kind {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .blank }
        if isLabel(trimmed) { return .label }
        let words = tokens(line).filter { $0.text != "|" }
        let chords = words.filter { isChord($0.text) }
        let others = tokens(line).map(\.text).filter { !isChord($0) }
        if !chords.isEmpty, others.contains(where: BarRow.isBarMark), others.contains("/"), others.allSatisfy({ BarRow.isBarMark($0) || BarRow.isHold($0) }) {
            return .bars(tokens(line).map { isChord($0.text) ? "[\($0.text)]" : $0.text }.joined(separator: " "))
        }
        if !words.isEmpty, chords.count == words.count { return .chords(tokens(line).filter { $0.text != "|" }) }
        if chords.count >= 2, Double(chords.count) / Double(words.count) >= 0.6 { unreadable.append(trimmed) }
        return .lyrics
    }

    public static func convert(_ text: String) -> Result {
        let lines = text.replacingOccurrences(of: "\t", with: "    ").components(separatedBy: .newlines).map { $0.replacingOccurrences(of: "\r", with: "") }
        var out: [String] = []
        var unreadable: [String] = []
        var counts = (chord: 0, bracket: 0, label: 0)
        var open: String?  // the kind of the section being written, so it can be closed
        func close() {
            if let kind = open {
                out.append("{end_of_\(kind)}")
                open = nil
            }
        }

        var i = 0
        while i < lines.count {
            let line = lines[i]
            i += 1
            // ChordPro already: directives and [G]chords pass through untouched.
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("{") || !isLabel(trimmed) && ChordPro.parseLine(trimmed).contains(where: { $0.chord != nil }) {
                out.append(trimmed)
                if !trimmed.hasPrefix("{") { counts.bracket += 1 }
                continue
            }
            switch classify(line, unreadable: &unreadable) {
            case .blank:
                out.append("")
            case .label:
                counts.label += 1
                close()
                let name = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "[]: ")).capitalized
                let lower = name.lowercased()
                let kind = lower.contains("chorus") ? "chorus" : lower.contains("bridge") ? "bridge" : "verse"
                out.append("{start_of_\(kind): \(name)}")
                open = kind
            case .chords(let chords):
                counts.chord += 1
                var lyric: String?
                if i < lines.count {
                    var ignore: [String] = []
                    if case .lyrics = classify(lines[i], unreadable: &ignore), !lines[i].contains(where: { $0 == "[" }) {
                        lyric = lines[i]
                        i += 1
                    }
                }
                out.append(place(chords, over: lyric))
            case .bars(let row):
                counts.chord += 1
                out.append(row)
            case .lyrics:
                out.append(trimmed)
            }
        }
        close()
        return Result(
            chordPro: out.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n", unreadable: unreadable,
            chordLines: counts.chord, bracketLines: counts.bracket, labelLines: counts.label)
    }

    /// "G     C" over "Amazing grace" is "[G]Amazing [C]grace": each chord goes in at its column, and past the end of the words it goes on after spaces.
    private static func place(_ chords: [(text: String, column: Int)], over lyric: String?) -> String {
        guard var words = lyric.map({ Array($0) }) else {
            return chords.map { "[\($0.text)]" }.joined(separator: " ")
        }
        var result = ""
        var cursor = 0
        for chord in chords {
            let at = chord.column
            if at > words.count { words += Array(repeating: " ", count: at - words.count) }
            result += String(words[cursor..<at]) + "[\(chord.text)]"
            cursor = at
        }
        result += String(words[cursor...])
        return result
    }
}
