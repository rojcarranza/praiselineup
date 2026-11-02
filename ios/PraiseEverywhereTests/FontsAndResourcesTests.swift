import XCTest
import UIKit
@testable import PraiseEverywhere

/// Intent (captain, PRE-9 piece 1): bundle the full Figtree family and Newsreader with their OFL texts, as the design readme asks.
final class FontsAndResourcesTests: XCTestCase {
    func testEveryFaceTheTypeStylesUseIsBundledAndRegistered() {
        for family in [PETypeToken.Family.sans, .display, .mono] {
            for weight in [400, 500, 600, 700] {
                for italic in [false, true] where family == .display || !italic {
                    let name = PEFont.faceName(family: family, weight: weight, italic: italic)
                    XCTAssertNotNil(UIFont(name: name, size: 17), "\(name) is not registered")
                }
            }
        }
    }

    func testFigtreeWeightsAreGenuinelyDifferentFaces() throws {
        // The delivered woff2 held one weight; the bundled TTFs must be four real weights.
        let weights = ["Figtree-Regular", "Figtree-Medium", "Figtree-SemiBold", "Figtree-Bold"].map { name -> CGFloat in
            let traits = UIFontDescriptor(fontAttributes: [.name: name]).object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
            return (traits?[.weight] as? CGFloat) ?? 0
        }
        XCTAssertEqual(weights, weights.sorted())
        XCTAssertEqual(Set(weights).count, 4, "weights \(weights)")
    }

    func testOFLTextsShipInTheApp() throws {
        for family in ["figtree", "newsreader", "jetbrainsmono", "bricolagegrotesque"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: "OFL-\(family)", withExtension: "txt"), family)
            let text = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE Version 1.1"), family)
            XCTAssertTrue(text.contains("Copyright"), family)
        }
    }
}
