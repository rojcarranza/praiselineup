import SwiftUI
import UIKit
import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Intent (issue #1124): where a chord inside a word is wider than its syllable, the rest of the word stood past a bare gap ("A    lone"),
/// and a singer reading quickly saw two words. The split word now reads as one, with a hyphen in the gap, at every text size.
final class SplitWordTests: XCTestCase {
    /// "Alleluia!" from Jesus Lives, Thy Terrors Now, with a chord over each of its first three syllables: Am leaves a wide gap after "Al",
    /// C a narrow one after "le", and F reaches just past "lu".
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

    /// The rule as the design system's split-word card states it, in widths of the lyrics' own hyphen: a gap wider than a hyphen and a
    /// quarter of it each side keeps its width, a narrower one from a third of a hyphen widens to that, and a smaller one stays bare.
    func testTheGapDecidesTheHyphensRoom() {
        let hyphen = hyphen(18)
        XCTAssertEqual(SplitWord.hyphenRoom(gap: hyphen * 2, hyphen: hyphen), hyphen * 2)
        XCTAssertEqual(SplitWord.hyphenRoom(gap: hyphen * 0.5, hyphen: hyphen), hyphen * 1.5)
        XCTAssertEqual(SplitWord.hyphenRoom(gap: hyphen * 0.3, hyphen: hyphen), hyphen * 1.5)
        XCTAssertNil(SplitWord.hyphenRoom(gap: hyphen * 0.25, hyphen: hyphen))
        XCTAssertNil(SplitWord.hyphenRoom(gap: 0, hyphen: hyphen))
        XCTAssertNil(SplitWord.hyphenRoom(gap: hyphen * 2, hyphen: 0), "nothing joins the two")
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
        }
    }

    /// The fit has to count the rows the chart draws (ChartFitTests), so it must never leave out a hyphen's room the chart gives. At 3x it rounds
    /// each width up to a whole point, so at 12 pt it measures F's reach past "lu" as a point, under a third of a hyphen, where the chart's
    /// exact measure may reach a third; the fit gives the room, and the line it measures is never narrower than the chart draws it.
    func testTheFitGivesTheRoomWhereItsRoundingMayHideIt() {
        let (_, items, placed) = placed(line("jesus-lives-thy-terrors-now", Self.alleluia), size: 12)
        let hyphen = hyphen(12)
        let lu = placed[2].x + items[2].width
        XCTAssertEqual(placed[2].x + items[2].chordWidth - lu, 1, "F reaches a whole point past \"lu\"")
        XCTAssertLessThan(1, hyphen * 0.3)
        XCTAssertEqual(placed[3].hyphenFrom, lu)
        XCTAssertEqual(placed[3].x, lu + hyphen * 1.5, accuracy: 0.001)
    }

    /// Issue #1143: two chords side by side between two syllables of one word stand over nothing and the next syllable, and the word reads
    /// as one with a single hyphen across the room of both. "a" under B leaves a gap B reaches past, and E's after it.
    func testOneHyphenSpansTheChordsBetweenTwoSyllables() throws {
        let spirit = line("praise-ye-the-lord-tis-good-to-raise", "[G]And [C]makes the broken [F]spir[C][G]it [C]whole.")
        let abroad = line("how-shall-the-young-secure-their-hearts", "[E]It spreads such [Bsus4]light [B]a[E][B]broad,")
        for (line, syllable) in [(spirit, "spir"), (abroad, "a")] {
            for size in [12, 14, 20, 30] as [CGFloat] {
                let (pieces, items, placed) = placed(line, size: size)
                let i = try XCTUnwrap(pieces.firstIndex { $0.text == syllable })
                XCTAssertEqual(pieces[i + 1].text, "", "the first chord stands over nothing")
                XCTAssertEqual(SplitWord.joins(pieces)[i...].prefix(3), [false, false, true])
                let context = "\(syllable) at \(size) pt"
                let end = placed[i].x + items[i].width

                // The one hyphen starts where the syllable's letters end, before the first chord, and the rest of the word stands where
                // the second chord's room ends.
                XCTAssertNil(placed[i + 1].hyphenFrom, context)
                XCTAssertEqual(placed[i + 2].hyphenFrom, end, context)
                XCTAssertEqual(placed[i + 2].x, placed[i + 1].x + items[i + 1].chordWidth, context)
                XCTAssertGreaterThan(placed[i + 2].x - end, hyphen(size) * 1.5, context)
            }
        }
        let (pieces, items, placed) = placed(abroad, size: 14)
        let a = try XCTUnwrap(pieces.firstIndex { $0.text == "a" })
        XCTAssertGreaterThan(placed[a + 1].x, placed[a].x + items[a].width, "B reaches past \"a\", so its room is part of the gap")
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
        let days = line("here-is-love-vast-as-the-ocean", "[F]Throughout Heav’n’s eternal [C][F]days.").pieces(showingChords: true)
        XCTAssertEqual(days.map(\.text), ["Throughout ", "Heav’n’s ", "eternal ", "", "days."])
        XCTAssertEqual(SplitWord.joins(days), [false, false, false, false, false], "two chords between words")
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

    /// Issue #1143: on one row, two chords side by side inside a word still get one hyphen, centred in the room both leave between the
    /// syllables. The hyphen is the only ink in text-secondary; the words are in the lyric colour.
    @MainActor func testTheChartDrawsOneHyphenAcrossBothChords() throws {
        let size: CGFloat = 30
        let lines = [
            ("praise-ye-the-lord-tis-good-to-raise", "[G]And [C]makes the broken [F]spir[C][G]it [C]whole."),
            ("how-shall-the-young-secure-their-hearts", "[E]It spreads such [Bsus4]light [B]a[E][B]broad,"),
        ]
        for (song, chordPro) in lines {
            let drawn = try XCTUnwrap(ink(line(song, chordPro), size: size))
            let lyricTop = Int(size * ChartSpacing.chordRow)
            let hyphen = drawn.columns(below: lyricTop, of: drawn.pixels(in: PLColor.textSecondary))
            XCTAssertFalse(hyphen.isEmpty, "a hyphen is drawn in \(chordPro)")
            guard let first = hyphen.first, let last = hyphen.last else { continue }
            XCTAssertEqual(last - first + 1, hyphen.count, "one hyphen, not one for each chord, in \(chordPro)")
            let words = drawn.columns(below: lyricTop, of: drawn.pixels(in: PLColor.lyric))
            let before = try XCTUnwrap(words.last { $0 < first })
            let after = try XCTUnwrap(words.first { $0 > last })
            XCTAssertEqual(Double(first + last) / 2, Double(before + after) / 2, accuracy: Double(size) * 0.1, chordPro)
        }
    }

    /// Which pixels of the line, drawn on one row, carry ink.
    private struct Ink {
        var width: Int, height: Int
        var pixels: [Bool]
        /// Each pixel's red, green, blue and alpha, premultiplied, in sRGB.
        var bytes: [UInt8]
        /// The columns with ink in the rows from `top` down.
        func columns(below top: Int) -> [Int] {
            columns(below: top, of: pixels)
        }

        func columns(below top: Int, of pixels: [Bool]) -> [Int] {
            (0..<width).filter { x in (top..<height).contains { pixels[$0 * width + x] } }
        }

        /// The pixels with ink in `color` as light mode draws it, read without their alpha so an anti-aliased edge keeps its colour.
        func pixels(in color: Color) -> [Bool] {
            let light = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).cgColor
            let srgb = light.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components ?? []
            let target = srgb.prefix(3).map { Int(($0 * 255).rounded()) }
            return (0..<(width * height)).map { i in
                let alpha = Int(bytes[i * 4 + 3])
                return alpha > 40 && target.indices.allSatisfy { abs(Int(bytes[i * 4 + $0]) * 255 / alpha - target[$0]) <= 24 }
            }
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
        return Ink(width: width, height: height, pixels: (0..<(width * height)).map { bytes[$0 * 4 + 3] > 40 }, bytes: bytes)
    }
}
