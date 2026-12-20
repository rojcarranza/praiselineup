import XCTest

@testable import PraiseLineup

/// The scanned-sheet reader's walk down a page (PLS-400, "Picture sheet row walk"): what is heading, body or footer, and which chords
/// the check page calls unsure. Lines are laid out by hand on a 612-point page, y from the top, so each case is one sheet layout.
final class PictureSheetRowWalkTests: XCTestCase {
    /// One recognised line starting at `x`, `y` points from the top; each letter is 5 points wide, a line is 10 points high.
    private func line(_ text: String, x: CGFloat, y: CGFloat, confidence: Float = 0.9) -> PictureSheet.Line {
        var letters: [PictureSheet.Letter] = []
        var at = x
        for char in text {
            if char == " " { letters.append(.init(char: " ", minX: -1, maxX: -1)) } else { letters.append(.init(char: char, minX: at, maxX: at + 5)) }
            at += 5
        }
        return PictureSheet.Line(text: text, letters: letters, minX: x, maxX: at, minY: y, maxY: y + 10, confidence: confidence)
    }

    private func page(_ lines: [PictureSheet.Line]) -> (lines: [PictureSheet.Line], size: CGSize) { (lines, CGSize(width: 612, height: 792)) }

    private func lyrics(_ reading: PictureSheet.Reading) -> [String] {
        reading.sections.flatMap(\.lines).map(\.lyrics).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func chords(_ reading: PictureSheet.Reading) -> [String] {
        reading.sections.flatMap { $0.lines.flatMap { $0.segments.compactMap(\.chord) } }
    }

    /// Intent (PLS-400): the writers or tempo printed far right on a heading row stay in the heading and never join a verse as a lyric line.
    func testAHeadingsRightPartDoesNotJoinAVerse() throws {
        var rows = [line("Great Is Thy Faithfulness", x: 40, y: 30), line("Words by Chisholm", x: 40, y: 50), line("Tempo 72 bpm", x: 400, y: 50)]
        rows += [line("Verse 1", x: 40, y: 90), line("G", x: 40, y: 110), line("Great is thy faithfulness", x: 40, y: 122)]
        rows += [line("Verse 2", x: 330, y: 90), line("C", x: 330, y: 110), line("Summer and winter", x: 330, y: 122)]
        // Four more rows of the same two columns, so the page reads as two columns.
        for k in 0..<3 {
            rows += [
                line("D", x: 40, y: CGFloat(150 + k * 30)), line("Morning by morning", x: 40, y: CGFloat(162 + k * 30)),
                line("Em", x: 330, y: CGFloat(150 + k * 30)), line("New mercies I see", x: 330, y: CGFloat(162 + k * 30)),
            ]
        }
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [page(rows)], previews: []))
        XCTAssertEqual(reading.title, "Great Is Thy Faithfulness")
        XCTAssertFalse(lyrics(reading).contains { $0.contains("Tempo") || $0.contains("bpm") }, "the tempo stays in the heading")
        XCTAssertTrue(lyrics(reading).contains("Summer and winter"), "the right column's verse is still read")
    }

    /// Intent (PLS-400): a chord row with a dash or a bar keeps the chord's unsure mark on that chord and on none other.
    func testADashRowKeepsItsUnsureMarksInReadingOrder() throws {
        let rows = [
            line("Song", x: 40, y: 30), line("Verse", x: 40, y: 60),
            line("G", x: 40, y: 80), line("Words one", x: 40, y: 92),
            line("Bm - A/C#", x: 40, y: 120, confidence: 0.3), line("Words two", x: 40, y: 132),
            line("D", x: 40, y: 160), line("Words three", x: 40, y: 172),
        ]
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [page(rows)], previews: []))
        XCTAssertEqual(chords(reading), ["G", "Bm", "A/C#", "D"])
        XCTAssertEqual(reading.unsureChords, [1, 2], "the two chords of the dash row, nothing else")
    }

    func testABarRowKeepsItsUnsureMarks() throws {
        let rows = [
            line("Song", x: 40, y: 30), line("Verse", x: 40, y: 60),
            line("G", x: 40, y: 80), line("Words one", x: 40, y: 92),
            line("C / / | D / /", x: 40, y: 120, confidence: 0.3), line("D", x: 40, y: 150), line("Words three", x: 40, y: 162),
        ]
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [page(rows)], previews: []))
        XCTAssertEqual(chords(reading), ["G", "C", "D", "D"])
        XCTAssertEqual(reading.unsureChords, [1, 2])
    }

    /// Intent (PLS-400): a later page's repeated title and the sheet's footer lines are never lyrics; a page that starts in a verse keeps it.
    func testALaterPagesTitleAndTheFooterAreNotLyrics() throws {
        let first = [
            line("Song", x: 40, y: 30), line("Verse", x: 40, y: 60), line("G", x: 40, y: 80), line("Words one", x: 40, y: 92),
            line("© 2001 Some Publishing", x: 40, y: 740), line("CCLI Song # 123", x: 40, y: 752),
        ]
        let second = [
            line("Song", x: 40, y: 30), line("Chorus", x: 40, y: 60), line("D", x: 40, y: 80), line("Words two", x: 40, y: 92),
            line("For use solely with the SongSelect Terms of Use", x: 40, y: 752),
        ]
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [page(first), page(second)], previews: []))
        XCTAssertEqual(lyrics(reading), ["Words one", "Words two"])
        let middle = [line("More words of the verse", x: 40, y: 30), line("G", x: 40, y: 60), line("And more", x: 40, y: 72)]
        let kept = try XCTUnwrap(PictureSheet.chart(pages: [page(first), page(middle)], previews: []))
        XCTAssertTrue(lyrics(kept).contains("More words of the verse"), "a page that starts mid-verse keeps its first line")
        let continued = [
            line("Song (cont.)", x: 40, y: 30), line("Words before a chord", x: 40, y: 50), line("G", x: 40, y: 80), line("Words three", x: 40, y: 92),
        ]
        let afterTitle = try XCTUnwrap(PictureSheet.chart(pages: [page(first), page(continued)], previews: []))
        XCTAssertEqual(lyrics(afterTitle), ["Words one", "Words before a chord", "Words three"], "only the repeated title row is heading")
    }

    /// Intent (PLS-400): a later page's first line that holds the title's words inside a lyric is a lyric, not a repeated title.
    func testALaterPageStartingWithTheTitlesWordsKeepsThatLine() throws {
        let first = [line("Great Is Thy Faithfulness", x: 40, y: 30), line("Chorus", x: 40, y: 60), line("G", x: 40, y: 80), line("Words one", x: 40, y: 92)]
        let middle = [
            line("Great is Thy faithfulness, Lord unto me", x: 40, y: 30), line("Morning by morning", x: 40, y: 50),
            line("D", x: 40, y: 80), line("New mercies I see", x: 40, y: 92),
        ]
        let reading = try XCTUnwrap(PictureSheet.chart(pages: [page(first), page(middle)], previews: []))
        XCTAssertEqual(lyrics(reading), ["Words one", "Great is Thy faithfulness, Lord unto me", "Morning by morning", "New mercies I see"])
    }
}
