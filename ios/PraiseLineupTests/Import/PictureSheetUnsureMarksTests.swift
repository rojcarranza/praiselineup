// Which chords the check page of a picture import marks as unsure (issue #1429): the chords that were themselves read again, repaired or on a
// line the reader was unsure of, and never the rest of their row. Every row of up to three words of the kinds below goes through the
// chart step, once as one line of the reader's and once as a line for each word, which is how a second look's marks arrive.

import CoreGraphics
import Testing

@testable import PraiseLineup

@Suite struct PictureSheetUnsureMarksTests {
    /// One word the reader can hand the chart step, the chords the chart writes for it, and the places among those that get a mark.
    struct Word: Sendable {
        var read: String
        var isReadAgain = false
        var confidence: Float = 0.9
        var chords: [String]
        var marked: Set<Int> = []
    }

    private static let words = [
        Word(read: "G", chords: ["G"]),
        Word(read: "D", isReadAgain: true, chords: ["D"], marked: [0]),
        // Repaired by the chart step: a slash read as a letter, by itself and in a run whose first chord was read right.
        Word(read: "AIC#", chords: ["A/C#"], marked: [0]),
        Word(read: "C-DIA", chords: ["C", "D/A"], marked: [1]),
        // Two chords read as one word: where one ends is the repair's guess, so both are.
        Word(read: "CD", chords: ["C", "D"], marked: [0, 1]),
        // Set apart, nothing changed.
        Word(read: "C-Em", chords: ["C", "Em"]),
        Word(read: "-", chords: []),
        Word(read: "|", chords: []),
    ]
    /// The reader says how sure it is of a line, so this one only comes on a line of its own.
    private static let faint = Word(read: "Am", confidence: 0.3, chords: ["Am"], marked: [0])

    enum Layout: CaseIterable, Sendable { case oneLine, aLineForEachWord }

    /// Every row of one, two or three of these words.
    private static func rows(of words: [Word]) -> [[Word]] {
        var rows: [[Word]] = []
        var longest: [[Word]] = [[]]
        for _ in 1...3 {
            longest = longest.flatMap { row in words.map { row + [$0] } }
            rows += longest
        }
        return rows
    }

    /// Words as the reader returns them on a page 612 points wide, 50 points apart; each letter is 5 points wide and 10 high.
    private func line(_ words: [Word], x: CGFloat = 40, y: CGFloat) -> PictureSheet.Line {
        let placed = words.enumerated().map { number, word in
            PictureSheet.Word(
                text: word.read, rect: CGRect(x: x + 50 * CGFloat(number), y: y, width: 5 * CGFloat(word.read.count), height: 10), reread: word.isReadAgain)
        }
        var line = PictureSheet.Line(
            text: "", letters: [], minX: x, maxX: placed.last?.rect.maxX ?? x, minY: y, maxY: y + 10, confidence: words.map(\.confidence).min() ?? 1)
        line = PictureSheet.Line(placed, of: line)
        return line
    }

    private func text(_ text: String, y: CGFloat) -> PictureSheet.Line { line([Word(read: text, chords: [])], y: y) }

    /// The rule, for every row of up to three words: each chord that was read again, repaired or on a line the reader was unsure of is
    /// marked, and no other chord of its row or of the rows around it is.
    @Test(arguments: Layout.allCases) func aRowsMarksAreOnItsOwnUnsureChordsAlone(layout: Layout) throws {
        let rows = Self.rows(of: layout == .oneLine ? Self.words : Self.words + [Self.faint])
        try #require(rows.count == (layout == .oneLine ? 584 : 819))
        for row in rows {
            var lines = [text("Song", y: 30), text("Verse", y: 60), line([Self.words[0]], y: 80), text("Words-that-are-sung-one", y: 92)]
            switch layout {
            case .oneLine: lines.append(line(row, y: 120))
            case .aLineForEachWord: lines += row.enumerated().map { line([$1], x: 40 + 50 * CGFloat($0), y: 120) }
            }
            lines += [text("Words-that-are-sung-two", y: 132), line([Self.words[0]], y: 160), text("Words-that-are-sung-three", y: 172)]
            let reading = try #require(PictureSheet.chart(pages: [(lines, CGSize(width: 612, height: 792))], previews: []))

            var chords = ["G"]
            var marked: Set<Int> = []
            for word in row {
                marked.formUnion(word.marked.map { chords.count + $0 })
                chords += word.chords
            }
            chords.append("G")
            let said = row.map(\.read).joined(separator: " ")
            #expect(reading.sections.flatMap { $0.lines.flatMap { $0.segments.compactMap(\.chord) } } == chords, "the chords of \(said)")
            #expect(reading.unsureChords == marked, "the marks of \(said)")
        }
    }
}
