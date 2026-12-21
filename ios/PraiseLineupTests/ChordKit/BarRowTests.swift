import PDFKit
import UIKit
import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// PLS-52: uploaded charts read as bar grids, not as a run of "/" and "|" chords (the captain's "3 intros and full of ///").
final class BarRowTests: XCTestCase {
    private func row(_ chordPro: String, beats: Int = 4) -> BarRow? { BarRow(ChartLineModel(chordPro), beatsPerBar: beats) }

    /// Spec 2: a bar row is chords on their beats, one entry per bar, a nil where the chord holds.
    func testBarRowReadsChordsOnTheirBeats() throws {
        let r = try XCTUnwrap(row("| [C] / / / | [Dsus] / [D] / |"))
        XCTAssertEqual(r.bars, [["C", nil, nil, nil], ["Dsus", nil, "D", nil]])
    }

    /// Spec 9: charts stored before the reader knew bars hold "/" and "|" as chords of their own; they draw as the same grid.
    func testChartsStoredWithSlashAndBarChordsReadTheSame() throws {
        let stored = try XCTUnwrap(row("[|] [C] [/] [/] [/] [|] [Dsus] [/] [D] [/] [|]"))
        XCTAssertEqual(stored, row("| [C] / / / | [Dsus] / [D] / |"))
        XCTAssertEqual(try XCTUnwrap(row("[||:] [D] [|] [D] [A] [|] [:||]")).bars, [["D"], ["D", "A"]])
    }

    /// Spec 2 and the approved grid: a row with no bar lines is cut every beatsPerBar beats, and a bar shows only what it needs.
    func testRowWithoutBarLinesIsCutByTheTimeSignatureAndBarsShowOnlyWhatTheyNeed() throws {
        let r = try XCTUnwrap(row("[C] / / / [G] / [Am] /", beats: 4))
        XCTAssertEqual(r.bars.count, 2)
        XCTAssertEqual(BarRow.cells(of: r.bars[0]), ["C"], "a chord on the first beat that holds is the chord alone")
        XCTAssertEqual(BarRow.cells(of: r.bars[1]), ["G", nil, "Am", nil], "otherwise a cell per beat with a dash where it holds")
        XCTAssertEqual(BarRow.cells(of: [nil, nil, nil, nil]), [nil], "a bar that holds the last chord is one dash")
        XCTAssertEqual(try XCTUnwrap(row("[C] / / [G] / /", beats: 3)).bars.count, 2, "three beats to a bar in 3/4")
    }

    /// A lyric line, or a plain chord line with nothing held, is not a bar row.
    func testLyricsAndPlainChordLinesAreNotBarRows() {
        XCTAssertNil(row("A[G]mazing [G7]grace"))
        XCTAssertNil(row("[G] [D] [Em]"))
        XCTAssertNil(row("| [G] sing | [D] |"))
    }

    /// Spec 8: "Chorus 1 (2x)" shows as Chorus 1 again, twice.
    func testRepeatShowsItsCount() {
        XCTAssertEqual(ChartSectionModel.againText("Chorus 1 (2x)", count: 2), "Chorus 1 again ×2")
        XCTAssertEqual(ChartSectionModel.againText("Verse 1", count: nil), "Verse 1 again")
    }

    /// Spec 3: Cma7, Gma7/D and a bass-only /C# read as chords and move with the key.
    func testExtendedAndBassOnlyChordsReadAsChords() {
        for name in ["Cma7", "Gma7/D", "/C#"] { XCTAssertTrue(SongSelectPDF.isChord(name), name) }
        let up = ChordDisplay(writtenKey: "C", key: "D")
        XCTAssertEqual(up.name(for: "Cma7"), "Dma7")
        XCTAssertEqual(up.name(for: "Gma7/D"), "Ama7/E")
        XCTAssertEqual(up.name(for: "/C#"), "/D♯")
    }

    // MARK: The reader on a sheet

    private func sheetURL(_ lines: [(String, CGFloat)]) throws -> URL {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            var y: CGFloat = 40
            for (line, indent) in lines {
                (line as NSString).draw(at: CGPoint(x: 40 + indent, y: y), withAttributes: [.font: font])
                y += 16
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pl-bars-\(UUID().uuidString).pdf")
        try data.write(to: url)
        return url
    }

    /// Spec 1, 2, 5 and 10: a sheet with an intro bar row and a web address is read with the bars kept as bars and the address dropped.
    func testReaderKeepsABarRowOnItsOwnLineAndDropsTheWebAddressAndPageMarker() throws {
        let url = try sheetURL([
            ("Holy Ground", 0), ("Some Artist", 0), ("Key - C | Tempo - 90 | Time - 4/4", 0), ("www.example.com", 0), ("Page 1 of 1", 0), ("", 0),
            ("INTRO", 0), ("| C / / / | G / / / |", 0), ("", 0),
            ("VERSE 1", 0), ("C         G", 0), ("Holy ground we stand", 0),
        ])
        let c = SongImport.candidate(for: url)
        let chart = try XCTUnwrap(c.song?.chart)
        let lines = chart.sections.flatMap(\.lines)
        XCTAssertFalse(lines.flatMap(\.segments).compactMap(\.chord).contains { $0 == "/" || $0 == "|" }, "no slash or bar is stored as a chord")
        XCTAssertFalse(chart.sections.flatMap(\.lines).map(\.lyrics).joined().contains("www."), "the web address is dropped")
        let intro = try XCTUnwrap(chart.sections.first { $0.label == "Intro" })
        XCTAssertEqual(try XCTUnwrap(BarRow(try XCTUnwrap(intro.lines.first), beatsPerBar: 4)).bars, [["C", nil, nil, nil], ["G", nil, nil, nil]])
        XCTAssertEqual(c.song?.bpm, 90)
    }
}
