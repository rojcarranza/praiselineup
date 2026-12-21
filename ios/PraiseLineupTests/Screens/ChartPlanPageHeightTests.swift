// the song page's chart: every page the fit plans is drawn exactly as tall as the plan says, at both display scales and every text size

import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (the owner's goal for the chart plan: "the chart fit and the chart drawing disagreeing" caused nine fixes): for each chart the fit
/// plans, at 2x and 3x, at every Dynamic Type size and a spread of column widths (397 pt at Accessibility XXL among them), the page the chart
/// draws is as tall as the plan's page, within a pixel. The drawn page is what the song page puts in a pager page: the chart over its credits.
final class ChartPlanPageHeightTests: XCTestCase {
    private static let songs =
        SampleChurch.songs + StarterLibrary.songs.filter { ["jesus-lives-thy-terrors-now", "how-shall-the-young-secure-their-hearts"].contains($0.id) }
    private static let widths: [CGFloat] = [300, 362, 397, 560, 770]
    private static let heights: [CGFloat] = [380, 725.61]

    @MainActor func testEveryPlannedPageIsDrawnAsTallAsPlanned() {
        var checked = 0
        var failures: [String] = []
        for song in Self.songs {
            for scale in [2, 3] as [CGFloat] {
                for typeSize in DynamicTypeSize.allCases {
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
                                let chart = PLChordChart(
                                    sections: fitter.sections, size: layout.size, columns: page.count, columnsContent: page, plan: layout.plan,
                                    credits: last ? song.credits : [], beatsPerBar: song.beatsPerBar
                                ).environment(\.dynamicTypeSize, typeSize)
                                let drawn = drawnSize(chart, scale: scale, in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
                                checked += 1
                                if abs(drawn - planned) > 1 / scale + 0.001 {
                                    failures.append(
                                        "\(song.id) page \(index + 1)/\(layout.pages.count) at \(layout.size) pt, \(typeSize), \(width)x\(height), \(scale)x: drawn \(drawn), planned \(planned)"
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 1000)
        XCTAssertEqual(failures.count, 0, "\(failures.count) of \(checked) pages differ:\n" + failures.prefix(40).joined(separator: "\n"))
    }
}
