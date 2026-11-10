import SwiftUI
import UIKit

// Everything here reads DesignTokens (generated from the delivered CSS); no literal colours, sizes or timings.

extension JBColorValue {
    var uiColor: UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: CGFloat(a))
    }
    var color: Color { Color(uiColor: uiColor) }
}

enum JBColor {
    /// A semantic alias (`--accent`, `--surface-card` ...) that follows light and dark.
    static func uiColor(_ name: String) -> UIColor {
        guard let light = DesignTokens.light[name], let dark = DesignTokens.dark[name] else {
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
        [("bg-app", bgApp), ("bg-grouped", bgGrouped), ("surface-card", surfaceCard), ("surface-raised", surfaceRaised),
         ("surface-sunken", surfaceSunken), ("surface-tint", surfaceTint), ("surface-glass", surfaceGlass),
         ("text-primary", textPrimary), ("text-secondary", textSecondary), ("text-tertiary", textTertiary),
         ("text-on-accent", textOnAccent), ("text-link", textLink), ("border-subtle", borderSubtle),
         ("border-strong", borderStrong), ("separator", separator), ("accent", accent), ("accent-hover", accentHover),
         ("accent-pressed", accentPressed), ("accent-soft", accentSoft), ("accent-soft-text", accentSoftText),
         ("focus-ring", focusRing), ("chord", chord), ("lyric", lyric), ("note", note), ("note-bg", noteBg),
         ("section-label", sectionLabel), ("success", success), ("warning", warning), ("danger", danger),
         ("info", info), ("ready", ready), ("overlay-scrim", overlayScrim), ("warning-soft", warningSoft),
         ("warning-soft-text", warningSoftText), ("danger-soft", dangerSoft), ("danger-soft-text", dangerSoftText), ("volt", volt), ("group-church", groupChurch), ("group-church-line", groupChurchLine), ("group-band", groupBand), ("group-band-line", groupBandLine), ("group-mine", groupMine), ("group-mine-line", groupMineLine), ("surface-brand", surfaceBrand), ("text-on-brand", textOnBrand), ("accent-bright", accentBright), ("live", live), ("live-soft", liveSoft), ("live-soft-text", liveSoftText), ("brand-green", brandGreen), ("brand-ink", brandInk), ("brand-cream", brandCream), ("brand-string", brandString)]
            + GroupColor.allCases.flatMap { color in GroupColor.parts.map { part in ("look-\(color.rawValue)-\(part)", token("look-\(color.rawValue)-\(part)")) } }
    }
}

enum JBSpace {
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

enum JBRadius {
    static var xs: CGFloat { DesignTokens.radii["radius-xs"]! }
    static var sm: CGFloat { DesignTokens.radii["radius-sm"]! }
    static var md: CGFloat { DesignTokens.radii["radius-md"]! }
    static var lg: CGFloat { DesignTokens.radii["radius-lg"]! }
    static var xl: CGFloat { DesignTokens.radii["radius-xl"]! }
    static var card: CGFloat { lg }
    static var control: CGFloat { md }
    static var sheet: CGFloat { DesignTokens.radii["radius-sheet"]! }
}

enum JBLayout {
    static var screenMargin: CGFloat { DesignTokens.sizes["screen-margin"]! }
    static var screenMarginIPad: CGFloat { DesignTokens.sizes["screen-margin-ipad"]! }
    static var hitMin: CGFloat { DesignTokens.sizes["hit-min"]! }
    static var hitStage: CGFloat { DesignTokens.sizes["hit-stage"]! }
    static var rowHeight: CGFloat { DesignTokens.sizes["row-height"]! }
    static var tabBarHeight: CGFloat { DesignTokens.sizes["tabbar-height"]! }
    static var navBarHeight: CGFloat { DesignTokens.sizes["navbar-height"]! }
    static var pressScale: CGFloat { DesignTokens.sizes["press-scale"]! }
}

enum JBShadow: String, CaseIterable {
    case xs = "shadow-xs", card = "shadow-card", raised = "shadow-raised", sheet = "shadow-sheet", accent = "shadow-accent"
    var layers: [JBShadowLayer] { DesignTokens.shadows[rawValue]! }
}

private struct JBShadowModifier: ViewModifier {
    let shadow: JBShadow
    func body(content: Content) -> some View {
        shadow.layers.reduce(AnyView(content)) { view, l in
            AnyView(view.shadow(color: l.color.color, radius: l.blur / 2, x: l.x, y: l.y))
        }
    }
}

enum JBMotion {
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
    func peShadow(_ shadow: JBShadow) -> some View { modifier(JBShadowModifier(shadow: shadow)) }

    /// Liquid Glass for floating controls (tab bar, dock, metronome bar).
    func peGlass<S: Shape>(in shape: S) -> some View {
        glassEffect(.regular, in: shape)
    }

    /// Animation that is skipped when the person asked for reduced motion.
    func peAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(JBAnimationModifier(animation: animation, value: value))
    }
}

private struct JBAnimationModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V
    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Press feedback from the design: buttons scale to 0.97, cards to 0.985, other controls dim to 70%.
struct JBPressStyle: ButtonStyle {
    var scale: CGFloat = JBLayout.pressScale
    var dims = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed && dims ? 0.7 : 1)
            .animation(JBMotion.easeOutFast, value: configuration.isPressed)
    }
}
