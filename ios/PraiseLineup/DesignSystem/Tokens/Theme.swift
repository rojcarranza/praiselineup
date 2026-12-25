import Domain
import Observation
import SwiftUI
import UIKit

// Everything here reads DesignTokens (generated from the delivered CSS); no literal colours, sizes or timings.

extension PLColorValue {
    var uiColor: UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: CGFloat(a))
    }
    var color: Color { Color(uiColor: uiColor) }
}

/// The light mode theme in use. Themes are data: each is a block in `design-system/delivered/tokens/themes.css`, generated into
/// `DesignTokens.lightThemes`; nothing here names one. A colour read while a view's body runs makes that body redraw when the theme changes.
@Observable
final class PLLightThemeState {
    nonisolated(unsafe) static let shared = PLLightThemeState()
    var id: String = PLLightTheme.defaultID
}

extension PLLightThemeToken {
    /// The name iOS knows the theme's icon by: nil for the main icon (`AppIcon`), the asset set's name for an alternate one.
    var alternateIconName: String? { appIcon == "AppIcon" ? nil : appIcon }
    /// The picture of the icon shown in the theme's tile (`<appIcon>Tile` in the asset catalog).
    var iconTileImage: String { appIcon + "Tile" }
}

enum PLLightTheme {
    static var all: [PLLightThemeToken] { DesignTokens.lightThemes }
    static var defaultID: String { DesignTokens.lightThemes.first { $0.isDefault }!.id }
    /// The theme to use for an id saved on the device, or the default one when it is gone or unknown.
    static func resolved(_ id: String?) -> PLLightThemeToken {
        DesignTokens.lightThemes.first { $0.id == id } ?? DesignTokens.lightThemes.first { $0.isDefault }!
    }
    static var current: PLLightThemeToken { resolved(PLLightThemeState.shared.id) }
}

enum PLColor {
    /// A semantic alias (`--accent`, `--surface-card` ...) that follows light and dark, and the light theme in use.
    static func uiColor(_ name: String) -> UIColor {
        guard let light = PLLightTheme.current.colors[name], let dark = DesignTokens.dark[name] else {
            preconditionFailure("Unknown colour token \(name)")
        }
        return UIColor { $0.userInterfaceStyle == .dark ? dark.uiColor : light.uiColor }
    }

    static func token(_ name: String) -> Color { Color(uiColor: uiColor(name)) }

    /// A ramp colour (`green-600`, `dawn-400` ...); the same in light and dark.
    static func palette(_ name: String) -> Color {
        guard let v = DesignTokens.palette[name] else { preconditionFailure("Unknown palette token \(name)") }
        return v.color
    }

    static var bgApp: Color { token("bg-app") }
    static var bgGrouped: Color { token("bg-grouped") }
    static var surfaceCard: Color { token("surface-card") }
    static var surfaceRaised: Color { token("surface-raised") }
    static var surfaceSunken: Color { token("surface-sunken") }
    static var surfaceTint: Color { token("surface-tint") }
    static var surfaceGlass: Color { token("surface-glass") }
    static var textPrimary: Color { token("text-primary") }
    static var textSecondary: Color { token("text-secondary") }
    static var textTertiary: Color { token("text-tertiary") }
    static var textOnAccent: Color { token("text-on-accent") }
    static var textLink: Color { token("text-link") }
    static var borderSubtle: Color { token("border-subtle") }
    static var borderStrong: Color { token("border-strong") }
    static var separator: Color { token("separator") }
    static var accent: Color { token("accent") }
    /// The fill under a label (`--accent-fill`): main buttons, selected items and row icon tiles, with `textOnAccent` on it.
    static var accentFill: Color { token("accent-fill") }
    static var accentHover: Color { token("accent-hover") }
    static var accentPressed: Color { token("accent-pressed") }
    static var accentSoft: Color { token("accent-soft") }
    static var accentSoftText: Color { token("accent-soft-text") }
    static var focusRing: Color { token("focus-ring") }
    static var chord: Color { token("chord") }
    static var lyric: Color { token("lyric") }
    static var note: Color { token("note") }
    static var noteBg: Color { token("note-bg") }
    static var sectionLabel: Color { token("section-label") }
    static var success: Color { token("success") }
    static var warning: Color { token("warning") }
    static var danger: Color { token("danger") }
    static var info: Color { token("info") }
    static var ready: Color { token("ready") }
    static var overlayScrim: Color { token("overlay-scrim") }
    static var warningSoft: Color { token("warning-soft") }
    static var warningSoftText: Color { token("warning-soft-text") }
    static var dangerSoft: Color { token("danger-soft") }
    static var dangerSoftText: Color { token("danger-soft-text") }
    static var volt: Color { token("volt") }
    static var groupChurch: Color { token("group-church") }
    static var groupChurchLine: Color { token("group-church-line") }
    static var groupBand: Color { token("group-band") }
    static var groupBandLine: Color { token("group-band-line") }
    static var groupMine: Color { token("group-mine") }
    static var groupMineLine: Color { token("group-mine-line") }
    static var surfaceBrand: Color { token("surface-brand") }
    static var textOnBrand: Color { token("text-on-brand") }
    static var accentBright: Color { token("accent-bright") }
    static var live: Color { token("live") }
    static var liveSoft: Color { token("live-soft") }
    static var liveSoftText: Color { token("live-soft-text") }
    static var brandGreen: Color { token("brand-green") }
    static var brandInk: Color { token("brand-ink") }
    static var brandCream: Color { token("brand-cream") }
    static var brandString: Color { token("brand-string") }

    /// Every typed alias above by its CSS name, so the parity test can check each one.
    static var allAliases: [(name: String, color: Color)] {
        [
            ("bg-app", bgApp), ("bg-grouped", bgGrouped), ("surface-card", surfaceCard), ("surface-raised", surfaceRaised),
            ("surface-sunken", surfaceSunken), ("surface-tint", surfaceTint), ("surface-glass", surfaceGlass),
            ("text-primary", textPrimary), ("text-secondary", textSecondary), ("text-tertiary", textTertiary),
            ("text-on-accent", textOnAccent), ("text-link", textLink), ("border-subtle", borderSubtle),
            ("border-strong", borderStrong), ("separator", separator), ("accent", accent), ("accent-fill", accentFill), ("accent-hover", accentHover),
            ("accent-pressed", accentPressed), ("accent-soft", accentSoft), ("accent-soft-text", accentSoftText),
            ("focus-ring", focusRing), ("chord", chord), ("lyric", lyric), ("note", note), ("note-bg", noteBg),
            ("section-label", sectionLabel), ("success", success), ("warning", warning), ("danger", danger),
            ("info", info), ("ready", ready), ("overlay-scrim", overlayScrim), ("warning-soft", warningSoft),
            ("warning-soft-text", warningSoftText), ("danger-soft", dangerSoft), ("danger-soft-text", dangerSoftText), ("volt", volt),
            ("group-church", groupChurch), ("group-church-line", groupChurchLine), ("group-band", groupBand), ("group-band-line", groupBandLine),
            ("group-mine", groupMine), ("group-mine-line", groupMineLine), ("surface-brand", surfaceBrand), ("text-on-brand", textOnBrand),
            ("accent-bright", accentBright), ("live", live), ("live-soft", liveSoft), ("live-soft-text", liveSoftText), ("brand-green", brandGreen),
            ("brand-ink", brandInk), ("brand-cream", brandCream), ("brand-string", brandString),
        ]
            + GroupColor.allCases.flatMap { color in
                GroupColor.parts.map { part in ("look-\(color.rawValue)-\(part)", token("look-\(color.rawValue)-\(part)")) }
            }
    }
}

enum PLSpace {
    private static func v(_ n: Int) -> CGFloat { DesignTokens.spacing["space-\(n)"]! }
    static var s1: CGFloat { v(1) }
    static var s2: CGFloat { v(2) }
    static var s3: CGFloat { v(3) }
    static var s4: CGFloat { v(4) }
    static var s5: CGFloat { v(5) }
    static var s6: CGFloat { v(6) }
    static var s7: CGFloat { v(7) }
    static var s8: CGFloat { v(8) }
    static var s9: CGFloat { v(9) }
    static var s10: CGFloat { v(10) }
    static var s11: CGFloat { v(11) }
    static var s12: CGFloat { v(12) }
}

enum PLRadius {
    static var xs: CGFloat { DesignTokens.radii["radius-xs"]! }
    static var sm: CGFloat { DesignTokens.radii["radius-sm"]! }
    static var md: CGFloat { DesignTokens.radii["radius-md"]! }
    static var lg: CGFloat { DesignTokens.radii["radius-lg"]! }
    static var xl: CGFloat { DesignTokens.radii["radius-xl"]! }
    static var card: CGFloat { lg }
    static var control: CGFloat { md }
    static var sheet: CGFloat { DesignTokens.radii["radius-sheet"]! }
}

enum PLLayout {
    /// The space at a sheet's sides (`PLSheetContent`).
    static let sheetMargin: CGFloat = 20
    static var screenMargin: CGFloat { DesignTokens.sizes["screen-margin"]! }
    static var screenMarginIPad: CGFloat { DesignTokens.sizes["screen-margin-ipad"]! }
    static var hitMin: CGFloat { DesignTokens.sizes["hit-min"]! }
    static var hitStage: CGFloat { DesignTokens.sizes["hit-stage"]! }
    static var rowHeight: CGFloat { DesignTokens.sizes["row-height"]! }
    static var tabBarHeight: CGFloat { DesignTokens.sizes["tabbar-height"]! }
    static var navBarHeight: CGFloat { DesignTokens.sizes["navbar-height"]! }
    static var pressScale: CGFloat { DesignTokens.sizes["press-scale"]! }
}

enum PLShadow: String, CaseIterable {
    case xs = "shadow-xs"
    case card = "shadow-card"
    case raised = "shadow-raised"
    case sheet = "shadow-sheet"
    case accent = "shadow-accent"
    var layers: [PLShadowLayer] { DesignTokens.shadows[rawValue]! }
    /// The layers in light or dark: the accent glow takes the light theme's colour in light and keeps its own in dark.
    func layers(dark: Bool) -> [PLShadowLayer] { self == .accent && !dark ? PLLightTheme.current.accentShadow : layers }
}

private struct PLShadowModifier: ViewModifier {
    let shadow: PLShadow
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        shadow.layers(dark: scheme == .dark).reduce(AnyView(content)) { view, l in
            AnyView(view.shadow(color: l.color.color, radius: l.blur / 2, x: l.x, y: l.y))
        }
    }
}

/// A shadow cast by an opaque shape with each layer's spread, as CSS draws `box-shadow`. SwiftUI's shadow has no spread: drawn without it,
/// the card's soft layer (`0 6px 20px -8px`) reaches 14 points above the card, onto a heading 6 points over it, and the audit's contrast
/// check reads the heading on that gradient and fails it. A layer with spread is cast by a copy of the shape grown by its spread, behind
/// the shape. The design's spreads are 0 or less, so that copy lies inside the shape, which hides it.
private struct PLShapeShadowModifier<S: InsettableShape>: ViewModifier {
    let shadow: PLShadow
    let shape: S
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let layers = shadow.layers(dark: scheme == .dark)
        let spread = layers.filter { $0.spread != 0 }
        layers.filter { $0.spread == 0 }.reduce(AnyView(content)) { view, l in
            AnyView(view.shadow(color: l.color.color, radius: l.blur / 2, x: l.x, y: l.y))
        }
        .background {
            ForEach(spread.indices, id: \.self) { i in
                let l = spread[i]
                shape.inset(by: -l.spread).fill(.black).shadow(color: l.color.color, radius: l.blur / 2, x: l.x, y: l.y)
            }
        }
    }
}

enum PLMotion {
    private static func seconds(_ name: String) -> Double { DesignTokens.durationsMs[name]! / 1000 }
    static var fast: Double { seconds("dur-fast") }
    static var base: Double { seconds("dur-base") }
    static var slow: Double { seconds("dur-slow") }
    /// `--ease-out`
    static var easeOut: Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: base) }
    static var easeOutFast: Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: fast) }
    static var easeOutSlow: Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: slow) }
    /// `--ease-spring`, used only for the ready check and the switch thumb.
    static var spring: Animation { .timingCurve(0.34, 1.4, 0.64, 1, duration: slow) }
    /// Beat lights fade for 160 ms, a value the CSS gives only in the component.
    static let beatFade: Double = 0.16
}

extension View {
    func plShadow(_ shadow: PLShadow) -> some View { modifier(PLShadowModifier(shadow: shadow)) }
    /// The shadow as `shape`, an opaque fill this view draws, casts it, spread included.
    func plShadow<S: InsettableShape>(_ shadow: PLShadow, in shape: S) -> some View { modifier(PLShapeShadowModifier(shadow: shadow, shape: shape)) }

    /// Liquid Glass for floating controls (tab bar, dock, metronome bar).
    func plGlass<S: Shape>(in shape: S) -> some View {
        glassEffect(.regular, in: shape)
    }

    /// Animation that is skipped when the person asked for reduced motion.
    func plAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(PLAnimationModifier(animation: animation, value: value))
    }
}

private struct PLAnimationModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Press feedback from the design: buttons scale to 0.97, cards to 0.985, other controls dim to 70%.
struct PLPressStyle: ButtonStyle {
    var scale: CGFloat = PLLayout.pressScale
    var dims = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed && dims ? 0.7 : 1)
            .animation(PLMotion.easeOutFast, value: configuration.isPressed)
    }
}
