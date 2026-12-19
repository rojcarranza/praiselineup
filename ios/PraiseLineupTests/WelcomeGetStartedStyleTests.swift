import XCTest

@testable import PraiseLineup

/// Intent (PLS-214 piece 4, the captain's words: "Get started button: white with black words now; lime with dark green words in the design"):
/// Welcome's Get started button is lime with dark green words, and the words stay readable on the fill.
final class WelcomeGetStartedStyleTests: XCTestCase {
    private func luminance(_ v: PLColorValue) -> Double {
        func lin(_ c: Double) -> Double {
            let x = c / 255
            return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(Double(v.r)) + 0.7152 * lin(Double(v.g)) + 0.0722 * lin(Double(v.b))
    }

    func testFillIsLimeAndWordsAreDarkGreen() throws {
        let fill = try XCTUnwrap(DesignTokens.palette[WelcomeGetStartedStyle.fill])
        let text = try XCTUnwrap(DesignTokens.palette[WelcomeGetStartedStyle.text])
        XCTAssertEqual(fill, PLColorValue(200, 245, 66, 1), "the design's volt")
        XCTAssertGreaterThan(fill.g, fill.b, "the fill is a lime green, not white")
        XCTAssertLessThan(luminance(text), 0.05, "the words are dark green")
        let ratio = (luminance(fill) + 0.05) / (luminance(text) + 0.05)
        XCTAssertGreaterThanOrEqual(ratio, 4.5)
    }
}
