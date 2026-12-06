import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// How the song page's fit keeps a paged chart clear of the page dots (#1047). These tests stand apart from `ChartFitTests`, whose sweep over
/// the whole library takes minutes, so the gate's repeat runs of an edited test file repeat only these.
final class ChartPageDotsTests: XCTestCase {
    /// Intent (#1047, the owner's goal): on an iPhone at Accessibility XXXL every line of a paged song chart stands clear of the page dots, as
    /// it does at Accessibility XXL. The areas are the iPhone 18 Pro song page's under Amazing Grace's title, read from the simulator: its pages
    /// stand 333.3 pt tall at XXXL, where the title and details take two lines each, and 409.3 pt at XXL; the fitted area is 8 pt shorter. At
    /// XXXL a page held a verse's name and one line wrapped into three rows, drawn 316 pt tall where the page dots start 293 pt down.
    func testAChartWhosePageIsTooShortForOneOfItsLinesScrollsInstead() {
        let song = SampleChurch.songs.first { $0.id == "grace" }!
        func songPage(_ category: UIContentSizeCategory, height: CGFloat) -> ChartLayout {
            let fitter = ChartFitter(
                sections: song.chart.sections.anchoredToChart, display: .identity, credits: song.credits,
                traits: UITraitCollection(preferredContentSizeCategory: category), beatsPerBar: song.beatsPerBar)
            return fitter.layout(
                in: CGSize(width: 362, height: height), smallest: 14, columns: 0, fit: true, pageInset: 30, maxColumns: 3, linesStayWhole: true,
                largest: ChartFitter.iphoneFitLimit, shortPagesScroll: true)
        }
        let largest = songPage(.accessibilityExtraExtraExtraLarge, height: 325.3)
        XCTAssertFalse(largest.isPaged, "at Accessibility XXXL a page is too short for one line, so the chart scrolls")
        XCTAssertEqual(largest.size, 14, "it scrolls at the smallest size")
        XCTAssertTrue(
            songPage(.accessibilityExtraExtraLarge, height: 401.3).isPaged, "at Accessibility XXL every page holds its lines, so the chart pages")
    }

    /// Intent (#1047, the owner's goal): every line of a paged song chart stands clear of the page dots, the credits under the last line too.
    /// At Accessibility XXL each of Come Thou Fount's two credits wraps onto two rows, half the page, and its last section with its name is
    /// taller than the room left above them; packed there anyway, the credits ran on under the page dots. The area is the iPhone 18 Pro song
    /// page's under that song's title at XXL, read from the simulator: pages 359.3 pt tall, the fitted area 8 pt shorter.
    func testCreditsThatCannotStandUnderTheLastLineTakeAPageOfTheirOwn() {
        let song = SampleChurch.songs.first { $0.id == "fount" }!
        let fitter = ChartFitter(
            sections: song.chart.sections.anchoredToChart, display: .identity, credits: song.credits,
            traits: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraLarge), beatsPerBar: song.beatsPerBar)
        let area = CGSize(width: 362, height: 351.3)
        let layout = fitter.layout(
            in: area, smallest: 14, columns: 0, fit: true, pageInset: 30, maxColumns: 3, linesStayWhole: true,
            largest: ChartFitter.iphoneFitLimit, shortPagesScroll: true)
        XCTAssertTrue(layout.isPaged, "the chart keeps its pages")
        XCTAssertEqual(layout.pages.last, [[]], "the last page holds the credits alone")
        XCTAssertTrue(fitter.pagesHold(layout, in: CGSize(width: area.width, height: area.height - 30), tail: 0), "every page holds what it draws")
        let placed = layout.pages.joined().joined().reduce(0) { $0 + $1.lines.count }
        XCTAssertEqual(placed, song.chart.sections.reduce(0) { $0 + $1.lines.count }, "every line is placed")
    }

    /// Intent (#1047, the owner's goal): every line of a paged song chart stands clear of the page dots, so the fit leaves the credits at least
    /// the room the chart draws them in. `plText` sets a wrapped credit's rows apart, and at the accessibility sizes, where the credits wrap in
    /// an iPhone's column, the fit measured them up to 12 pt short. Each UIKit size is paired with the SwiftUI size it names.
    @MainActor func testTheFitLeavesTheCreditsTheRoomTheChartDrawsThemIn() {
        let column: CGFloat = 362
        let typeSizes: [(uiKit: UIContentSizeCategory, swiftUI: DynamicTypeSize)] = [
            (.large, .large), (.accessibilityLarge, .accessibility2), (.accessibilityExtraExtraLarge, .accessibility4),
            (.accessibilityExtraExtraExtraLarge, .accessibility5),
        ]
        for song in SampleChurch.songs where !song.credits.isEmpty {
            for typeSize in typeSizes {
                let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiKit)
                let fitter = ChartFitter(sections: [], display: .identity, credits: song.credits, traits: traits)
                let measured = fitter.pageHeight([[]], size: 14, in: CGSize(width: column, height: 1000), tail: 0, credits: true)
                let chart = PLChordChart(sections: [], size: 14, columns: 1, columnsContent: [[]], credits: song.credits)
                    .environment(\.dynamicTypeSize, typeSize.swiftUI)
                let drawn = UIHostingController(rootView: chart).sizeThatFits(in: CGSize(width: column, height: 10_000)).height
                XCTAssertGreaterThanOrEqual(measured, drawn, "\(song.id) at \(typeSize.uiKit.rawValue)")
            }
        }
    }
}
