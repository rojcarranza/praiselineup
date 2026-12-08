import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (issue #1124): where a chord inside a word is wider than its syllable, the rest of the word stood past a bare gap ("A    lone"),
/// and a singer reading quickly saw two words. The split word now reads as one, with a hyphen in the gap, at every text size.
final class SplitWordTests: XCTestCase {
    /// "Alleluia!" from Jesus Lives, Thy Terrors Now, with a chord over each of its first three syllables: Am leaves a wide gap after "Al",
    /// C a narrow one after "le", and F less than a twelfth of the text size after "lu", at the default text size.
    private static let alleluia = "[Am]Al[C]le[F]lu[C]ia!"

    private func line(_ song: String, _ chordPro: String) -> ChartLineModel {
        let line = StarterLibrary.songs.first { $0.id == song }!.chart.sections.flatMap(\.lines).first { $0.chordPro == chordPro }
        XCTAssertNotNil(line, "\(song) no longer has the line \(chordPro)")
        return line ?? ChartLineModel(chordPro)
    }

    private func fitter(lyricsOnly: Bool = false) -> ChartFitter {
        ChartFitter(sections: [], display: .identity, lyricsOnly: lyricsOnly, traits: UITraitCollection(preferredContentSizeCategory: .large))
    }

    /// The lyrics' hyphen measured from the font here, not by the fit.
    private func hyphen(_ size: CGFloat) -> CGFloat {
        ("-" as NSString).size(withAttributes: [.font: UIFont(name: "Figtree-Regular", size: size)!]).width
    }

    private func placed(_ line: ChartLineModel, size: CGFloat, lyricsOnly: Bool = false) -> (
        pieces: [ChartLinePiece], items: [ChartLineWrap.Item], placed: [ChartLineWrap.Placement]
    ) {
        let pieces = line.pieces(showingChords: !lyricsOnly)
        let items = fitter(lyricsOnly: lyricsOnly).wrapItems(pieces, size: size, hasChords: !lyricsOnly)
        return (pieces, items, ChartLineWrap.place(items, in: .infinity))
    }

    func testAHyphenStandsInTheGapAChordLeavesInsideAWord() {
        let alleluia = line("jesus-lives-thy-terrors-now", Self.alleluia)
        for size in [12, 14, 20, 30] as [CGFloat] {
            let (pieces, items, placed) = placed(alleluia, size: size)
            XCTAssertEqual(pieces.map(\.text), ["Al", "le", "lu", "ia!"])
            func end(_ i: Int) -> CGFloat { placed[i].x + items[i].width }
            func chordEnd(_ i: Int) -> CGFloat { placed[i].x + items[i].chordWidth }
            let hyphen = hyphen(size)

            // Am reaches well past "Al": "le" stays where Am ends, with the hyphen in the gap between.
            XCTAssertGreaterThan(chordEnd(0) - end(0), hyphen * 1.5, "\(size) pt")
            XCTAssertEqual(placed[1].hyphenFrom, end(0), "\(size) pt")
            XCTAssertEqual(placed[1].x, chordEnd(0), "\(size) pt")

            // C reaches past "le" by less than the hyphen's room: "lu" moves on until the hyphen has a quarter of itself each side.
            XCTAssertGreaterThan(chordEnd(1) - end(1), hyphen * 0.3, "\(size) pt")
            XCTAssertLessThan(chordEnd(1) - end(1), hyphen * 1.5, "\(size) pt")
            XCTAssertEqual(placed[2].hyphenFrom, end(1), "\(size) pt")
            XCTAssertEqual(placed[2].x, end(1) + hyphen * 1.5, accuracy: 0.001, "\(size) pt")

            // F reaches past "lu" by under a third of a hyphen, which still reads as one word: no hyphen, and "ia!" only clears F.
            XCTAssertGreaterThan(chordEnd(2) - end(2), 0, "\(size) pt")
            XCTAssertLessThan(chordEnd(2) - end(2), hyphen * 0.3, "\(size) pt")
            XCTAssertNil(placed[3].hyphenFrom, "\(size) pt")
            XCTAssertEqual(placed[3].x, chordEnd(2), "\(size) pt")
        }
    }

    /// Lyrics only draws no chords, so no gap opens and the syllables touch.
    func testLyricsOnlyKeepsTheWordWhole() {
        let (_, items, placed) = placed(line("jesus-lives-thy-terrors-now", Self.alleluia), size: 14, lyricsOnly: true)
        XCTAssertEqual(placed.map(\.hyphenFrom), [nil, nil, nil, nil])
        XCTAssertEqual(placed.map(\.x), [0, items[0].width, items[0].width + items[1].width, items[0].width + items[1].width + items[2].width])
    }

    /// Only parts of one word join: not a chord before punctuation, nor after a hyphen the words already have.
    func testOnlyLettersOnBothSidesOfAChordJoin() {
        XCTAssertEqual(SplitWord.joins(line("doxology", "[G]A[D]men[G].").pieces(showingChords: true)), [false, true, false])
        let rolling = line("our-help", "[C]Time, like an [Am]ever-[G]rolling [C]stream,").pieces(showingChords: true)
        XCTAssertEqual(rolling.map(\.text), ["Time, ", "like ", "an ", "ever-", "rolling ", "stream,"])
        XCTAssertEqual(SplitWord.joins(rolling), [false, false, false, false, false, false])
    }

    /// The chart draws the hyphen in the gap the fit gives it room in. "Je" under Am leaves a gap wider than the hyphen's room, so "Je" and the
    /// two words "Je sus" stand "sus" in the same place, and the drawings differ only by the hyphen.
    @MainActor func testTheChartDrawsTheHyphenInTheGap() throws {
        let size: CGFloat = 30
        let joined = try XCTUnwrap(ink(ChartLineModel("[Am]Je[C]sus"), size: size))
        let apart = try XCTUnwrap(ink(ChartLineModel("[Am]Je [C]sus"), size: size))
        XCTAssertEqual(joined.width, apart.width, "the hyphen takes no more room than Am leaves")
        XCTAssertTrue(apart.pixels.indices.allSatisfy { joined.pixels[$0] || !apart.pixels[$0] }, "the words and chords are drawn alike")
        let hyphen = joined.pixels.indices.filter { joined.pixels[$0] && !apart.pixels[$0] }
        XCTAssertFalse(hyphen.isEmpty, "a hyphen is drawn between \"Je\" and \"sus\"")
        guard !hyphen.isEmpty else { return }
        // In the lyrics' row, under the chords, centred between the ink of "Je" and of "sus".
        let rows = hyphen.map { $0 / joined.width }
        let columns = hyphen.map { $0 % joined.width }
        let lyricTop = Int(size * ChartSpacing.chordRow)
        XCTAssertGreaterThan(rows.min()!, lyricTop)
        let words = joined.columns(below: lyricTop).filter { !columns.contains($0) }
        let je = try XCTUnwrap(words.last { $0 < columns.min()! })
        let sus = try XCTUnwrap(words.first { $0 > columns.max()! })
        XCTAssertEqual(Double(columns.min()! + columns.max()!) / 2, Double(je + sus) / 2, accuracy: Double(size) * 0.1)
    }

    /// Which pixels of the line, drawn on one row, carry ink.
    private struct Ink {
        var width: Int, height: Int
        var pixels: [Bool]
        /// The columns with ink in the rows from `top` down.
        func columns(below top: Int) -> [Int] {
            (0..<width).filter { x in (top..<height).contains { pixels[$0 * width + x] } }
        }
    }

    @MainActor private func ink(_ line: ChartLineModel, size: CGFloat) -> Ink? {
        let chart = PLChordChart(sections: [ChartSectionModel(lines: [line])], size: size, lineRows: [line: true])
            .fixedSize().environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large)
        let renderer = ImageRenderer(content: chart)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        // Drawn again into bytes of a known order, alpha last, whatever order the renderer chose.
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            .map { context in
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            } ?? false
        }
        guard drawn else { return nil }
        return Ink(width: width, height: height, pixels: (0..<(width * height)).map { bytes[$0 * 4 + 3] > 40 })
    }
}
