// the song page's chart: a word or a chord wider than its column wraps inside the column, as planned

import SwiftUI
import UIKit
import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Intent (PREB-55, and the review of the chart plan): where a word or a chord is wider than its column even at the smallest size, the chart
/// wraps it inside the column, so nothing is drawn right of the column's edge. The chart is drawn as the plan places it, on a canvas wider than
/// the column, and its ink read: a frame that did not wrap its text would put ink past the edge.
final class ChartPlanWideTextTests: XCTestCase {
    private static let width: CGFloat = 200
    private static let canvas: CGFloat = 800

    /// The rightmost column of the picture with any ink, in points.
    @MainActor private func rightmostInk(_ line: ChartLineModel, scale: CGFloat) throws -> CGFloat {
        let section = ChartSectionModel(lines: [line])
        let fitter = ChartFitter(
            sections: [section], display: .identity, traits: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
            displayScale: scale)
        let plan = fitter.plan(of: [section], size: 20, width: Self.width)
        let chart = PLChordChart(sections: [section], size: 20, plan: plan).frame(width: Self.width, alignment: .topLeading)
            .frame(width: Self.canvas, alignment: .topLeading).environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .accessibility5)
        let image = try XCTUnwrap(cpuPicture(of: chart, scale: scale))
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        let bytesPerRow = image.bytesPerRow
        var rightmost = 0
        for y in 0..<image.height {
            for x in stride(from: image.width - 1, to: rightmost, by: -1) where data[y * bytesPerRow + x * 4 + 3] > 40 {
                rightmost = x
                break
            }
        }
        return CGFloat(rightmost) / scale
    }

    @MainActor func testAWordWiderThanItsColumnIsDrawnInsideIt() throws {
        let line = ChartLineModel("[G]Supercalifragilisticexpialidocious")
        for scale in [2, 3] as [CGFloat] {
            XCTAssertLessThanOrEqual(try rightmostInk(line, scale: scale), Self.width + 1 / scale, "\(scale)x")
        }
    }

    @MainActor func testAChordWiderThanItsColumnIsDrawnInsideIt() throws {
        let line = ChartLineModel("[Bbmaj7sus4add9/F#m]Go")
        for scale in [2, 3] as [CGFloat] {
            XCTAssertLessThanOrEqual(try rightmostInk(line, scale: scale), Self.width + 1 / scale, "\(scale)x")
        }
    }
}
