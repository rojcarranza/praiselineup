// the song page's ink notes: where the planned chart reports a piece's frame

import SwiftUI
import UIKit
import XCTest
@testable import ChordKit

@testable import PraiseLineup

/// Intent (the review of the chart plan): saved ink is stored from the origin of the frame the chart reports for a piece, so a planned chart
/// must report the frames the chart without a plan does, as main did. A word with no chord in a wrapped line of chords used to report its
/// words; a frame as tall as its row would put its ink a chord row higher.
final class ChartPlanInkFrameTests: XCTestCase {
    private final class Frames {
        var byAnchor: [InkAnchor: CGRect] = [:]

        func keep(_ found: [InkAnchor: CGRect]) -> Color {
            byAnchor = found
            return .clear
        }
    }

    private struct Reader<Content: View>: View {
        let frames: Frames
        let content: Content

        var body: some View {
            content.overlayPreferenceValue(InkFramesKey.self) { anchors in
                GeometryReader { proxy in
                    frames.keep(anchors.mapValues { proxy[$0] })
                }
            }
        }
    }

    @MainActor private func frames(_ chart: PLChordChart) -> [InkAnchor: CGRect] {
        let frames = Frames()
        let host = UIHostingController(
            rootView: Reader(frames: frames, content: chart.environment(\.dynamicTypeSize, .large)).environment(\.displayScale, 3))
        let width: CGFloat = 120
        let height = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.view.layoutIfNeeded()
        return frames.byAnchor
    }

    @MainActor func testAPlannedChartReportsTheInkFramesTheChartWithoutAPlanDoes() {
        let section = ChartSectionModel(lines: [ChartLineModel("Oh [G]were you [D]there when they [C]crucified my Lord? [Eb]")])
        let fitter = ChartFitter(
            sections: [section], display: .identity, traits: UITraitCollection(preferredContentSizeCategory: .large), displayScale: 3)
        let plan = fitter.plan(of: [section], size: 18, width: 120)
        XCTAssertEqual(plan.lines[section.lines[0]]?.kind, .wordByWord, "the line wraps in a column this narrow")
        let planned = frames(PLChordChart(sections: [section], size: 18, plan: plan, reportsInkFrames: true))
        let natural = frames(PLChordChart(sections: [section], size: 18, reportsInkFrames: true))
        XCTAssertFalse(natural.isEmpty, "the chart reported no frames, so this compared nothing")
        XCTAssertEqual(Set(planned.keys), Set(natural.keys))
        for (anchor, frame) in natural {
            guard let other = planned[anchor] else { continue }
            XCTAssertEqual(other.minY, frame.minY, accuracy: 1, "\(anchor) starts at a different height")
            XCTAssertEqual(other.maxY, frame.maxY, accuracy: 1, "\(anchor) ends at a different height")
            XCTAssertEqual(other.minX, frame.minX, accuracy: 1, "\(anchor) starts at a different place")
        }
    }
}
