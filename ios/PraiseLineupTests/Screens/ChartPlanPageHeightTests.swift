// the song page's chart: every page the fit plans is drawn exactly as tall as the plan says, at both display scales and every text size

import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (the owner's goal for the chart plan: "the chart fit and the chart drawing disagreeing" caused nine fixes): for each chart the fit
/// plans, at 2x and 3x, at every Dynamic Type size and a spread of column widths (397 pt at Accessibility XXL among them), the page the chart
/// draws is as tall as the plan's page, within a pixel. The drawn page is what the song page puts in a pager page: the chart over its credits.
/// The chart is drawn with only the plan's headings and its whole-segment lines (`onlyWholeSegmentLines`), every other line left to SwiftUI's
/// own wrapping: the chart frames each planned block to the plan, so only a line left alone can show a measuring error. The whole-segment rows
/// are checked in ChartFitTests.testTheFitMeasuresEveryTextAsWideAndTallAsSwiftUIDrawsIt, the headings in testAHeadingIsDrawnAsTallAsItsPlan.
final class ChartPlanPageHeightTests: XCTestCase {
    private static let songs =
        SampleChurch.songs + StarterLibrary.songs.filter { ["jesus-lives-thy-terrors-now", "how-shall-the-young-secure-their-hearts"].contains($0.id) }
    private static let widths: [CGFloat] = [300, 362, 397, 560, 770]
    private static let heights: [CGFloat] = [380, 725.61]

    private static let smallSizes = Array(DynamicTypeSize.allCases.prefix(6))
    private static let largeSizes = Array(DynamicTypeSize.allCases.dropFirst(6))

    // Four tests, not one: each stays inside the one minute a unit test is given.
    @MainActor func testEveryPlannedPageIsDrawnAsTallAsPlannedAtTwoXSmallSizes() { assertDrawnAsPlanned(scale: 2, typeSizes: Self.smallSizes) }
    @MainActor func testEveryPlannedPageIsDrawnAsTallAsPlannedAtTwoXLargeSizes() { assertDrawnAsPlanned(scale: 2, typeSizes: Self.largeSizes) }
    @MainActor func testEveryPlannedPageIsDrawnAsTallAsPlannedAtThreeXSmallSizes() { assertDrawnAsPlanned(scale: 3, typeSizes: Self.smallSizes) }
    @MainActor func testEveryPlannedPageIsDrawnAsTallAsPlannedAtThreeXLargeSizes() { assertDrawnAsPlanned(scale: 3, typeSizes: Self.largeSizes) }

    @MainActor private func assertDrawnAsPlanned(scale: CGFloat, typeSizes: [DynamicTypeSize]) {
        var checked = 0
        var failures: [String] = []
        for song in Self.songs {
            for typeSize in typeSizes {
                let fitter = ChartFitter(
                    sections: song.chart.sections.anchoredToChart, display: .identity, credits: song.credits,
                    traits: UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory), beatsPerBar: song.beatsPerBar, displayScale: scale)
                for width in Self.widths {
                    for height in Self.heights {
                        let area = CGSize(width: width, height: height)
                        let layout = fitter.layout(
                            in: area, smallest: 14, columns: 0, fit: true, pageInset: 30, maxColumns: 3, linesStayWhole: true,
                            largest: ChartFitter.iphoneFitLimit, shortPagesScroll: true)
                        for (index, page) in layout.pages.enumerated() {
                            let last = index == layout.pages.count - 1
                            let planned = fitter.pageHeight(page, size: layout.size, in: area, tail: 0, credits: last)
                            let wholeSegments = fitter.plan(
                                of: Array(page.joined()), size: layout.size, width: fitter.columnWidth(layout.size, count: max(page.count, 1), in: area)
                            ).onlyWholeSegmentLines()
                            let chart = PLChordChart(
                                sections: fitter.sections, size: layout.size, columns: page.count, columnsContent: page,
                                plan: wholeSegments, credits: last ? song.credits : [], beatsPerBar: song.beatsPerBar
                            ).environment(\.dynamicTypeSize, typeSize)
                            let drawn = drawnSize(chart, scale: scale, in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
                            checked += 1
                            let row = UIFontMetrics(forTextStyle: .body).scaledValue(for: layout.size, compatibleWith: fitter.traits)
                            // A wrapped credit's rows are set apart by a rounding coarser than a pixel on a 2x screen (up to half a point from the exact pitch), and the
                            // fit adds a pixel a row to keep the plan from falling short: two pixels a row, at most four rows to a credit in the narrowest column.
                            // Half a row still separates this from a whole wrong row.
                            let blocks = page.joined().reduce(last ? song.credits.count * 8 : 0) { $0 + $1.lines.count + 2 }
                            if abs(drawn - planned) > pixelRoundingBound(blocks: blocks, scale: scale, row: row) {
                                failures.append(
                                    "\(song.id) page \(index + 1)/\(layout.pages.count) at \(layout.size) pt, \(typeSize), \(width)x\(height), \(scale)x: drawn \(drawn), planned \(planned)"
                                )
                            }
                        }
                    }
                }
            }
        }
        // Every layout of a part is at least one page, and a part draws 600 layouts.
        XCTAssertGreaterThanOrEqual(checked, 600)
        XCTAssertEqual(failures.count, 0, "\(failures.count) of \(checked) pages differ:\n" + failures.prefix(40).joined(separator: "\n"))
    }
}
