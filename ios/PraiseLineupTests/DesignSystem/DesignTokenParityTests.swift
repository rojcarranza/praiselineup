// token parity against the CSS (including each light theme in `themes.css`)

import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (captain, PRE-9 piece 1): "A test fails if any colour, size or timing in the app differs from the delivered token files."
/// Reads design-system/delivered/tokens/*.css itself and compares it with DesignTokens and with the colours the app resolves.
final class DesignTokenParityTests: XCTestCase {
    // MARK: CSS reading

    private struct CSS {
        var root: [String: String] = [:]
        var dark: [String: String] = [:]
    }

    private static let tokensDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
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

    /// The light themes in themes.css, in file order: the theme's id, its declared values, and whether it also holds :root.
    private func readThemes() throws -> [(id: String, values: [String: String], isDefault: Bool)] {
        var text = try String(contentsOf: Self.tokensDir.appendingPathComponent("themes.css"), encoding: .utf8)
        text = text.replacingOccurrences(of: "/\\*[\\s\\S]*?\\*/", with: "", options: .regularExpression)
        let blocks = try NSRegularExpression(pattern: "([^{}]+)\\{([^{}]*)\\}")
        let id = try NSRegularExpression(pattern: "data-light-theme=\"(\\w+)\"")
        let decl = try NSRegularExpression(pattern: "--([\\w-]+)\\s*:\\s*([^;]+);")
        var themes: [(id: String, values: [String: String], isDefault: Bool)] = []
        for m in blocks.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let selector = String(text[Range(m.range(at: 1), in: text)!])
            let body = String(text[Range(m.range(at: 2), in: text)!])
            guard let i = id.firstMatch(in: selector, range: NSRange(selector.startIndex..., in: selector)) else { continue }
            var values: [String: String] = [:]
            for d in decl.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                values[String(body[Range(d.range(at: 1), in: body)!])] = String(body[Range(d.range(at: 2), in: body)!]).trimmingCharacters(in: .whitespaces)
            }
            themes.append((String(selector[Range(i.range(at: 1), in: selector)!]), values, selector.contains(":root")))
        }
        return themes
    }

    private func color(_ value: String, lookup: (String) -> String?) -> PLColorValue? {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v.hasPrefix("#"), v.count == 7, let h = Int(v.dropFirst(), radix: 16) { return PLColorValue((h >> 16) & 255, (h >> 8) & 255, h & 255, 1) }
        if v.hasPrefix("rgba(") {
            let parts = v.dropFirst(5).dropLast().split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces))! }
            return PLColorValue(Int(parts[0]), Int(parts[1]), Int(parts[2]), parts[3])
        }
        if v.hasPrefix("var(--"), let ref = lookup(String(v.dropFirst(6).dropLast())) { return color(ref, lookup: lookup) }
        return nil
    }

    private func px(_ v: String) -> Double? { Double(v.replacingOccurrences(of: "px", with: "").replacingOccurrences(of: "ms", with: "")) }

    private func assertColor(_ got: UIColor, _ want: PLColorValue, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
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
        let themes = try readThemes()
        defer { PLLightThemeState.shared.id = PLLightTheme.defaultID }
        XCTAssertEqual(PLColor.allAliases.map(\.name).count, Set(DesignTokens.light.keys).count)
        XCTAssertEqual(Set(PLColor.allAliases.map(\.name)), Set(DesignTokens.light.keys), "every alias has a typed accessor")
        for theme in themes {
            PLLightThemeState.shared.id = theme.id
            // A theme's light values are colors.css's light values with the theme's own on top.
            let lightCSS = css.root.merging(theme.values) { _, theme in theme }
            let lightLookup: (String) -> String? = { lightCSS[$0] }
            for (name, swiftUIColor) in PLColor.allAliases {
                let ui = UIColor(swiftUIColor)
                let light = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
                let dark = ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
                assertColor(light, color(lightCSS[name]!, lookup: lightLookup)!, "\(theme.id) light \(name)")
                // Dark mode ignores the theme.
                assertColor(dark, color(css.dark[name] ?? css.root[name]!, lookup: darkLookup)!, "\(theme.id) dark \(name)")
            }
        }
    }

    // Intent (PLS-455): themes are data. DesignTokens.lightThemes lists exactly the blocks of themes.css, in order, with one default.
    func testLightThemesMatchThemesCSS() throws {
        let css = try read("colors.css")
        let themes = try readThemes()
        XCTAssertEqual(DesignTokens.lightThemes.map(\.id), themes.map(\.id))
        XCTAssertEqual(themes.filter(\.isDefault).count, 1)
        XCTAssertEqual(PLLightTheme.defaultID, themes.first(where: \.isDefault)?.id)
        for (token, theme) in zip(DesignTokens.lightThemes, themes) {
            XCTAssertEqual(token.name, theme.values["theme-name"], theme.id)
            XCTAssertEqual(token.appIcon, theme.values["theme-icon"], theme.id)
            let lightCSS = css.root.merging(theme.values) { _, theme in theme }
            for name in theme.values.keys where name != "theme-name" && name != "theme-icon" && name != "shadow-accent" {
                XCTAssertEqual(token.colors[name], color(lightCSS[name]!) { lightCSS[$0] }, "\(theme.id) \(name)")
            }
            XCTAssertEqual(Set(token.colors.keys), Set(DesignTokens.light.keys), "\(theme.id) holds every light alias")
            // The glow under the main button, read from the theme's own --shadow-accent.
            let value = try XCTUnwrap(theme.values["shadow-accent"], theme.id)
            let layer = try NSRegularExpression(pattern: "(-?\\d+)(?:px)?\\s+(-?\\d+)(?:px)?\\s+(\\d+)(?:px)?\\s*(?:(-?\\d+)(?:px)?\\s+)?rgba\\(([^)]*)\\)")
            let matches = layer.matches(in: value, range: NSRange(value.startIndex..., in: value))
            XCTAssertEqual(token.accentShadow.count, matches.count, "\(theme.id) shadow-accent")
            for (l, m) in zip(token.accentShadow, matches) {
                func g(_ i: Int) -> String? { Range(m.range(at: i), in: value).map { String(value[$0]) } }
                XCTAssertEqual(
                    [Double(l.x), Double(l.y), Double(l.blur), Double(l.spread)], [Double(g(1)!)!, Double(g(2)!)!, Double(g(3)!)!, Double(g(4) ?? "0")!],
                    "\(theme.id) shadow-accent")
                let rgba = g(5)!.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces))! }
                XCTAssertEqual(l.color, PLColorValue(Int(rgba[0]), Int(rgba[1]), Int(rgba[2]), rgba[3]), "\(theme.id) shadow-accent")
            }
        }
        // tokens.json carries the same themes for the design system's own tools; it must not drift from themes.css.
        let json =
            try JSONSerialization.jsonObject(with: Data(contentsOf: Self.tokensDir.deletingLastPathComponent().appendingPathComponent("tokens.json")))
            as! [String: Any]
        let listed = try XCTUnwrap(json["lightThemes"] as? [[String: Any]])
        XCTAssertEqual(listed.map { $0["id"] as? String }, themes.map(\.id))
        for (entry, theme) in zip(listed, themes) {
            XCTAssertEqual(entry["name"] as? String, theme.values["theme-name"], theme.id)
            XCTAssertEqual(entry["icon"] as? String, theme.values["theme-icon"], theme.id)
            let light = try XCTUnwrap(entry["light"] as? [String: String], theme.id)
            XCTAssertEqual(light, theme.values.filter { $0.key != "theme-name" && $0.key != "theme-icon" }, "\(theme.id) in tokens.json")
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
        XCTAssertEqual(Double(PLMotion.base) * 1000, DesignTokens.durationsMs["dur-base"]!, accuracy: 0.001)
        XCTAssertEqual(PLLayout.hitMin, 44)
        XCTAssertEqual(PLLayout.hitStage, 64)
        XCTAssertEqual(PLRadius.card, PLRadius.lg)
        XCTAssertEqual(Double(PLSpace.s6), px(css["space-6"]!))
    }

    func testShadowsMatchSpacingCSS() throws {
        let css = try read("spacing.css").root
        let layer = try NSRegularExpression(pattern: "(-?\\d+)(?:px)?\\s+(-?\\d+)(?:px)?\\s+(\\d+)(?:px)?\\s*(?:(-?\\d+)(?:px)?\\s+)?rgba\\(([^)]*)\\)")
        for shadow in PLShadow.allCases {
            let value = try XCTUnwrap(css[shadow.rawValue], shadow.rawValue)
            let matches = layer.matches(in: value, range: NSRange(value.startIndex..., in: value))
            XCTAssertEqual(shadow.layers.count, matches.count, shadow.rawValue)
            for (l, m) in zip(shadow.layers, matches) {
                func g(_ i: Int) -> String? { Range(m.range(at: i), in: value).map { String(value[$0]) } }
                XCTAssertEqual(Double(l.x), Double(g(1)!))
                XCTAssertEqual(Double(l.y), Double(g(2)!))
                XCTAssertEqual(Double(l.blur), Double(g(3)!))
                XCTAssertEqual(Double(l.spread), Double(g(4) ?? "0")!)
                let rgba = g(5)!.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces))! }
                XCTAssertEqual(l.color, PLColorValue(Int(rgba[0]), Int(rgba[1]), Int(rgba[2]), rgba[3]), shadow.rawValue)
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
        XCTAssertEqual(Set(PLText.allCases.map(\.rawValue)), Set(DesignTokens.types.keys), "every type token has a PLText style")
        XCTAssertEqual(DesignTokens.chart["chart-size"], px(css["chart-size"]!))
        XCTAssertEqual(DesignTokens.chart["chart-size-min"], px(css["chart-size-min"]!))
        XCTAssertEqual(DesignTokens.chart["chart-stage-size"], px(css["chart-stage-size"]!))
        XCTAssertEqual(DesignTokens.chart["chord-scale"], Double(css["chord-scale"]!.split(separator: " ")[0]))
        XCTAssertEqual(DesignTokens.chart["chord-weight"], Double(css["chord-weight"]!))
    }
}
