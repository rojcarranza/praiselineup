// What the text reader returned for two real picture sheets, replayed through the chart step: a page's heading, columns and chords are
// checked on any computer, though the sheets themselves are only on the owner's Mac and each iOS version reads them a little differently.
// `Fixtures/PictureReadings/PictureReadings.md` gives the format. `PictureSheetTests` reads the sheets with the reader of the day.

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
        let words = fields.dropFirst(6).compactMap { field -> (text: String, rect: CGRect)? in
            guard let at = field.lastIndex(of: "@") else { return nil }
            let edges = field[field.index(after: at)...].split(separator: ",").compactMap { Double($0) }
            guard edges.count == 4 else { return nil }
            return (String(field[..<at]), CGRect(x: edges[0], y: edges[1], width: edges[2], height: edges[3]))
        }
        guard box.count == 6, !words.isEmpty, words.count == fields.count - 6 else { throw BadReading(line: row) }
        var letters: [PictureSheet.Letter] = []
        for word in words {
            if !letters.isEmpty { letters.append(.init(char: " ", minX: -1, maxX: -1)) }
            let step = word.rect.width / CGFloat(word.text.count)
            for (k, char) in word.text.enumerated() {
                letters.append(.init(char: char, minX: word.rect.minX + step * CGFloat(k), maxX: word.rect.minX + step * CGFloat(k + 1)))
            }
        }
        return PictureSheet.Line(
            text: words.map(\.text).joined(separator: " "), letters: letters, minX: box[0], maxX: box[1], minY: box[2], maxY: box[3],
            confidence: Float(box[4]), words: words, reread: box[5] == 1)
    }

    private func chords(_ reading: PictureSheet.Reading) -> [String] {
        reading.sections.flatMap { $0.lines.flatMap { $0.segments.compactMap(\.chord) } }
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
}
