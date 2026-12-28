import SwiftUI
import UIKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// How the song page's fit keeps a paged chart clear of the page dots (#1047). These tests stand apart from `ChartFitTests`, whose sweep over
/// the whole library takes minutes, so repeat runs of an edited test file repeat only these.
final class ChartPageDotsTests: XCTestCase {
    /// Intent (#1047, the owner's goal): on an iPhone at Accessibility XXXL every line of a paged song chart stands clear of the page dots, as
    /// it does at Accessibility XXL. The areas are the iPhone 18 Pro song page's under Amazing Grace's title, read from the simulator: its pages
    /// stand 333.3 pt tall at XXXL, where the title and details take two lines each, and 409.3 pt at XXL; the fitted area is 8 pt shorter. At
    /// XXXL a page held a verse's name and one line wrapped into three rows, drawn 316 pt tall where the page dots start 293 pt down.
    func testAChartWhosePageIsTooShortForOneOfItsLinesScrollsInstead() {
        let song = SampleGroup.songs.first { $0.id == "grace" }!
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

    /// Intent (the owner's goal, filed from turning the Song order line on for everyone): on an iPad Pro 11 at Accessibility XXL with the Song
    /// order line shown, every line of page 1 stands clear of the page dots. The numbers are that iPad's song page beside the library, under
    /// Amazing Grace's title and order line, read from the simulator: a column 397 pt wide, the page dots from 693.5 pt below the chart's top,
    /// the fitted area 725.61 pt tall and the progress row 125.25 pt. "Was blind, but now I see." ends so near the column's end that a fit
    /// counting it as one row was wrong: the chart wraps it onto two rows, and page 1 ran 27 pt under the page dots. The fit now measures the
    /// line as SwiftUI draws it below 3x, so it counts the two rows. Each page is drawn as the song page draws it, at the iPad's display scale of 2: SwiftUI places text on whole pixels, and there that
    /// line is 397.7 pt wide on one row (396.7 at the test simulator's own scale of 3, where it fits).
    @MainActor func testEveryPageOfAnIPadChartAtAccessibilityXXLEndsAboveThePageDots() {
        let song = SampleGroup.songs.first { $0.id == "grace" }!
        let fitter = ChartFitter(
            sections: song.chart.sections.anchoredToChart, display: .identity, credits: song.credits,
            traits: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraLarge), beatsPerBar: song.beatsPerBar, displayScale: 2)
        let area = CGSize(width: 397, height: 725.61)
        let dotsTop: CGFloat = 693.5
        let layout = fitter.layout(
            in: area, smallest: 14, columns: 0, fit: true, tail: 125.25, pageInset: 30, maxColumns: 3, linesStayWhole: true, shortPagesScroll: true)
        XCTAssertTrue(layout.isPaged, "the chart pages, as it does on the iPad")
        // The last page's progress row is the song page's own measure, not the chart's, so the pages are drawn without it.
        for (index, page) in layout.pages.enumerated() {
            let last = index == layout.pages.count - 1
            let chart = PLChordChart(
                sections: fitter.sections, size: layout.size, columns: page.count, columnsContent: page, plan: layout.plan,
                credits: last ? song.credits : [], beatsPerBar: song.beatsPerBar
            ).environment(\.dynamicTypeSize, .accessibility4).environment(\.displayScale, 2)
            let drawn = UIHostingController(rootView: chart).sizeThatFits(in: CGSize(width: area.width, height: 10_000)).height
            XCTAssertLessThanOrEqual(drawn, dotsTop, "page \(index + 1) of \(layout.pages.count) at \(layout.size) pt runs under the page dots")
        }
    }

    /// Intent (the owner's choice: the fit counts the rows SwiftUI draws at the screen's scale): in that iPad column at Accessibility XXL, a 3x
    /// screen draws "Was blind, but now I see." on one row and the fit plans one, and a 2x screen draws it wrapped, and the fit plans the
    /// wrapped rows. The line is planned and drawn at each scale as the song page draws it.
    @MainActor func testTheFitPlansTheRowsSwiftUIDrawsForALineThatNearlyFillsItsRow() {
        let song = SampleGroup.songs.first { $0.id == "grace" }!
        let line = song.chart.sections.flatMap(\.lines).first { $0.lyrics == "Was blind, but now I see." }!
        let section = ChartSectionModel(lines: [line])
        func fitter(_ scale: CGFloat) -> ChartFitter {
            let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraLarge)
            return ChartFitter(sections: [section], display: .identity, traits: traits, beatsPerBar: song.beatsPerBar, displayScale: scale)
        }
        func drawn(_ scale: CGFloat) -> CGFloat {
            let plan = fitter(scale).plan(of: [section], size: 14, width: 397)
            let chart = PLChordChart(sections: [section], size: 14, plan: plan, beatsPerBar: song.beatsPerBar)
                .environment(\.dynamicTypeSize, .accessibility4)
            return drawnSize(chart, scale: scale, in: CGSize(width: 397, height: 10_000)).height
        }
        let xxl = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraLarge)
        let row = UIFontMetrics(forTextStyle: .body).scaledValue(for: 14, compatibleWith: xxl)
        XCTAssertEqual(fitter(3).linePlan(line, size: 14, width: 397).kind, .wholeSegments, "at 3x the line is one row")
        XCTAssertEqual(fitter(2).linePlan(line, size: 14, width: 397).kind, .wordByWord, "at 2x the line wraps")
        XCTAssertGreaterThan(drawn(2), drawn(3) + row / 2, "the wrapped line is a row taller")
    }

    /// Intent (#1047, the owner's goal): every line of a paged song chart stands clear of the page dots, the credits under the last line too.
    /// At Accessibility XXL each of Come Thou Fount's two credits wraps onto two rows, half the page, and its last section with its name is
    /// taller than the room left above them; packed there anyway, the credits ran on under the page dots. The area is the iPhone 18 Pro song
    /// page's under that song's title at XXL, read from the simulator: pages 359.3 pt tall, the fitted area 8 pt shorter.
    func testCreditsThatCannotStandUnderTheLastLineTakeAPageOfTheirOwn() {
        let song = SampleGroup.songs.first { $0.id == "fount" }!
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
    /// an iPhone's column, the fit measured them up to 12 pt short. Each UIKit size is paired with the SwiftUI size it names. The fit and the
    /// chart are given the same scale, an iPad's 2x and an iPhone's 3x in turn on either simulator, since both stand a row on that scale's pixels.
    @MainActor func testTheFitLeavesTheCreditsTheRoomTheChartDrawsThemIn() {
        let column: CGFloat = 362
        let typeSizes: [(uiKit: UIContentSizeCategory, swiftUI: DynamicTypeSize)] = [
            (.large, .large), (.accessibilityLarge, .accessibility2), (.accessibilityExtraExtraLarge, .accessibility4),
            (.accessibilityExtraExtraExtraLarge, .accessibility5),
        ]
        for scale in [2, 3] as [CGFloat] {
            for song in SampleGroup.songs where !song.credits.isEmpty {
                for typeSize in typeSizes {
                    let context = "\(song.id) at \(typeSize.uiKit.rawValue), \(scale)x"
                    let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiKit)
                    let fitter = ChartFitter(sections: [], display: .identity, credits: song.credits, traits: traits, displayScale: scale)
                    let measured = fitter.pageHeight([[]], size: 14, in: CGSize(width: column, height: 1000), tail: 0, credits: true)
                    let plan = fitter.plan(of: [], size: 14, width: column)
                    let planned = PLChordChart(sections: [], size: 14, columns: 1, columnsContent: [[]], plan: plan, credits: song.credits)
                        .environment(\.dynamicTypeSize, typeSize.swiftUI)
                    let natural = PLChordChart(sections: [], size: 14, columns: 1, columnsContent: [[]], credits: song.credits)
                        .environment(\.dynamicTypeSize, typeSize.swiftUI)
                    let room = CGSize(width: column, height: 10_000)
                    let drawn = drawnSize(planned, scale: scale, in: room).height
                    XCTAssertGreaterThanOrEqual(measured + 0.001, drawn, context)
                    // The fit breaks each credit into the rows SwiftUI wraps it into: a wrong row count is a whole row (more than 14 pt) off, where
                    // the rows' own spacing differs by under a point a row.
                    let rows = CGFloat(plan.credits.reduce(0) { $0 + $1.rows.count })
                    let wrapped = drawnSize(natural, scale: scale, in: room).height
                    XCTAssertEqual(wrapped, drawn, accuracy: rows, "\(context): the rows SwiftUI wraps")
                }
            }
        }
    }
}
