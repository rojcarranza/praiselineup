import SwiftUI
import UIKit
import XCTest

@testable import ChordDiagrams
@testable import ChordKit
@testable import PraiseLineup

/// Intent (issue #1126): chord names and the Key button draw a flat as one tight name (E♭, B♭7, B♭m) on the song page, as the design
/// system's chord chart shows it, at every text size. Intent (issue #1148): so does every other key, chord or note name, such as the
/// chord sheet's diagrams and the words around a key (E♭, F♯).
final class FlatSignTests: XCTestCase {
    private static let typeSizes: [(uiKit: UIContentSizeCategory, swiftUI: DynamicTypeSize)] = [
        (.large, .large), (.accessibilityExtraExtraExtraLarge, .accessibility5),
    ]

    /// The design's chart leaves only the two glyphs' own side room between E and its flat, about a fifth of the E's height, and draws the
    /// flat about four fifths as tall as the E. iOS's own fallback face stood the flat over half the E's height away and drew it taller.
    @MainActor func testAFlatStandsAgainstItsLetter() throws {
        for typeSize in Self.typeSizes.map(\.swiftUI) {
            for size in [14, 30] as [CGFloat] {
                let chart = PLChordChart(sections: [ChartSectionModel(lines: [ChartLineModel("[Eb]")])], size: size)
                try assertTight(chart.environment(\.dynamicTypeSize, typeSize), "the chart's E♭ at \(size) pt, \(typeSize)")
            }
            let key = DockButton(label: "Key", value: "E♭") {}
            try assertTight(key.environment(\.dynamicTypeSize, typeSize), "the Key button's E♭ at \(typeSize)")
        }
    }

    /// Intent (PLS-1166): `sansText` in Bold at 15 pt, in the subheadline's style, draws its flat as tightly as at the other sizes, now that
    /// it joins one Text per run instead of setting a font on a run of an attributed string.
    @MainActor func testSansTextAtBoldFifteenStandsAFlatAgainstItsLetter() throws {
        for typeSize in Self.typeSizes.map(\.swiftUI) {
            let name = PLFont.sansText("E♭", 700, 15, relativeTo: .subheadline, typeSize: typeSize)
            try assertTight(name.environment(\.dynamicTypeSize, typeSize), "sansText's E♭ at \(typeSize)")
        }
    }

    /// The chord sheet and the diagrams above the chart name the chord over its drawing, and sentences such as the Key sheet's "The team
    /// still plays in E♭." end on a key: each is drawn by its own view, not the chart.
    @MainActor func testAKeyOrChordNameOffTheChartStandsAgainstItsLetter() throws {
        for typeSize in Self.typeSizes.map(\.swiftUI) {
            let guitar = PLChordDiagram(name: "E♭", frets: [-1, 1, 1, 3, 4, 3], fingers: [0, 1, 1, 2, 4, 3], width: 84, compact: true)
            try assertTight(guitar.environment(\.dynamicTypeSize, typeSize), "the guitar diagram's E♭ at \(typeSize)")
            for name in ["E♭", "F♯"] {
                let piano = PLKeyboardDiagram(name: name, chord: try XCTUnwrap(PianoChord(name: name)), width: 126)
                try assertTight(piano.environment(\.dynamicTypeSize, typeSize), "the piano diagram's \(name) at \(typeSize)", sign: name.last!)
            }
            let words = PLFont.sansText("in E♭", .footnote, typeSize: typeSize).plText(.footnote)
            try assertTight(words.environment(\.dynamicTypeSize, typeSize), "E♭ after words at \(typeSize)", after: 2)
        }
    }

    /// The fit plans a line where its chords and words are as wide as it measures them, so it has to measure a flat chord as wide as the chart
    /// draws it; measured with iOS's fallback face, the flat alone was over half the text size wider than the chart draws it. The fit and the
    /// chart are given the same scale, an iPad's 2x and an iPhone's 3x in turn on either simulator: both stand a text on that scale's pixels,
    /// so a width measured for one scale is up to a pixel off the width drawn at the other.
    @MainActor func testTheFitMeasuresAFlatChordAsWideAsTheChartDrawsIt() {
        for scale in [2, 3] as [CGFloat] {
            for (uiKit, swiftUI) in Self.typeSizes {
                for size in [14, 30] as [CGFloat] {
                    for chord in ["Eb", "Bb7", "Bbm"] {
                        let line = ChartLineModel("[\(chord)]")
                        let section = ChartSectionModel(lines: [line])
                        let fitter = ChartFitter(
                            sections: [section], display: .identity, traits: UITraitCollection(preferredContentSizeCategory: uiKit), displayScale: scale)
                        let fitted = fitter.wrapItems(line.pieces(showingChords: true), size: size, hasChords: true)[0].chordWidth
                        let chart = PLChordChart(sections: [section], size: size).fixedSize().environment(\.dynamicTypeSize, swiftUI)
                        let drawn = drawnSize(chart, scale: scale, in: CGSize(width: 10_000, height: 10_000)).width
                        XCTAssertEqual(fitted, drawn, accuracy: 0.001, "\(chord) at \(size) pt, \(uiKit.rawValue), \(scale)x")
                    }
                }
            }
        }
    }

    /// `after` is how many shapes come before the letter, one for each letter of the words before it. The system face draws a flat about
    /// four fifths and a sharp about seven eighths as tall as the letter; iOS's fallback face drew either about a third taller than the letter,
    /// and set its sharp only a quarter of the letter's height away, inside the gap a flat is allowed.
    @MainActor private func assertTight(_ view: some View, _ context: String, sign: Character = "♭", after: Int = 0) throws {
        let picture = try XCTUnwrap(cpuPicture(of: view, scale: 3), context)
        let ink = try XCTUnwrap(Ink(picture), context)
        // A Key button's label and a diagram's drawing stand under the name, so only the first rows of ink from the top are the name.
        let rows = try XCTUnwrap(ink.firstRowBand(), "nothing drawn: \(context)")
        let shapes = ink.shapes(in: rows)
        XCTAssertEqual(shapes.count, after + 2, "each letter and the \(sign) one shape: \(context)")
        guard shapes.count == after + 2 else { return }
        let letter = CGFloat(shapes[after].height)
        let drawn = CGFloat(shapes[after + 1].height)
        let gap = CGFloat(shapes[after + 1].columns.lowerBound - shapes[after].columns.upperBound)
        XCTAssertLessThan(gap, letter * 0.3, "the \(sign) stands against its letter: \(context)")
        XCTAssertGreaterThan(drawn, letter * 0.6, "the \(sign) is drawn at the letter's size: \(context)")
        XCTAssertLessThan(drawn, letter, "the \(sign) is shorter than its letter: \(context)")
    }
}

/// Where a picture has ink: a pixel at least half covered.
private struct Ink {
    let width: Int
    let height: Int
    private let alpha: [UInt8]

    init?(_ image: CGImage) {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            guard let context else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        alpha = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
    }

    func isInk(_ x: Int, _ y: Int) -> Bool { alpha[y * width + x] >= 128 }

    private func rowHasInk(_ y: Int) -> Bool { (0..<width).contains { isInk($0, y) } }

    /// The rows from the first with ink down to the next with none.
    func firstRowBand() -> Range<Int>? {
        guard let top = (0..<height).first(where: rowHasInk) else { return nil }
        return top..<((top..<height).first { !rowHasInk($0) } ?? height)
    }

    /// From left to right, each run of columns with ink in `rows`, and how many rows its ink spans.
    func shapes(in rows: Range<Int>) -> [(columns: Range<Int>, height: Int)] {
        var shapes: [(columns: Range<Int>, height: Int)] = []
        var start: Int?
        for x in 0...width {
            let inked = x < width && rows.contains { isInk(x, $0) }
            if inked, start == nil { start = x }
            guard !inked, let first = start else { continue }
            let columns = first..<x
            let inkRows = rows.filter { y in columns.contains { isInk($0, y) } }
            shapes.append((columns, inkRows.last! - inkRows.first! + 1))
            start = nil
        }
        return shapes
    }
}
