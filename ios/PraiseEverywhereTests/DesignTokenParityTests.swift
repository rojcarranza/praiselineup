import XCTest
import UIKit
import SwiftUI
@testable import PraiseEverywhere

/// Intent (captain, PRE-9 piece 1): "A test fails if any colour, size or timing in the app differs from the delivered token files."
/// Reads design-system/delivered/tokens/*.css itself and compares it with DesignTokens and with the colours the app resolves.
final class DesignTokenParityTests: XCTestCase {
    // MARK: CSS reading

    private struct CSS {
        var root: [String: String] = [:]
        var dark: [String: String] = [:]
    }

    private static let tokensDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("design-system/delivered/tokens")

    private func read(_ file: String) throws -> CSS {
        var text = try String(contentsOf: Self.tokensDir.appendingPathComponent(file), encoding: .utf8)
        text = text.replacingOccurrences(of: "/\\*[\\s\\S]*?\\*/", with: "", options: .regularExpression)
        var css = CSS()
        let blocks = try NSRegularExpression(pattern: "([^{}]+)\\{([^{}]*)\\}")
        let decl = try NSRegularExpression(pattern: "--([\\w-]+)\\s*:\\s*([^;]+);")
        for m in blocks.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let selector = String(text[Range(m.range(at: 1), in: text)!])
            let body = String(text[Range(m.range(at: 2), in: text)!])
            for d in decl.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                let name = String(body[Range(d.range(at: 1), in: body)!])
                let value = String(body[Range(d.range(at: 2), in: body)!]).trimmingCharacters(in: .whitespaces)
                if selector.contains("data-theme=\"dark\"") { css.dark[name] = value } else if selector.contains(":root") { css.root[name] = value }
            }
        }
        return css
    }

    private func color(_ value: String, lookup: (String) -> String?) -> PEColorValue? {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v.hasPrefix("#"), v.count == 7, let h = Int(v.dropFirst(), radix: 16) { return PEColorValue((h >> 16) & 255, (h >> 8) & 255, h & 255, 1) }
        if v.hasPrefix("rgba(") {
            let parts = v.dropFirst(5).dropLast().split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces))! }
            return PEColorValue(Int(parts[0]), Int(parts[1]), Int(parts[2]), parts[3])
        }
        if v.hasPrefix("var(--"), let ref = lookup(String(v.dropFirst(6).dropLast())) { return color(ref, lookup: lookup) }
        return nil
    }

    private func px(_ v: String) -> Double? { Double(v.replacingOccurrences(of: "px", with: "").replacingOccurrences(of: "ms", with: "")) }

    private func assertColor(_ got: UIColor, _ want: PEColorValue, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        got.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(Int((r * 255).rounded()), want.r, "\(name) red", file: file, line: line)
        XCTAssertEqual(Int((g * 255).rounded()), want.g, "\(name) green", file: file, line: line)
        XCTAssertEqual(Int((b * 255).rounded()), want.b, "\(name) blue", file: file, line: line)
        XCTAssertEqual(Double(a), want.a, accuracy: 0.005, "\(name) alpha", file: file, line: line)
    }

    // MARK: Colours

    func testPaletteAndAliasesMatchColorsCSS() throws {
        let css = try read("colors.css")
        let rampPrefixes = ["green", "sprout", "linen", "night", "dawn", "red", "sky", "shout", "string"]
        let palette = css.root.filter { k, v in v.hasPrefix("#") && rampPrefixes.contains(String(k.split(separator: "-")[0])) }
        XCTAssertEqual(Set(DesignTokens.palette.keys), Set(palette.keys), "palette names")
        for (name, value) in palette { XCTAssertEqual(DesignTokens.palette[name], color(value) { _ in nil }, name) }

        let aliases = css.root.filter { palette[$0.key] == nil }
        XCTAssertEqual(Set(DesignTokens.light.keys), Set(aliases.keys), "light alias names")
        XCTAssertEqual(Set(DesignTokens.dark.keys), Set(aliases.keys), "dark alias names")
        let lightLookup: (String) -> String? = { css.root[$0] }
        let darkLookup: (String) -> String? = { css.dark[$0] ?? css.root[$0] }
        for name in aliases.keys {
            let light = color(css.root[name]!, lookup: lightLookup)
            let dark = color(css.dark[name] ?? css.root[name]!, lookup: darkLookup)
            XCTAssertNotNil(light, name)
            XCTAssertEqual(DesignTokens.light[name], light, "light \(name)")
            XCTAssertEqual(DesignTokens.dark[name], dark, "dark \(name)")
        }
    }

    func testEveryColourTheAppResolvesMatchesTheCSSInLightAndDark() throws {
        let css = try read("colors.css")
        let darkLookup: (String) -> String? = { css.dark[$0] ?? css.root[$0] }
        let typed = PEColor.allAliases
        XCTAssertEqual(Set(typed.map(\.name)), Set(DesignTokens.light.keys), "every alias has a typed accessor")
        for (name, swiftUIColor) in typed {
            let ui = UIColor(swiftUIColor)
            let light = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            let dark = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            assertColor(light, color(css.root[name]!) { css.root[$0] }!, "light \(name)")
            assertColor(dark, color(css.dark[name] ?? css.root[name]!, lookup: darkLookup)!, "dark \(name)")
        }
    }

    // MARK: Sizes, radii, motion, shadows

    func testSpacingRadiiSizesAndMotionMatchSpacingCSS() throws {
        let css = try read("spacing.css").root
        for (name, value) in css {
            if name.hasPrefix("space-") { XCTAssertEqual(Double(DesignTokens.spacing[name] ?? -1), px(value), name) }
            if name.hasPrefix("radius-"), px(value) != nil { XCTAssertEqual(Double(DesignTokens.radii[name] ?? -1), px(value), name) }
            if name.hasPrefix("dur-") { XCTAssertEqual(DesignTokens.durationsMs[name], px(value), name) }
            if ["screen-margin", "screen-margin-ipad", "hit-min", "hit-stage", "row-height", "tabbar-height", "navbar-height", "press-scale"].contains(name) {
                XCTAssertEqual(Double(DesignTokens.sizes[name] ?? -1), Double(value.replacingOccurrences(of: "px", with: "")), name)
            }
        }
        XCTAssertEqual(DesignTokens.spacing.count, css.keys.filter { $0.hasPrefix("space-") }.count)
        XCTAssertEqual(DesignTokens.durationsMs.count, css.keys.filter { $0.hasPrefix("dur-") }.count)
        // The typed accessors the components use read the same values.
        XCTAssertEqual(Double(PEMotion.base) * 1000, DesignTokens.durationsMs["dur-base"]!, accuracy: 0.001)
        XCTAssertEqual(PELayout.hitMin, 44); XCTAssertEqual(PELayout.hitStage, 64); XCTAssertEqual(PERadius.card, PERadius.lg)
        XCTAssertEqual(Double(PESpace.s6), px(css["space-6"]!))
    }

    func testShadowsMatchSpacingCSS() throws {
        let css = try read("spacing.css").root
        let layer = try NSRegularExpression(pattern: "(-?\\d+)(?:px)?\\s+(-?\\d+)(?:px)?\\s+(\\d+)(?:px)?\\s*(?:(-?\\d+)(?:px)?\\s+)?rgba\\(([^)]*)\\)")
        for shadow in PEShadow.allCases {
            let value = try XCTUnwrap(css[shadow.rawValue], shadow.rawValue)
            let matches = layer.matches(in: value, range: NSRange(value.startIndex..., in: value))
            XCTAssertEqual(shadow.layers.count, matches.count, shadow.rawValue)
            for (l, m) in zip(shadow.layers, matches) {
                func g(_ i: Int) -> String? { Range(m.range(at: i), in: value).map { String(value[$0]) } }
                XCTAssertEqual(Double(l.x), Double(g(1)!)); XCTAssertEqual(Double(l.y), Double(g(2)!)); XCTAssertEqual(Double(l.blur), Double(g(3)!))
                XCTAssertEqual(Double(l.spread), Double(g(4) ?? "0")!)
                let rgba = g(5)!.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces))! }
                XCTAssertEqual(l.color, PEColorValue(Int(rgba[0]), Int(rgba[1]), Int(rgba[2]), rgba[3]), shadow.rawValue)
            }
        }
        XCTAssertEqual(Set(DesignTokens.shadows.keys), Set(css.keys.filter { $0.hasPrefix("shadow-") }))
    }

    // MARK: Type

    func testTypeStylesMatchTypographyCSS() throws {
        let css = try read("typography.css").root
        let shorthand = try NSRegularExpression(pattern: "^(\\d+) (\\d+)px/([\\d.]+)(px)? var\\(--font-(display|sans|mono)\\)$")
        var seen = 0
        for (name, value) in css where name.hasPrefix("type-") {
            guard let m = shorthand.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else { continue }
            func g(_ i: Int) -> String { String(value[Range(m.range(at: i), in: value)!]) }
            let size = Double(g(2))!
            let lineHeight = m.range(at: 4).location == NSNotFound ? Double(g(3))! * size : Double(g(3))!
            let token = try XCTUnwrap(DesignTokens.types[name], name)
            XCTAssertEqual(token.weight, Int(g(1)), name)
            XCTAssertEqual(Double(token.size), size, name)
            XCTAssertEqual(Double(token.lineHeight), lineHeight, accuracy: 0.01, name)
            XCTAssertEqual(token.family.rawValue, g(5), name)
            seen += 1
        }
        XCTAssertEqual(DesignTokens.types.count, seen)
        XCTAssertEqual(Set(PEText.allCases.map(\.rawValue)), Set(DesignTokens.types.keys), "every type token has a PEText style")
        XCTAssertEqual(DesignTokens.chart["chart-size"], px(css["chart-size"]!))
        XCTAssertEqual(DesignTokens.chart["chart-size-min"], px(css["chart-size-min"]!))
        XCTAssertEqual(DesignTokens.chart["chart-stage-size"], px(css["chart-stage-size"]!))
        XCTAssertEqual(DesignTokens.chart["chord-scale"], Double(css["chord-scale"]!.split(separator: " ")[0]))
        XCTAssertEqual(DesignTokens.chart["chord-weight"], Double(css["chord-weight"]!))
    }
}
