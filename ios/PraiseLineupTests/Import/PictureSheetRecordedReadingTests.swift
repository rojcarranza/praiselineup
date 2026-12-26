// What the text reader returned for real picture sheets, replayed through the chart step: a page's heading, columns and chords are
// checked on any computer, though the sheets themselves are only on the owner's Mac and each iOS version reads them a little differently.
// `Fixtures/PictureReadings/PictureReadings.md` gives the format. `PictureSheetTests` reads the sheets with the reader of the day.

import ChordKit
import CoreGraphics
import Foundation
import Testing

@testable import PraiseLineup

@Suite struct PictureSheetRecordedReadingTests {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/PictureReadings")

    private struct BadReading: Error { let line: Substring }

    private func chart(_ name: String) throws -> PictureSheet.Reading {
        let rows = try String(contentsOf: Self.folder.appendingPathComponent("\(name).txt"), encoding: .utf8).split(separator: "\n")
        let size = try #require(rows.first).split(separator: " ").dropFirst().compactMap { Double($0) }
        try #require(size.count == 2)
        let lines = try rows.dropFirst().map(line)
        return try #require(PictureSheet.chart(pages: [(lines, CGSize(width: size[0], height: size[1]))], previews: []))
    }

    private func line(_ row: Substring) throws -> PictureSheet.Line {
        let fields = row.split(separator: " ")
        let box = fields.prefix(6).compactMap { Double($0) }
        let words = fields.dropFirst(6).compactMap { field -> PictureSheet.Word? in
            guard let at = field.lastIndex(of: "@") else { return nil }
            let edges = field[field.index(after: at)...].split(separator: ",").compactMap { Double($0) }
            guard edges.count == 4 else { return nil }
            return .init(
                text: String(field[..<at]), rect: CGRect(x: edges[0], y: edges[1], width: edges[2], height: edges[3]), reread: box.last == 1)
        }
        guard box.count == 6, !words.isEmpty, words.count == fields.count - 6 else { throw BadReading(line: row) }
        var letters: [PictureSheet.Letter] = []
        for word in words {
            if !letters.isEmpty { letters.append(.init(char: " ", minX: -1, maxX: -1)) }
            let step = word.rect.width / CGFloat(word.text.count)
            for (k, char) in word.text.enumerated() {
                letters.append(
                    .init(char: char, minX: word.rect.minX + step * CGFloat(k), maxX: word.rect.minX + step * CGFloat(k + 1), reread: word.reread))
            }
        }
        return PictureSheet.Line(
            text: words.map(\.text).joined(separator: " "), letters: letters, minX: box[0], maxX: box[1], minY: box[2], maxY: box[3],
            confidence: Float(box[4]), words: words)
    }

    private func chords(_ reading: PictureSheet.Reading) -> [String] {
        reading.sections.flatMap { $0.lines.flatMap { $0.segments.compactMap(\.chord) } }
    }

    /// Each line's chords, a line without any left out.
    private func rows(_ section: ChartSectionModel) -> [String] {
        section.lines.map { $0.segments.compactMap(\.chord).joined(separator: " ") }.filter { !$0.isEmpty }
    }

    /// A line as the chart holds it, with each chord in brackets.
    private func written(_ line: ChartLineModel) -> String {
        line.segments.map { ($0.chord.map { "[\($0)]" } ?? "") + $0.text }.joined().trimmingCharacters(in: .whitespaces)
    }

    /// Intent (issue #1372): a large letter printed in the top right corner of a scanned sheet is not a chord of the song, and the title
    /// keeps its whole line without it. The page holds the song from its intro to the first two rows of its second bridge.
    @Test func aLargeLetterInTheCornerIsNoChord() throws {
        let reading = try chart("typed-scan-page-1")
        let sheet = PictureSheetTests.hosanna.flatMap { $0.split(separator: " ").map(String.init) }
        #expect(chords(reading) == Array(sheet.prefix(89)))
        #expect(reading.title == "xxxxxxx xxxxxxxx xxxxxx xx xxxxxxxx xxxxxx")
    }

    /// Intent (issue #1372): a photo of a two-column sheet reads the left column, then the right, although the title, a chord row and a
    /// long handwritten line reach across the gap between them.
    @Test func aFewLinesAcrossTheGapLeaveTwoColumns() throws {
        let labels = try chart("two-column-photo").sections.map(\.label)
        #expect(labels.prefix(5) == ["Verse 1", "Chorus 1", "Chorus 2", "Verse 2", "Verse 4"])
    }

    /// Intent (issue #1266): handwritten chords close above the words of a slanted photo stay a row of their own, with none lost in the words.
    @Test func chordsCloseAboveTheWordsKeepTheirRow() throws {
        let verse = try #require(chart("two-column-photo").sections.first { $0.label == "Verse 2" })
        #expect(rows(verse) == ["C C/E", "Dm C", "A/C#"])
    }

    /// Intent (issue #1266): a real two-column sheet with chords written over the words by hand gives its slash chords, its dash runs and
    /// its bars with their count, each in its section.
    @Test func handwrittenChordsOnATwoColumnSheetReachTheirSections() throws {
        let sections = try chart("handwritten-two-columns").sections
        try #require(sections.map(\.label) == ["Intro", "Verse 1", "Chorus", "Interlude", "Verse 2", "Chorus", "Outro"])
        #expect(rows(sections[0]).last == "D/F# Em/G D/A G/B D/A A")
        #expect(rows(sections[1])[2...6] == ["D/F# G A", "D/F# G A", "G Em B Em", "A D/F# G/B D", "G Em B Em"])
        #expect(rows(sections[2]) == ["D Em D/F# A/C# D/F# G Asus A", "D Em D/F# A/C# D/F# G Asus A"])
        #expect(sections[3].lines.map(written) == ["[D] | [C] - [G] || 2x"])
        #expect(sections[6].lines.first.map(written) == "[E] | [E] - [D] - [D] - [A] | [E]")
    }

    /// Intent (issue #1266): a sheet whose third column starts part-way down reads its columns in order, and the notes on how a line is
    /// played ("REPEAT 4X", "8 sec") go with that line.
    @Test func aThirdColumnAndThePlayingNotesAreRead() throws {
        let sections = try chart("handwritten-three-columns").sections
        try #require(
            sections.map(\.label) == ["Verse 1", "Verse 2", "Chorus", "Instrumental", "Pre-Chorus", "Chorus", "Verse", "Chorus 2"])
        #expect(rows(sections[0]) == ["D", "G D/F# A D", "D A/C#", "Bm E A", "A7 D/F#", "G Asus D Dsus D Dsus"])
        #expect(rows(sections[2]) == ["Dsus D Bm7 G", "D A7", "Bm7 G", "Dsus D Bm7 G", "D A7", "Bm7 G", "D A7", "Bm7 G"])
        #expect(sections[3].lines.map(written) == ["[D] | [D] | [Bm] | [G]"])
        #expect(sections[4].lines.compactMap(\.note) == ["REPEAT 4x", "8 sec"])
        #expect(rows(sections[7]).contains("Em A D"))
    }

    /// Intent (issue #1266): the check page shows the notes on how a line is played, so a person can hold them against the picture.
    @Test func theCheckPageShowsThePlayingNotes() throws {
        let song = ChordProSong(sections: try chart("handwritten-three-columns").sections)
        let preChorus = try #require(PictureCheckChart.sections(of: song, unsure: []).first { $0.label == "Pre-Chorus" })
        #expect(preChorus.lines.compactMap(\.note) == ["REPEAT 4x", "8 sec"])
    }
}
