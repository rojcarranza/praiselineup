// Moved from ios/README.md, where this suite was described (README line 99):
//
// the app shows the PraiseLineup lockup and every theme's app icon exists with light and tinted versions that App
// Store upload accepts, the default theme sets the main icon and the others are alternate icons listed in the build
// (`AppIconAndLogoTests`)

import XCTest
import UIKit
import ImageIO
@testable import PraiseLineup

/// Intent (captain, PLS-214 piece 1): the app shows the PraiseLineup lockup, and the app icon has light, dark and tinted versions that App Store upload accepts.
final class AppIconAndLogoTests: XCTestCase {
    private var catalog: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("PraiseLineup/Assets.xcassets")
    }

    func testBothLockupsAreTheWidePraiseLineupLockup() throws {
        for name in ["Logo", "LogoReversed"] {
            let image = try XCTUnwrap(UIImage(named: name, in: .main, compatibleWith: nil), name)
            // The delivered Praise Lineup lockup is 682 x 124; the old one-word lockups were not this shape.
            XCTAssertEqual(image.size.width / image.size.height, 682.0 / 124.0, accuracy: 0.02, name)
        }
    }

    /// Intent (captain, PLS-455 piece 2: the app icon follows the selected theme; the main icon is the Volt icon): every theme names an icon
    /// that exists with a light and a tinted version that App Store upload accepts, the default theme sets the main icon, every other
    /// theme's icon is an alternate icon of the build, and each theme's tile picture exists.
    func testEveryThemeSetsAnIconThatExistsAndTheDefaultSetsTheMainOne() throws {
        XCTAssertEqual(PLLightTheme.resolved(PLLightTheme.defaultID).appIcon, "AppIcon", "the main icon belongs to the default theme")
        XCTAssertEqual(Set(PLLightTheme.all.map(\.appIcon)).count, PLLightTheme.all.count, "two themes share an icon")
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any]
        for theme in PLLightTheme.all {
            let set = catalog.appendingPathComponent("\(theme.appIcon).appiconset")
            let data = try Data(contentsOf: set.appendingPathComponent("Contents.json"))
            let images = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["images"] as? [[String: Any]], theme.id)
            var looks = Set<String>()
            for entry in images {
                looks.insert((entry["appearances"] as? [[String: String]])?.first?["value"] ?? "light")
                let file = try XCTUnwrap(entry["filename"] as? String)
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(set.appendingPathComponent(file) as CFURL, nil), file)
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), file)
                XCTAssertEqual(image.width, 1024, file)
                XCTAssertEqual(image.height, 1024, file)
                // App Store upload refuses an icon with an alpha channel.
                XCTAssertTrue([.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo), "\(file) has alpha \(image.alphaInfo)")
            }
            XCTAssertTrue(looks.isSuperset(of: ["light", "tinted"]), "\(theme.appIcon) lacks a light or tinted version")
            if theme.id == PLLightTheme.defaultID {
                XCTAssertNil(theme.alternateIconName)
            } else {
                XCTAssertEqual(theme.alternateIconName, theme.appIcon)
                XCTAssertNotNil(alternates?[theme.appIcon], "\(theme.appIcon) is not an alternate icon of the build")
            }
            XCTAssertNotNil(UIImage(named: theme.iconTileImage), theme.iconTileImage)
        }
    }

    /// Intent (captain, PLS-214 piece 2): the logos in the app are the ones the design system delivers, so a new export cannot leave them behind.
    func testAppLogosAreByteIdenticalToTheDeliveredLockups() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let delivered = root.appendingPathComponent("design-system/delivered/assets/logos")
        let catalog = root.appendingPathComponent("ios/PraiseLineup/Assets.xcassets")
        let pairs = [("Logo.imageset/logo.svg", "praise-lineup-lockup.svg"), ("LogoReversed.imageset/logo-reversed.svg", "praise-lineup-lockup-reversed.svg")]
        for (app, design) in pairs {
            XCTAssertEqual(try Data(contentsOf: catalog.appendingPathComponent(app)), try Data(contentsOf: delivered.appendingPathComponent(design)), app)
        }
    }
}
