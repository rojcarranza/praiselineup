// a colour a person picked themselves: its icon on the tile and its words on the tag read at 4.5:1 or better, whatever the colour

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1270, the approved plan: "Those nine, plus any color you like", and "every pair reads at 4.5:1 or better in light and dark"):
/// the shades the app draws a picked colour with are measured against the design's own surfaces, in light and dark. The nine named colours are
/// measured in `GroupLookTests`.
struct LookContrastTests {
    /// Every fifth value of each channel, both ends included, which is 140,608 colours. PL_EVERY_COLOR=1 takes all 16,777,216, by hand.
    private static let step = ProcessInfo.processInfo.environment["PL_EVERY_COLOR"] == nil ? 5 : 1

    /// Each channel's share of the light it gives (WCAG 2), so a pair costs no powers.
    private static let light: [Double] = (0...255).map {
        let v = Double($0) / 255
        return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    private static func ratio(_ a: CustomLookColor.RGB, _ b: CustomLookColor.RGB) -> Double {
        func luminance(_ c: CustomLookColor.RGB) -> Double { 0.2126 * light[c.red] + 0.7152 * light[c.green] + 0.0722 * light[c.blue] }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// `top` at `share` over `base`, as the screen shows a see-through tint, rounded away from the words so that rounding never helps.
    private static func over(_ top: CustomLookColor.RGB, _ share: Double, _ base: CustomLookColor.RGB) -> CustomLookColor.RGB {
        func channel(_ t: Int, _ b: Int) -> Int { Int((Double(t) * share + Double(b) * (1 - share)).rounded(.up)) }
        return CustomLookColor.RGB(channel(top.red, base.red), channel(top.green, base.green), channel(top.blue, base.blue))
    }

    @Test(arguments: [false, true]) func everyPickedColourReadsOnItsTileAndItsTag(dark: Bool) throws {
        let surfaces = try ["bg-app", "surface-card", "surface-raised", "surface-sunken"].map { name in
            let value = try #require((dark ? DesignTokens.dark : DesignTokens.light)[name])
            return CustomLookColor.RGB(value.r, value.g, value.b)
        }
        let values = Array(stride(from: 0, through: 255, by: Self.step))
        var worst = (tile: Double.infinity, tag: Double.infinity)
        for red in values {
            for green in values {
                for blue in values {
                    let color = CustomLookColor(CustomLookColor.RGB(red, green, blue))
                    let shades = color.shades(dark: dark)
                    let tile = Self.ratio(shades.glyph, shades.solid)
                    // An opaque tag looks the same on every surface.
                    let tag =
                        shades.softOpacity == 1
                        ? Self.ratio(shades.text, shades.soft)
                        : surfaces.map { Self.ratio(shades.text, Self.over(shades.soft, shades.softOpacity, $0)) }.min()!
                    worst = (min(worst.tile, tile), min(worst.tag, tag))
                    guard tile >= 4.5, tag >= 4.5 else {
                        Issue.record("\(color.hex) reads at \(tile) on its tile and \(tag) on its tag")
                        return
                    }
                }
            }
        }
        #expect(worst.tile < 5 && worst.tag < 7.5, "the colours that need a shift are among those measured: \(worst)")
    }

    @Test func aPickedColourUsesTheDesignsOwnGlyph() throws {
        let color = try #require(CustomLookColor(hex: "#c0ffee"))
        for (dark, tokens) in [(false, DesignTokens.light), (true, DesignTokens.dark)] {
            let glyph = try #require(tokens["look-gray-glyph"])
            #expect(color.shades(dark: dark).glyph == CustomLookColor.RGB(glyph.r, glyph.g, glyph.b))
        }
    }
}
