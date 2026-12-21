// the song page's chart: a plan is drawn only while the chart shows what it was planned for

import SwiftUI
import UIKit
import XCTest
@testable import ChordKit

@testable import PraiseLineup

/// Intent (the review of the chart plan): the song page and stage mode change Lyrics only or the size a render before their refit hands the chart
/// a new plan. A plan made for chords over the words must not be drawn on a chart without them: a wrapped line with a chord over nothing has
/// fewer pieces then, and the plan's piece numbers ran past them. The chart draws as it would with no plan instead.
final class ChartPlanInputsTests: XCTestCase {
    private static let line = ChartLineModel("[G]Were you [D]there when they [C]crucified my Lord? [Eb]")

    @MainActor private func height(_ chart: some View) -> CGFloat {
        drawnSize(chart.environment(\.dynamicTypeSize, .large), scale: 3, in: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude)).height
    }

    @MainActor private func staleHeights(lyricsOnly: Bool, size: CGFloat) -> (withPlan: CGFloat, withoutPlan: CGFloat) {
        let section = ChartSectionModel(lines: [Self.line])
        let fitter = ChartFitter(
            sections: [section], display: .identity, traits: UITraitCollection(preferredContentSizeCategory: .large), displayScale: 3)
        let plan = fitter.plan(of: [section], size: 18, width: 120)
        XCTAssertEqual(plan.lines[Self.line]?.kind, .wordByWord, "the line wraps in a column this narrow, which is where the plan's piece numbers matter")
        return (
            height(PLChordChart(sections: [section], lyricsOnly: lyricsOnly, size: size, plan: plan)),
            height(PLChordChart(sections: [section], lyricsOnly: lyricsOnly, size: size))
        )
    }

    @MainActor func testAPlanMadeWithChordsIsNotDrawnOnALyricsOnlyChart() {
        let heights = staleHeights(lyricsOnly: true, size: 18)
        XCTAssertEqual(heights.withPlan, heights.withoutPlan)
    }

    @MainActor func testAPlanMadeForAnotherSizeIsNotDrawn() {
        let heights = staleHeights(lyricsOnly: false, size: 22)
        XCTAssertEqual(heights.withPlan, heights.withoutPlan)
    }
}
