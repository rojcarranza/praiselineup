// and every light theme's text pairs, and dark mode's danger colour, at 4.5:1 (`LightThemeReadabilityTests`)

import XCTest

@testable import PraiseLineup

/// Intent (captain, PLS-455): the light themes must be joyful "without compromising the readability". Every light theme keeps each text
/// pair at WCAG 2's 4.5:1 and the ready mark at 3:1; a theme added later is held to the same pairs with no change here.
final class LightThemeReadabilityTests: XCTestCase {
    private func luminance(_ c: PLColorValue) -> Double {
        func channel(_ v: Int) -> Double {
            let s = Double(v) / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    private func contrast(_ a: PLColorValue, _ b: PLColorValue) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Text token on its background token: where the app draws one on the other.
    private static let textPairs: [(text: String, on: String)] = [
        ("text-primary", "bg-app"), ("text-primary", "surface-card"), ("text-primary", "surface-sunken"), ("text-primary", "surface-tint"),
        ("text-secondary", "bg-app"), ("text-secondary", "surface-card"), ("text-secondary", "surface-sunken"), ("text-secondary", "surface-tint"),
        ("accent", "bg-app"), ("accent", "surface-card"), ("accent", "surface-sunken"), ("accent", "surface-tint"),
        ("text-link", "bg-app"), ("chord", "surface-card"),
        // Stage mode draws on bg-app (PLS-666): chords, lyrics and the page number, Next label and arrow.
        ("chord", "bg-app"), ("lyric", "bg-app"), ("text-secondary", "surface-raised"),
        ("text-on-accent", "accent-fill"),
        ("accent-soft-text", "accent-soft"),
        ("note", "note-bg"), ("warning-soft-text", "warning-soft"),
        ("danger", "bg-app"), ("danger", "surface-card"), ("danger-soft-text", "danger-soft"),
    ]

    func testEveryLightThemeKeepsItsTextPairsAt45To1() {
        for theme in DesignTokens.lightThemes {
            for pair in Self.textPairs {
                let ratio = contrast(theme.colors[pair.text]!, theme.colors[pair.on]!)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(theme.name): \(pair.text) on \(pair.on) is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    func testEveryLightThemeKeepsTheReadyMarkAt3To1() {
        for theme in DesignTokens.lightThemes {
            for token in ["ready", "accent-bright", "success"] {
                let ratio = contrast(theme.colors[token]!, theme.colors["surface-card"]!)
                XCTAssertGreaterThanOrEqual(ratio, 3, "\(theme.name): \(token) on surface-card is \(String(format: "%.2f", ratio)):1")
            }
        }
    }

    /// Intent: every red text, such as Delete my account, reads at 4.5:1 in dark mode too: on the page, on a card and on a sheet. The
    /// white glyph on a row's danger tile keeps 4.5:1 too, so the lighter red never becomes that tile.
    func testDarkModeKeepsTheDangerColourAt4_5To1() {
        for ground in ["bg-app", "surface-card", "surface-raised"] {
            let ratio = contrast(DesignTokens.dark["danger"]!, DesignTokens.dark[ground]!)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "danger on \(ground) is \(String(format: "%.2f", ratio)):1")
        }
        let tile = contrast(PLRowTile.danger.glyph(dark: true), PLRowTile.danger.tile(dark: true))
        XCTAssertGreaterThanOrEqual(tile, 4.5, "the glyph on the danger tile is \(String(format: "%.2f", tile)):1")
    }

    func testDarkModeDoesNotChangeWithTheTheme() {
        defer { PLLightThemeState.shared.id = PLLightTheme.defaultID }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        let before = PLColor.allAliases.map { UIColor($0.color).resolvedColor(with: dark) }
        for theme in DesignTokens.lightThemes {
            PLLightThemeState.shared.id = theme.id
            XCTAssertEqual(PLColor.allAliases.map { UIColor($0.color).resolvedColor(with: dark) }, before, theme.name)
        }
    }
}
