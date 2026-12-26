// the marks on Settings' sign-in rows: Apple's logo and Google's G in the colours, and on the grounds, their owners allow
// (`SignInTileTests`)

import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (issue #1269): "show the Apple icon on the Sign in with Apple row and the Google icon on the Link Google sign-in row, following
/// each brand's guidelines." The expected colours are typed from those guidelines: Apple's logo is black or white only (Human Interface
/// Guidelines, Sign in with Apple), and Google's G keeps its standard colours on Google's light or dark ground, inside its edge (Google
/// Identity, Sign in with Google branding guidelines).
@MainActor final class SignInTileTests: XCTestCase {
    private typealias Pixel = [Int]

    func testApplesLogoIsWhiteOnBlackAndBlackOnWhiteInDarkMode() throws {
        for (dark, ground, logo) in [(false, [0, 0, 0], [255, 255, 255]), (true, [255, 255, 255], [0, 0, 0])] {
            let tile = try pixels(of: .apple, dark: dark)
            XCTAssertEqual(at(tile, 4, 15), ground, "the ground, dark mode \(dark)")
            XCTAssertEqual(at(tile, 15, 17), logo, "the logo, dark mode \(dark)")
            XCTAssertEqual(tile.joined().filter { ($0.max() ?? 0) - ($0.min() ?? 0) > 2 }.count, 0, "coloured pixels, dark mode \(dark)")
        }
    }

    func testGooglesGKeepsItsColoursOnGooglesOwnGround() throws {
        for (dark, ground, edge) in [(false, [255, 255, 255], [0x74, 0x77, 0x75]), (true, [0x13, 0x13, 0x14], [0x8E, 0x91, 0x8F])] {
            let tile = try pixels(of: .google, dark: dark)
            XCTAssertEqual(at(tile, 0.5, 15), edge, "the edge, dark mode \(dark)")
            XCTAssertEqual(at(tile, 4, 15), ground, "the ground, dark mode \(dark)")
            // The asset catalog draws the dark picture's #131314 as #131313, one level the eye cannot see.
            let corner = at(tile, 8, 8)
            XCTAssertTrue(zip(corner, ground).allSatisfy { abs($0 - $1) <= 1 }, "the corner of the G's own picture is \(corner), dark mode \(dark)")
            let hues = tile.joined().compactMap(hue)
            for (name, range) in [("red", 0..<20), ("yellow", 40..<55), ("green", 130..<160), ("blue", 205..<225)] {
                XCTAssertGreaterThan(hues.filter(range.contains).count, 20, "\(name) pixels in the G, dark mode \(dark)")
            }
        }
    }

    /// A strong colour's hue in degrees; nil for a grey, a near-black or a pale blend with the ground.
    private func hue(_ pixel: Pixel) -> Int? {
        var (hue, saturation, brightness) = (CGFloat.zero, CGFloat.zero, CGFloat.zero)
        UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        return saturation > 0.6 && brightness > 0.6 ? Int(hue * 360) : nil
    }

    private let scale: CGFloat = 3

    /// The pixel at a place in points from the tile's top left corner.
    private func at(_ picture: [[Pixel]], _ x: CGFloat, _ y: CGFloat) -> Pixel { picture[Int(y * scale)][Int(x * scale)] }

    /// The tile's rows of pixels at three to the point, clear pixels as black.
    private func pixels(of brand: PLSignInBrand, dark: Bool) throws -> [[Pixel]] {
        let view = PLSignInTile(brand: brand).environment(\.colorScheme, dark ? .dark : .light)
        let picture = try XCTUnwrap(cpuPicture(of: view, scale: scale), "the tile rendered no picture")
        let (width, height) = (picture.width, picture.height)
        XCTAssertEqual([width, height], [90, 90], "the tile is 30 points square, the size of the other row tiles")
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { y in (0..<width).map { x in (0..<3).map { Int(bytes[(y * width + x) * 4 + $0]) } } }
    }
}
