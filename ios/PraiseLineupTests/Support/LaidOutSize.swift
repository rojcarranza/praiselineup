import SwiftUI
import UIKit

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

/// The size SwiftUI lays `view` out at on a screen of `scale`, offered `proposal`. The test simulator's screen is 3x. Given another scale
/// in the environment, SwiftUI stands the chart's text on that scale's pixels, and only the hosting controller's own answer is rounded
/// again to the simulator's pixels, so the size is read from inside, from the layout holding the view.
@MainActor func drawnSize(_ view: some View, scale: CGFloat, in proposal: CGSize) -> CGSize {
    let laidOut = LaidOutSize()
    _ = UIHostingController(rootView: LaidOutSizeReader(laidOut: laidOut) { view }.environment(\.displayScale, scale)).sizeThatFits(in: proposal)
    return laidOut.size
}

/// The most a plan's height and the chart's own wrapping may differ: each block of the chart (a line, a heading) rounds to the screen's pixels
/// on its own, so a page of many blocks adds up a pixel or so, never as much as half a row of text, which is what a wrong row count costs.
func pixelRoundingBound(blocks: Int, scale: CGFloat, row: CGFloat) -> CGFloat {
    min(CGFloat(blocks) / scale, row / 2)
}
