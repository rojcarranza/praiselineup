// a name of a few words, such as a group's on its source button, keeps one line in the width it asked for (`WholeWordsTests`)

import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (issue #1260, the SourceFilter page): "the buttons go onto as few lines as keep each name whole". The buttons' line gives each button
/// the width it asked for, less its tile and padding, which can come out a hair under the words' own: at an accessibility text size New Life
/// Church then broke onto a second line, over the edges of a button one line tall.
@MainActor
final class WholeWordsTests: XCTestCase {
    func testANameKeepsItsLineInTheWidthItAskedFor() {
        for name in ["New Life Church", "The Wanderers", "Sunday Evening Band"] {
            for typeSize in DynamicTypeSize.allCases where typeSize.isAccessibilitySize {
                for tile in stride(from: CGFloat(24), through: 54, by: 1) {
                    let button = HStack(spacing: 6) {
                        Color.clear.frame(width: tile, height: tile)
                        PLWholeWords(name).font(PLFont.sans(500, 14, relativeTo: .subheadline))
                    }
                    .padding(.leading, 7).padding(.trailing, 11).environment(\.dynamicTypeSize, typeSize)
                    let asked = drawnSize(button, scale: 3, in: CGSize(width: 2000, height: 2000))
                    let given = drawnSize(button, scale: 3, in: asked)
                    XCTAssertEqual(given.width, asked.width, accuracy: 1, "\(name) at \(typeSize) beside a tile of \(tile) breaks onto another line")
                    XCTAssertEqual(given.height, asked.height, accuracy: 1, "\(name) at \(typeSize) beside a tile of \(tile) grew taller")
                }
            }
        }
    }
}
