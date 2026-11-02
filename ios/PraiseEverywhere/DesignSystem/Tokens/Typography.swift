import SwiftUI

/// The design's text styles. Sizes and weights come from DesignTokens (`--type-*`); faces are the bundled Bricolage Grotesque (display), Figtree, JetBrains Mono and Newsreader (scripture italics only).
enum PEText: String, CaseIterable {
    case displayXL = "type-display-xl", displayL = "type-display-l", displayM = "type-display-m", displayS = "type-display-s"
    case title1 = "type-title1", title2 = "type-title2", title3 = "type-title3", headline = "type-headline"
    case body = "type-body", callout = "type-callout", subhead = "type-subhead", footnote = "type-footnote"
    case caption = "type-caption", caption2 = "type-caption2", overline = "type-overline", mono = "type-mono"

    var token: PETypeToken { DesignTokens.types[rawValue]! }

    /// The Dynamic Type style this one scales with.
    var relativeTo: Font.TextStyle {
        switch self {
        case .displayXL, .displayL: .largeTitle
        case .displayM, .title1: .title
        case .displayS, .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .body, .mono: .body
        case .callout: .callout
        case .subhead: .subheadline
        case .footnote: .footnote
        // caption2 holds 11 pt from extra small to large, which the Dynamic Type audit reads as partial support.
        case .caption, .overline, .caption2: .caption
        }
    }

    var font: Font { PEFont.font(family: token.family, weight: token.weight, size: token.size, relativeTo: relativeTo) }
}

enum PEFont {
    static func faceName(family: PETypeToken.Family, weight: Int, italic: Bool = false) -> String {
        switch family {
        case .display: italic ? (weight >= 500 ? "Newsreader-MediumItalic" : "Newsreader-Italic") : "BricolageGrotesque-96ptExtraBold"
        case .mono: "JetBrainsMono-Medium"
        case .sans:
            switch weight {
            case ..<450: "Figtree-Regular"
            case ..<550: "Figtree-Medium"
            case ..<650: "Figtree-SemiBold"
            default: "Figtree-Bold"
            }
        }
    }

    static func font(family: PETypeToken.Family, weight: Int, size: CGFloat, italic: Bool = false, relativeTo: Font.TextStyle = .body) -> Font {
        let font = Font.custom(faceName(family: family, weight: weight, italic: italic), size: size, relativeTo: relativeTo)
        // Bricolage Grotesque is one variable file whose default is ExtraBold; the 700 styles ask for the Bold instance.
        return family == .display && !italic ? font.weight(weight >= 750 ? .heavy : .bold) : font
    }

    /// Figtree at any size (for one-off sizes the design gives inside a component).
    static func sans(_ weight: Int, _ size: CGFloat, relativeTo: Font.TextStyle = .body) -> Font {
        font(family: .sans, weight: weight, size: size, relativeTo: relativeTo)
    }

    static func display(_ size: CGFloat, italic: Bool = false, relativeTo: Font.TextStyle = .title) -> Font {
        font(family: .display, weight: italic ? 500 : 800, size: size, italic: italic, relativeTo: relativeTo)
    }
}

private struct PETextModifier: ViewModifier {
    let style: PEText
    var uppercase = false
    @ScaledMetric private var scale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        let t = style.token
        // The tracking stops at the two largest text sizes, where it adds under a point to letters about three times the size it
        // was set for, and with it the accessibility audit read This Sunday's wrapped date as cut although it drew whole (PREB-44).
        content
            .font(style.font)
            .lineSpacing(max(0, (t.lineHeight - t.size * 1.2) * scale))
            .textCase(uppercase ? .uppercase : nil)
            .tracking(uppercase && typeSize < .accessibility4 ? t.size * DesignTokens.chart["tracking-overline"]! : 0)
    }
}

extension View {
    func peText(_ style: PEText, color: Color? = nil) -> some View {
        modifier(PETextModifier(style: style, uppercase: style == .overline)).foregroundStyle(color ?? PEColor.textPrimary)
    }
}
