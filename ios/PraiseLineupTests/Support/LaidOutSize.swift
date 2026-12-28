import SwiftUI
import UIKit

@testable import PraiseLineup

/// What `LaidOutSizeReader` read.
final class LaidOutSize {
    var size: CGSize = .zero
}

/// Holds one view and keeps the size SwiftUI lays it out at (ChartFitTests.drawnSize).
struct LaidOutSizeReader: Layout {
    let laidOut: LaidOutSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        laidOut.size = subviews[0].sizeThatFits(proposal)
        return laidOut.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}

/// The size SwiftUI lays `view` out at on a screen of `scale`, offered `proposal`, on any simulator: an iPhone's screen is 3x and an iPad's 2x.
/// Given a scale in the environment, SwiftUI stands the chart's text on that scale's pixels, and only the hosting controller's own answer is
/// rounded again to the simulator's pixels, so the size is read from inside, from the layout holding the view. A test that compares a drawing
/// with the fit gives `ChartFitter.displayScale` the same scale.
@MainActor func drawnSize(_ view: some View, scale: CGFloat, in proposal: CGSize) -> CGSize {
    let laidOut = LaidOutSize()
    _ = UIHostingController(rootView: LaidOutSizeReader(laidOut: laidOut) { view }.environment(\.displayScale, scale)).sizeThatFits(in: proposal)
    return laidOut.size
}

/// The most a plan's height and the chart's own wrapping may differ: each block of the chart (a line, a heading) rounds to the screen's pixels
/// on its own, so each block may add up to a pixel; half a row separates that rounding from a whole wrong row of text.
func pixelRoundingBound(blocks: Int, scale: CGFloat, row: CGFloat) -> CGFloat {
    min(CGFloat(blocks) / scale, row / 2)
}

extension ChartPlan {
    /// The plan of only the lines the fit draws on one row as whole segments, with the headings and the credits' rows, which the chart places itself. The chart draws a line
    /// the plan lacks left to its own wrapping, and no chart without a plan can draw a line as whole segments, so a test that compares the
    /// plan's heights with the chart's natural drawing keeps these lines from the plan: their heights are checked on their own, as each text's
    /// natural height (`ChartFitTests.testTheFitMeasuresEveryTextAsWideAndTallAsSwiftUIDrawsIt`).
    func onlyWholeSegmentLines() -> ChartPlan {
        var plan = ChartPlan()
        plan.lines = lines.filter { $0.value.kind == .wholeSegments }
        plan.headings = headings
        plan.creditsHeight = creditsHeight
        plan.credits = credits
        plan.inputs = inputs
        return plan
    }
}
