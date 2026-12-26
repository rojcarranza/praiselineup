import CoreGraphics
import Foundation

/// The marks of a chord row on a picture, as the chords they were written for. The text reader names a handwritten sharp, slash or G by
/// the letter it looks most like ("DIFH" for D/F#, "6" for G), so each rule here goes from what a chord can hold at that place, not from
/// the letters alone, and a mark with more than one possible reading stays as it was read.
extension PictureSheet {

    // MARK: One word

    /// One token that is no chord, as the chord or chords it was most likely meant to be; the token itself when no safe reading exists.
    /// Chords joined by dashes ("D-Em-D/F#") come apart with the dashes kept as tokens, and so do bar lines that touch a chord ("|Bm|G").
    static func repairedToken(_ token: String) -> [String] {
        let token = withLatinLetters(token)
        if let chord = spelled(token) { return [chord] }
        if let row = parted(token) { return row }
        return cut(token) ?? [token]
    }

    /// The chord one token stands for, or nil when it is none or could be more than one.
    private static func spelled(_ token: String) -> String? {
        // The same letter on both sides ("D/D") is no chord over a bass note but two bars, and a dash inside is a run of chords.
        if SongSelectPDF.isChord(token), !matches(token, #"^([A-G][#b]?)/\1$"#), !matches(token, #"-[A-G6]|^[DEAB]/[A-G]\*$"#) {
            // A capital M after a bare root is a handwritten minor: "DM" for "Dm". "CM7" stays a major seventh. "Fma" is an "Fmaj" whose j
            // ran into the margin.
            if matches(token, #"^[A-G][#b]?M$"#) { return String(token.dropLast()) + "m" }
            return matches(token, #"^[A-G][#b]?ma$"#) ? token + "j" : token
        }
        if token.hasPrefix("("), token.hasSuffix(")"), token.count > 3, let inside = spelled(String(token.dropFirst().dropLast())) { return "(\(inside))" }
        // A bracket right before the slash is a C written open: "(/E" and "(./E" for C/E.
        if matches(token, #"^\(\.?/[A-G][#b]?$"#), let slash = token.firstIndex(of: "/") { return "C" + token[slash...] }
        let bare = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,:·•"))
        if bare != token { return bare.isEmpty ? nil : spelled(bare) }
        for reading in [overItsThird(token), sharpened(token), slashed(token), raisedSeventh(token), suspended(token)] {
            if let reading, SongSelectPDF.isChord(reading) { return reading }
        }
        return nil
    }

    /// Letters of other alphabets and letters with accents that look like the Latin ones: the reader answers with them for handwriting.
    private static func withLatinLetters(_ token: String) -> String {
        let looks: [Character: Character] = [
            "А": "A", "В": "B", "С": "C", "Е": "E", "Є": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "Т": "T", "Х": "X",
            "в": "B", "м": "m", "т": "m", "‡": "F", "₴": "7", "×": "x", "–": "-", "—": "-", "¦": "|",
        ]
        guard token.contains(where: { !$0.isASCII }) else { return token }
        return String(token.folding(options: .diacriticInsensitive, locale: nil).map { looks[$0] ?? $0 })
    }

    /// What a handwritten sharp is read as.
    private static let sharp = ##"(?:#|H|h|\*|"|tt|Ht|#t|K|t)"##
    /// What a handwritten slash is read as. No chord name holds these, so between two note letters each can only be the slash.
    private static let slash = #"[/|Il1!\\\]P]"#

    /// A major chord over its third, the slash chord sheets use most: D/F#, E/G#, A/C#, B/D#. Each root has one such bass note, so a bass
    /// letter that is not clear and a mark after it can only be that note and its sharp.
    private static func overItsThird(_ token: String) -> String? {
        let bass: [(root: String, bass: String, looks: String)] = [
            ("D", "F#", "[FfPpTtE]"), ("E", "G#", "[G6]"), ("A", "C#", #"[CcLl(]"#), ("B", "D#", "[DQO]"),
        ]
        for (root, note, looks) in bass where token.hasPrefix(root) {
            // The letter of the bass note itself is also what its sharp looks like, "DIFF" for D/F#.
            let marks = "(?:\(sharp)|[FEG])t?"
            if matches(token, "^\(root)\(slash)\(looks)\(marks)$") || matches(token, "^\(root)\(looks)(?:#|H|h|\\*)$") { return "\(root)/\(note)" }
        }
        // Without a sharp the slash alone can go unread: C and E are never both major chords of one key.
        for pair in ["CE": "C/E", "LE": "C/E", "FA": "F/A", "GB": "G/B"] where token == pair.key { return pair.value }
        return nil
    }

    /// "CHm", "(tm" and "C*m" for C#m, "Gtm" for G#m, "IHm" and "Ettm" for F#m (no E#m is ever written), and "DH" for D#.
    private static func sharpened(_ token: String) -> String? {
        let token = token.replacingOccurrences(of: #"(?<=.)(?:rn|n)(?=7?$)"#, with: "m", options: .regularExpression)
        if matches(token, #"^[A-G][#b]?m7?$"#) { return token }
        // The two strokes of a handwritten A can part at the top: "fim" for Am.
        if matches(token, #"^f[i1l]m7?$"#) { return "Am" + (token.hasSuffix("7") ? "7" : "") }
        for (root, looks) in [("C", "[Cc(]"), ("G", "[G6]"), ("F", "[FfIE+]"), ("D", "D")] where matches(token, "^\(looks)\(sharp)m7?$") {
            return "\(root)#m" + (token.hasSuffix("7") ? "7" : "")
        }
        return matches(token, #"^[CDFG][H*]$"#) ? String(token.prefix(1)) + "#" : nil
    }

    /// A bar, I or l read for a slash ("A|C#", "AIC#"), a 6 read for a G beside one ("Em/6", "6/B"), and for a C an L, which has its foot,
    /// or an r, which has its head ("FIr").
    private static func slashed(_ token: String) -> String? {
        var out = token.replacingOccurrences(of: #"(?<=[A-G0-9#bm])[|Il1!\\\]P](?=[A-G6r])"#, with: "/", options: .regularExpression)
        out = out.replacingOccurrences(of: #"/6$"#, with: "/G", options: .regularExpression)
        out = out.replacingOccurrences(of: #"/r$"#, with: "/C", options: .regularExpression)
        out = out.replacingOccurrences(of: #"^6(?=/|$)"#, with: "G", options: .regularExpression)
        out = out.replacingOccurrences(of: #"^L(?=/|$)"#, with: "C", options: .regularExpression)
        return out != token && !matches(out, #"^([A-G][#b]?)/\1$"#) ? out : nil
    }

    /// The small raised 7 after a chord ("Em⁷") is read as a mark no chord name holds: a quote mark, a question mark, a Z or a t.
    private static func raisedSeventh(_ token: String) -> String? {
        guard matches(token, #"^[A-G][#b]?(?:m['"?>Zt≥]|[?>Z≥])$"#) else { return nil }
        return String(token.dropLast()) + "7"
    }

    /// "DSus" and "DSuS" for Dsus.
    private static func suspended(_ token: String) -> String? {
        let out = token.replacingOccurrences(of: #"(?<=[A-G0-9#b])(?i:sus)"#, with: "sus", options: .regularExpression)
        return out != token ? out : nil
    }

    /// The chords, dashes and bar lines of a token that holds several, or nil when any piece is none of them.
    private static func parted(_ token: String) -> [String]? {
        guard token.contains(where: { "-|/".contains($0) }), token.count > 1 else { return nil }
        // A bracket that opens or closes beside the run, "(for repeat: G/B-A/C#)", or a bar line that bends and is read as one.
        if token.contains("(") != token.contains(")") { return parted(token.filter { !"()".contains($0) }) }
        // "D/D" and "D|D": the same chord on both sides of a bar line.
        if let same = token.range(of: #"^([A-G][#b]?m?)[/|Il]\1$"#, options: .regularExpression) {
            let chord = String(token[same].prefix(token.count / 2))
            return [chord, "|", chord]
        }
        var pieces: [String] = []
        var chord = ""
        func close() -> Bool {
            defer { chord = "" }
            guard !chord.isEmpty else { return true }
            guard let read = spelled(chord) ?? (chord == "6" ? "G" : isCount(chord) ? chord : nil) else { return false }
            pieces.append(read)
            return true
        }
        for char in token {
            if char == "-" || char == "|" {
                guard close() else { return nil }
                if char == "|", pieces.last?.allSatisfy({ $0 == "|" }) == true { pieces[pieces.count - 1].append("|") } else { pieces.append(String(char)) }
            } else {
                chord.append(char)
            }
        }
        guard close(), pieces.contains(where: SongSelectPDF.isChord) else { return nil }
        return pieces
    }

    /// Chords written without a space: "CD", "CDG". Only a token with exactly one way to cut it into chords is cut.
    private static func cut(_ token: String) -> [String]? {
        var ways: [Int: [[String]]] = [token.count: [[]]]
        let letters = Array(token)
        for start in stride(from: letters.count - 1, through: 0, by: -1) {
            var found: [[String]] = []
            for end in (start + 1)...letters.count {
                let piece = String(letters[start..<end])
                guard letters[start].isUppercase, SongSelectPDF.isChord(piece), let rest = ways[end] else { continue }
                found += rest.map { [piece] + $0 }
            }
            ways[start] = found
        }
        guard let cuts = ways[0], cuts.count == 1, cuts[0].count >= 2 else { return nil }
        return cuts[0]
    }

    static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }

    // MARK: A line

    /// Chord rows read by eye wobble a little: a bar for a slash, a joined pair of chords, a "b" or "#" kept apart.
    /// Only a token that is no chord yet and becomes one (or two) is changed, and those chords are marked unsure.
    static func repaired(_ line: Line) -> Line {
        let tokens = line.text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard tokens.count >= 1, tokens.count <= 20 else { return line }
        // Beside other bar lines, a stroke between the same chord twice is a bar line too: "DID" for "D|D".
        let hasBars = tokens.contains { $0.contains("|") }
        var pieces = tokens.map { token in
            let isTwoBars = hasBars && matches(token, #"^([A-G][#b]?m?)[Il1]\1$"#)
            return repairedToken(isTwoBars ? token.replacingOccurrences(of: "[Il1]", with: "|", options: .regularExpression) : token)
        }
        // The chords a row starts with are chords whatever stands after them: a song's words are often written beside its chords.
        let leading = pieces.prefix { $0.count == 1 && SongSelectPDF.isChord($0[0]) }.count
        if leading >= 3, leading < pieces.count { pieces = pieces.prefix(leading) + tokens.dropFirst(leading).map { [$0] } }
        let isChords = { (tokens: [String]) in
            tokens.filter { SongSelectPDF.isChord($0) }.count * 2 > tokens.filter { !SongSelectPDF.isBarMark($0) && $0 != "-" && !isCount($0) }.count
        }
        guard leading >= 3 || isChords(pieces.flatMap { $0 }) else { return line }
        // A 6 by itself among chords is a G.
        pieces = pieces.map { $0 == ["6"] ? ["G"] : $0 }
        return pieces.flatMap { $0 } == tokens ? line : rebuilt(line, pieces: pieces)
    }

    /// The line with its words replaced and spaced over the same box, letters spread evenly over the box of each word.
    private static func rebuilt(_ line: Line, pieces: [[String]]) -> Line {
        var out = line
        // The words keep their boxes when the count holds; a split word shares its old box between its chords.
        var boxes: [(lo: CGFloat, hi: CGFloat, reread: Bool)] = []
        var start = line.letters.startIndex
        while start < line.letters.endIndex {
            if line.letters[start].char == " " {
                start += 1
                continue
            }
            var end = start
            while end < line.letters.endIndex, line.letters[end].char != " " { end += 1 }
            boxes.append((line.letters[start].minX, line.letters[end - 1].maxX, line.letters[start].reread))
            start = end
        }
        guard boxes.count == pieces.count else { return line }
        var letters: [Letter] = []
        for ((word, pieces), box) in zip(zip(line.text.split(separator: " "), pieces), boxes) {
            let total = pieces.reduce(0) { $0 + $1.count }
            var at = box.lo
            for (piece, isRepaired) in zip(pieces, areRepaired(pieces, from: String(word))) {
                if !letters.isEmpty { letters.append(Letter(char: " ", minX: -1, maxX: -1)) }
                let share = (box.hi - box.lo) * CGFloat(piece.count) / CGFloat(max(1, total))
                let step = share / CGFloat(piece.count)
                for (k, char) in piece.enumerated() {
                    letters.append(Letter(char: char, minX: at + step * CGFloat(k), maxX: at + step * CGFloat(k + 1), reread: box.reread || isRepaired))
                }
                at += share
            }
        }
        out.letters = letters
        out.text = pieces.flatMap { $0 }.joined(separator: " ")
        return out
    }

    /// Which pieces of a word say something else than the word does at their place, "D/A" of "Em-DIA" and not its "Em". Dashes and bar lines
    /// set apart change no chord, so they leave no doubt behind.
    static func areRepaired(_ pieces: [String], from word: String) -> [Bool] {
        let isChord = { (piece: String) in piece != "-" && !SongSelectPDF.isBarMark(piece) }
        var written = word.split(whereSeparator: { "-–—|¦".contains($0) }).map(String.init)[...]
        // Another count means the word was cut where it holds no dash or bar line, "CD", so no piece has a place of its own in it.
        guard pieces.filter(isChord).count == written.count else { return pieces.map(isChord) }
        return pieces.map { isChord($0) && written.removeFirst() != $0 }
    }
}
