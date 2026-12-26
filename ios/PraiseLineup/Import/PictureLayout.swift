import ChordKit
import CoreGraphics
import Foundation

/// Where the writing on a picture belongs: the page's columns, and what each row holds beside its chords or words.
extension PictureSheet {

    // MARK: Columns

    /// The page's body as columns, each its rows from the top down, in the order they are read. `boundary` is the gap down the whole page.
    /// The right column can hold a column of its own lower down, where a part was added beside another; it is read after the one it stands beside.
    static func columns(_ body: [[SongSelectPDF.Run]], boundary: CGFloat, gutter: CGFloat) -> [[[SongSelectPDF.Run]]] {
        // A run written across the gap belongs to the side that holds most of it.
        let runs = body.flatMap { $0 }
        let isLeft = { (run: SongSelectPDF.Run) in run.maxX <= boundary || (run.minX + run.maxX) / 2 < boundary }
        let right = runs.filter { !isLeft($0) }
        let split = addedColumn(right, gutter: gutter) ?? (beside: right, added: [])
        return [runs.filter(isLeft), split.beside, split.added].map { rows(of: $0) }.filter { !$0.isEmpty }
    }

    /// The runs of a column that starts part-way down another: under a section name of its own, with six lines or more starting near one
    /// edge and no line of the page's lower part reaching across to it. Fewer lines could be chords that happen to line up.
    private static func addedColumn(_ runs: [SongSelectPDF.Run], gutter: CGFloat) -> (beside: [SongSelectPDF.Run], added: [SongSelectPDF.Run])? {
        for name in runs where ChordsAboveWords.isLabel(name.text) {
            let edge = name.minX - gutter * 6  // a chord can stand a little left of the words under it
            let top = name.minY + name.size
            let isAdded = { (run: SongSelectPDF.Run) in run.minY <= top && run.minX >= edge }
            let beside = runs.filter { $0.minY <= top && $0.minX < edge }
            let starting = runs.filter { isAdded($0) && abs($0.minX - name.minX) < gutter * 2 }.count
            if starting >= 6, beside.count >= 6, beside.allSatisfy({ $0.maxX <= name.minX - gutter }) {
                return (runs.filter { !isAdded($0) }, runs.filter(isAdded))
            }
        }
        return nil
    }

    // MARK: What a row holds

    /// One thing a row gives the chart. A row can hold several: "INTRO E" is a section name and a chord, and "4X" after a row is a note.
    enum Part {
        case label(String)
        /// Chords with their places; `lead` is what stands before them ("for repeat:"), `trimmed` when marks that are no chord were left out.
        case chords([SongSelectPDF.ChordToken], lead: String?, trimmed: Bool)
        case lyrics([SongSelectPDF.Run])
        /// How the line is played: "2x", "8 sec", "KEY CHANGE".
        case note(String)
    }

    /// Section names that can stand on one row with a single chord. A verse or chorus with one letter beside it is a part's own name, "Verse A".
    static func isPlayedSection(_ name: String) -> Bool {
        matches(name, #"^(?i:intro|outro|interlude|instrumental|turnaround|turn|ending|end|tag|vamp|solo|coda):?$"#)
    }

    static func parts(of row: [SongSelectPDF.Run]) -> [Part] {
        let (words, notes) = playingNotes(words(of: row))
        guard let first = words.first else { return notes.map { .note($0) } }
        let said = words.map(\.text)
        func isMark(_ word: String) -> Bool { SongSelectPDF.isChord(word) || SongSelectPDF.isBarMark(word) || word == "-" || isCount(word) }
        // Chords between bar lines, with how many times they are played: "D | C - G || 2X".
        if said.allSatisfy(isMark), said.contains(where: { $0.contains("|") }), said.contains(where: SongSelectPDF.isChord) {
            return [.chords(words.map { .init(text: isCount($0.text) ? $0.text.lowercased() : $0.text, x: $0.x) }, lead: nil, trimmed: false)]
        }
        // A section name, or words ending in a colon, with nothing but chords after them.
        if let start = words.indices.dropFirst().first(where: { said[$0...].allSatisfy(isMark) }), said[start...].contains(where: SongSelectPDF.isChord) {
            let name = said[..<start].joined(separator: " ")
            let title = name.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
            let chords = Array(words[start...])
            let played = isPlayedSection(title)
            if played || ChordsAboveWords.isLabel(title) && (chords.count > 1 || chords[0].text.count > 1) {
                return [.label(SongSelectPDF.sectionTitle(title)), .chords(chords, lead: nil, trimmed: false)] + notes.map { .note($0) }
            }
            // "(for repeat: G/B - A/C#)" is played; "Key: G" and "Key: D - E" say what the song is in.
            if name.hasSuffix(":"), start <= 4, chords.filter({ SongSelectPDF.isChord($0.text) }).count >= 2, !matches(name, #"(?i)\bkey\b"#) {
                return [.chords(chords, lead: name.trimmingCharacters(in: CharacterSet(charactersIn: "( ")), trimmed: false)] + notes.map { .note($0) }
            }
        }
        // Three chords or more and then words: a row of chords with the words they are played to written beside it.
        if let end = said.firstIndex(where: { !isMark($0) }), said[..<end].filter(SongSelectPDF.isChord).count >= 3, words.count - end >= 2,
            said[end...].filter({ matches($0, "[a-z]{2}") }).count * 2 > words.count - end, !said[end...].contains(where: SongSelectPDF.isChord)
        {
            return [.chords(Array(words[..<end]), lead: nil, trimmed: false)] + (notes + [said[end...].joined(separator: " ")]).map { .note($0) }
        }
        let kept = notes.isEmpty ? row : cut(row, before: words.last.map(\.x) ?? first.x)
        let (_, kind, trimmed) = classified(kept)
        switch kind {
        case .label(let name): return [.label(name)] + notes.map { .note($0) }
        case .chords(let tokens):
            // Words written in capitals beside the chords say what happens there, "KEY CHANGE"; one of note letters and strokes alone,
            // "DIAA", is chords nobody could name.
            let beside = trimmed ? said.filter { matches($0, "^[A-Z]{3,}$") && matches($0, "[J-Z]") }.joined(separator: " ") : ""
            return [.chords(tokens, lead: nil, trimmed: trimmed)] + ((beside.isEmpty ? [] : [beside]) + notes).map { .note($0) }
        case .lyrics:
            // "(REPEAT)" with nothing else on its row says how the line above is played.
            let whole = said.joined(separator: " ")
            if matches(whole, #"^\((?i:repeat)[^()]{0,20}\)$"#) { return [.note(([String(whole.dropFirst().dropLast())] + notes).joined(separator: " "))] }
            return [.lyrics(kept)] + notes.map { .note($0) }
        }
    }

    /// "2X", "x2" or "(2x)": how many times a row is played.
    static func isCount(_ word: String) -> Bool { matches(word, #"^\(?(?:[xX]\d{1,2}|\d{1,2}[xX])\)?$"#) }

    /// A row's words with their left edges, and the playing notes at its end taken off: how many times ("4X") and how long ("8 sec").
    /// A row of bars keeps its count, which the chart shows beside the bars.
    private static func playingNotes(_ words: [SongSelectPDF.ChordToken]) -> (words: [SongSelectPDF.ChordToken], notes: [String]) {
        var words = words
        var notes: [String] = []
        let hasBars = words.contains { $0.text.contains("|") }
        while let last = words.last {
            if isCount(last.text), !hasBars {
                let times = last.text.filter(\.isNumber)
                notes.insert("\(times)x", at: 0)
                words.removeLast()
            } else if let count = words.dropLast().last?.text, matches(count, #"^\d{1,2}$"#), matches(last.text, #"^(?i:s[eo])[a-zA-Z]{0,2}\.?$"#) {
                notes.insert("\(count) sec", at: 0)
                words.removeLast(2)
            } else if matches(last.text, #"^\d{1,2}(?i:sec)\.?$"#) {
                notes.insert("\(last.text.filter(\.isNumber)) sec", at: 0)
                words.removeLast()
            } else {
                break
            }
        }
        return (words, notes)
    }

    private static func words(of row: [SongSelectPDF.Run]) -> [SongSelectPDF.ChordToken] {
        var words: [SongSelectPDF.ChordToken] = []
        for run in row {
            var isInWord = false
            for glyph in run.glyphs {
                if glyph.isWhitespace {
                    isInWord = false
                } else if isInWord {
                    words[words.count - 1].text += glyph.text
                } else {
                    words.append(.init(text: glyph.text, x: glyph.minX))
                    isInWord = true
                }
            }
        }
        return words
    }

    /// The row's runs up to and with the word that starts at `x`.
    private static func cut(_ row: [SongSelectPDF.Run], before x: CGFloat) -> [SongSelectPDF.Run] {
        row.compactMap { run in
            guard run.maxX > x else { return run }
            guard let start = run.glyphs.lastIndex(where: { !$0.isWhitespace && $0.minX <= x }) else { return nil }
            var run = run
            let end = run.glyphs[start...].firstIndex(where: \.isWhitespace) ?? run.glyphs.endIndex
            run.glyphs = Array(run.glyphs[..<end])
            run.text = run.glyphs.map(\.text).joined()
            run.maxX = run.glyphs.last?.maxX ?? run.minX
            return run
        }
    }

    /// The playing notes read so far that no line of the chart carries yet. A note on a row of chords belongs to the line those chords make
    /// with the words under them, so it waits until the words are written.
    struct OwedNotes {
        private var texts: [String] = []
        private var y: CGFloat = 0

        mutating func add(_ text: String, y: CGFloat) {
            texts.append(text)
            self.y = y
        }

        /// Writes the notes on the chart's last line; a lyric row at `under`, close below the chords the notes stand beside, comes first.
        mutating func settle(_ builder: inout SongSelectPDF.ChartBuilder, unlessOver under: CGFloat? = nil, within reach: CGFloat = 0) {
            guard !texts.isEmpty else { return }
            if let under, y > under, y - under < reach { return }
            builder.note(texts.joined(separator: ", "))
            texts = []
        }
    }
}
