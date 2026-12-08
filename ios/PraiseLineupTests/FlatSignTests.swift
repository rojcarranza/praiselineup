import SwiftUI
import UIKit
import XCTest
@testable import PraiseLineup

/// Intent (issue #1126): chord names and the Key button draw a flat as one tight name (E♭, B♭7, B♭m) on the song page, as the design
/// system's chord chart shows it, at every text size.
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

    /// The fit folds a line where its chords and words are wider than the column, so it has to measure a flat chord as wide as the chart
    /// draws it. Analytic measuring runs up to 3% wider than SwiftUI's text at the accessibility sizes (ChartFitTests); measured with
    /// iOS's fallback face, the flat alone was over half the text size wider than the chart draws it.
    @MainActor func testTheFitMeasuresAFlatChordAsWideAsTheChartDrawsIt() {
        for (uiKit, swiftUI) in Self.typeSizes {
            for size in [14, 30] as [CGFloat] {
                for chord in ["Eb", "Bb7", "Bbm"] {
                    let line = ChartLineModel("[\(chord)]")
                    let section = ChartSectionModel(lines: [line])
                    let fitter = ChartFitter(sections: [section], display: .identity, traits: UITraitCollection(preferredContentSizeCategory: uiKit))
                    let fitted = fitter.wrapItems(line.pieces(showingChords: true), size: size, hasChords: true)[0].chordWidth
                    let chart = PLChordChart(sections: [section], size: size, lineRows: [line: true]).fixedSize().environment(\.dynamicTypeSize, swiftUI)
                    let drawn = UIHostingController(rootView: chart).sizeThatFits(in: CGSize(width: 10_000, height: 10_000)).width
                    XCTAssertEqual(fitted, drawn, accuracy: max(1, drawn * 0.03), "\(chord) at \(size) pt, \(uiKit.rawValue)")
                }
            }
        }
    }

    @MainActor private func assertTight(_ view: some View, _ context: String) throws {
        let picture = try XCTUnwrap(cpuPicture(of: view, scale: 3), context)
        let ink = try XCTUnwrap(Ink(picture), context)
        // A Key button's label stands under its value, so only the first rows of ink from the top are the name.
        let rows = try XCTUnwrap(ink.firstRowBand(), "nothing drawn: \(context)")
        let shapes = ink.shapes(in: rows)
        XCTAssertEqual(shapes.count, 2, "E and ♭, each one shape: \(context)")
        guard shapes.count == 2 else { return }
        let letter = CGFloat(shapes[0].height)
        let flat = CGFloat(shapes[1].height)
        let gap = CGFloat(shapes[1].columns.lowerBound - shapes[0].columns.upperBound)
        XCTAssertLessThan(gap, letter * 0.3, "the flat stands against its letter: \(context)")
        XCTAssertGreaterThan(flat, letter * 0.6, "the flat is drawn at the letter's size: \(context)")
        XCTAssertLessThan(flat, letter, "the flat is shorter than its letter: \(context)")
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
