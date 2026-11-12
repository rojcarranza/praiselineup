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
            // The delivered Praise Lineup lockup is 682 x 124; the old one-word lockups were not this shape.
            XCTAssertEqual(image.size.width / image.size.height, 682.0 / 124.0, accuracy: 0.02, name)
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

    /// Intent (PLS-260, captain: two icon tiles, volt as delivered, free for everyone): the volt icon is registered as an alternate
    /// icon, is square and opaque, has a tinted version, and the tiles name icons that exist.
    func testVoltIsAnOpaqueSquareAlternateIconTheSettingsTilesCanName() throws {
        let volt = appIconSet.deletingLastPathComponent().appendingPathComponent("AppIconVolt.appiconset")
        let data = try Data(contentsOf: volt.appendingPathComponent("Contents.json"))
        let images = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["images"] as? [[String: Any]])
        XCTAssertEqual(images.count, 2)
        for entry in images {
            let file = try XCTUnwrap(entry["filename"] as? String)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(volt.appendingPathComponent(file) as CFURL, nil), file)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), file)
            XCTAssertEqual(image.width, 1024, file)
            XCTAssertEqual(image.height, 1024, file)
            XCTAssertTrue([.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo), file)
        }
        // The built app lists the alternate icon for iPhone and iPad.
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any]
        XCTAssertNotNil(alternates?[PLAppIcon.volt.alternateName ?? ""], "AppIconVolt is not an alternate icon of the build")
        XCTAssertEqual(PLAppIcon(alternateName: nil), .standard)
        XCTAssertEqual(PLAppIcon(alternateName: "AppIconVolt"), .volt)
        XCTAssertNil(PLAppIcon.standard.alternateName)
        for icon in PLAppIcon.allCases { XCTAssertNotNil(UIImage(named: icon.tileImage), icon.tileImage) }
    }

    /// Intent (PLS-260): a Dutch person reads the icon picker in Dutch; Volt is a name and stays Volt. English shows the source.
    func testTheIconPickerReadsInDutch() throws {
        let nl = try XCTUnwrap(Bundle.main.path(forResource: "nl", ofType: "lproj").flatMap(Bundle.init(path:)))
        XCTAssertEqual(nl.localizedString(forKey: "App icon", value: nil, table: nil), "App-icoon")
        XCTAssertEqual(nl.localizedString(forKey: "Standard", value: nil, table: nil), "Standaard")
        XCTAssertEqual(String(format: nl.localizedString(forKey: "%@ icon", value: nil, table: nil), "Volt"), "Icoon Volt")
        XCTAssertEqual(PLAppIcon.standard.title, "Standard")
        XCTAssertEqual(PLAppIcon.volt.title, "Volt")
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
