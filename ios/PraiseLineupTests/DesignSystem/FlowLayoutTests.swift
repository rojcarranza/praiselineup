// the wrapping row (`PLFlowLayout`): its items stand in each line by the alignment its caller asks for

import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (issue #1291): "A wrapping row lines its items up the way its caller asks." Every row that asked for `.center` stood on its bottom
/// edge, so at the largest text size the song editor's Paste button stood about 16 points higher than + Verse.
///
/// The row here is a folded date's on the Schedule: badges, then the chevron that opens it, which is shorter than a badge.
@MainActor
final class FlowLayoutTests: XCTestCase {
    private final class Frames {
        var all: [CGRect] = []

        func keep(_ found: [CGRect]) -> Color {
            all = found
            return .clear
        }
    }

    private struct ItemFrames: PreferenceKey {
        static var defaultValue: [Anchor<CGRect>] { [] }
        static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
    }

    private struct DateRow: View {
        let layout: AnyLayout
        let frames: Frames

        var body: some View {
            layout {
                Group {
                    PLBadge(text: "2 open", tone: .warning, compact: true)
                    PLBadge(text: "1 can't make it", tone: .warning, compact: true)
                    PLBadge(text: "You play", tone: .solid, compact: true)
                    PLIcon(name: "chevron-down", size: 16)
                }
                .anchorPreference(key: ItemFrames.self, value: .bounds) { [$0] }
            }
            .overlayPreferenceValue(ItemFrames.self) { anchors in
                GeometryReader { proxy in frames.keep(anchors.map { proxy[$0] }) }
            }
        }
    }

    /// Where the row's items stand, drawn in a window `width` wide at `typeSize`.
    private func frames(_ layout: some Layout, typeSize: DynamicTypeSize, width: CGFloat) -> [CGRect] {
        let frames = Frames()
        let row = DateRow(layout: AnyLayout(layout), frames: frames).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 1000))
        let host = UIHostingController(rootView: row.ignoresSafeArea().environment(\.dynamicTypeSize, typeSize))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        return frames.all
    }

    /// SwiftUI's own row says where each alignment puts the items.
    func testOneLineStandsAsAnHStackOfTheSameAlignmentDoes() {
        for typeSize in [DynamicTypeSize.large, .accessibility5] {
            for (name, alignment) in [("top", VerticalAlignment.top), ("center", .center), ("bottom", .bottom), ("first baseline", .firstTextBaseline)] {
                let stack = frames(HStackLayout(alignment: alignment, spacing: 6), typeSize: typeSize, width: 2000)
                let flow = frames(PLFlowLayout(alignment: alignment, spacing: 6), typeSize: typeSize, width: 2000)
                XCTAssertEqual(flow.count, 4, "the row reported no frames, so this compared nothing")
                XCTAssertGreaterThan(stack[0].height - stack[3].height, 1.5, "every item is as tall as the next, so no alignment shows")
                for (item, expected) in zip(flow, stack) {
                    XCTAssertEqual(item.minY, expected.minY, accuracy: 0.5, "\(name) at \(typeSize): an item stands at another height than in an HStack")
                    XCTAssertEqual(item.minX, expected.minX, accuracy: 0.5, "\(name) at \(typeSize): an item starts at another place than in an HStack")
                }
            }
        }
    }

    /// The second line's items line up among themselves, under a first line as tall as its tallest item.
    func testEachLineOfAWrappedRowIsCentred() {
        for (typeSize, width) in [(DynamicTypeSize.large, CGFloat(170)), (.accessibility5, 520)] {
            let items = frames(PLFlowLayout(alignment: .center, spacing: 6, lineSpacing: 6), typeSize: typeSize, width: width)
            guard items.count == 4 else { return XCTFail("the row reported \(items.count) frames") }
            XCTAssertEqual(items.map { $0.minX == 0 }, [true, false, true, false], "\(typeSize): the row does not break after its second badge")
            XCTAssertEqual(items[2].minY, items[0].maxY + 6, accuracy: 0.5, "\(typeSize): the second line does not start under the first")
            XCTAssertGreaterThan(items[2].height - items[3].height, 1.5, "\(typeSize): the chevron is as tall as the badge, so no alignment shows")
            XCTAssertEqual(items[3].midY, items[2].midY, accuracy: 0.5, "\(typeSize): the chevron is not level with the badge's middle")
        }
    }
}
