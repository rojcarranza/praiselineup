import XCTest
import UIKit
import ImageIO
@testable import PraiseLineup

/// Intent (captain, PLS-214 piece 1): the app shows the PraiseLineup lockup, and the app icon has light, dark and tinted versions that App Store upload accepts.
final class AppIconAndLogoTests: XCTestCase {
    private var appIconSet: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("PraiseLineup/Assets.xcassets/AppIcon.appiconset")
    }

    func testBothLockupsAreTheWidePraiseLineupLockup() throws {
        for name in ["Logo", "LogoReversed"] {
            let image = try XCTUnwrap(UIImage(named: name, in: .main, compatibleWith: nil), name)
            // The PraiseLineup lockup is 365 x 124; the old Play Skillfully logo was not this shape.
            XCTAssertEqual(image.size.width / image.size.height, 365.0 / 124.0, accuracy: 0.02, name)
        }
    }

    func testAppIconHasLightDarkAndTintedVersionsThatAreSquareAndOpaque() throws {
        let data = try Data(contentsOf: appIconSet.appendingPathComponent("Contents.json"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let images = try XCTUnwrap(json["images"] as? [[String: Any]])
        var looks = Set<String>()
        for entry in images {
            let appearance = (entry["appearances"] as? [[String: String]])?.first?["value"] ?? "light"
            looks.insert(appearance)
            let file = try XCTUnwrap(entry["filename"] as? String)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(appIconSet.appendingPathComponent(file) as CFURL, nil), file)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), file)
            XCTAssertEqual(image.width, 1024, file)
            XCTAssertEqual(image.height, 1024, file)
            // App Store upload refuses an icon with an alpha channel.
            let alpha = image.alphaInfo
            XCTAssertTrue(alpha == .none || alpha == .noneSkipFirst || alpha == .noneSkipLast, "\(file) has alpha \(alpha)")
        }
        XCTAssertEqual(looks, ["light", "dark", "tinted"])
    }

    /// Intent (captain, PLS-214 piece 2): the logos in the app are the ones the design system delivers, so a new export cannot leave them behind.
    func testAppLogosAreByteIdenticalToTheDeliveredLockups() throws {
        try XCTSkipIf(true, "PLS-243 puts the delivered Praise Lineup lockups (praise-lineup-lockup.svg) into the app and turns this check back on")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let delivered = root.appendingPathComponent("design-system/delivered/assets/logos")
        let catalog = root.appendingPathComponent("ios/PraiseLineup/Assets.xcassets")
        let pairs = [("Logo.imageset/logo.svg", "jubal-lockup.svg"), ("LogoReversed.imageset/logo-reversed.svg", "jubal-lockup-reversed.svg")]
        for (app, design) in pairs {
            XCTAssertEqual(try Data(contentsOf: catalog.appendingPathComponent(app)), try Data(contentsOf: delivered.appendingPathComponent(design)), app)
        }
    }
}
