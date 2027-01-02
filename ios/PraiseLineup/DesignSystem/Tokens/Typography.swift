import CoreText
import SwiftUI
import UIKit

/// The design's text styles. Sizes and weights come from DesignTokens (`--type-*`); faces are the bundled Newsreader Medium (display and wordmark), Figtree, JetBrains Mono and Newsreader (scripture italics only).
enum PLText: String, CaseIterable {
    case wordmark = "type-wordmark"
    case displayXL = "type-display-xl"
    case displayL = "type-display-l"
    case displayM = "type-display-m"
    case displayS = "type-display-s"
    case title1 = "type-title1"
    case title2 = "type-title2"
    case title3 = "type-title3"
    case headline = "type-headline"
    case body = "type-body"
    case callout = "type-callout"
    case subhead = "type-subhead"
    case footnote = "type-footnote"
    case caption = "type-caption"
    case caption2 = "type-caption2"
    case overline = "type-overline"
    case mono = "type-mono"

    var token: PLTypeToken { DesignTokens.types[rawValue]! }

    /// The Dynamic Type style this one scales with.
    var relativeTo: Font.TextStyle {
        switch self {
        case .wordmark, .displayXL, .displayL: .largeTitle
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

    var font: Font { PLFont.font(family: token.family, weight: token.weight, size: token.size, relativeTo: relativeTo) }
}

enum PLFont {
    static func faceName(family: PLTypeToken.Family, weight: Int, italic: Bool = false) -> String {
        switch family {
        case .display: italic ? (weight >= 500 ? "Newsreader-MediumItalic" : "Newsreader-Italic") : "Newsreader-Medium"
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

    static func font(family: PLTypeToken.Family, weight: Int, size: CGFloat, italic: Bool = false, relativeTo: Font.TextStyle = .body) -> Font {
        // Each face is its own static file, so no weight is forced on top of it.
        Font.custom(faceName(family: family, weight: weight, italic: italic), size: size, relativeTo: relativeTo)
    }

    /// Figtree at any size (for one-off sizes the design gives inside a component).
    static func sans(_ weight: Int, _ size: CGFloat, relativeTo: Font.TextStyle = .body) -> Font {
        font(family: .sans, weight: weight, size: size, relativeTo: relativeTo)
    }

    /// The size in points a face of `size` is drawn at for this Dynamic Type size: SwiftUI draws it at the whole point nearest UIFontMetrics'
    /// size, which UIFontMetrics itself gives for a scale of 1.
    static func drawnSize(_ size: CGFloat, relativeTo: Font.TextStyle, typeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection {
            $0.preferredContentSizeCategory = typeSize.uiCategory
            $0.displayScale = 1
        }
        return UIFontMetrics(forTextStyle: uiTextStyle(relativeTo)).scaledValue(for: size, compatibleWith: traits)
    }

    static func display(_ size: CGFloat, italic: Bool = false, relativeTo: Font.TextStyle = .title) -> Font {
        font(family: .display, weight: 500, size: size, italic: italic, relativeTo: relativeTo)
    }
}

// MARK: Characters Figtree lacks

extension PLFont {
    /// `text` in Figtree, with each character Figtree has no glyph for, such as ♭, ♯ and Δ, in the system font at the same weight and
    /// size, as the design's font stack falls back (`--font-sans`: Figtree, then -apple-system), which draws a flat small and against its
    /// letter. Left to iOS, a character a bundled face lacks comes from a full-width Japanese face that stood each flat a third of the
    /// text size away from its letter: "E ♭", "B ♭7" (issue #1126). Key and chord names are drawn with this; `sansAttributed` is the same
    /// text for UIKit's measuring. `typeSize` is the view's Dynamic Type size, which the system font's size is scaled for.
    static func sansText(_ text: String, _ weight: Int, _ size: CGFloat, relativeTo: Font.TextStyle = .body, typeSize: DynamicTypeSize) -> Text {
        let face = faceName(family: .sans, weight: weight)
        let runs = glyphRuns(text, face: face)
        guard runs.contains(where: \.lacked) else { return Text(verbatim: text).font(sans(weight, size, relativeTo: relativeTo)) }
        // SwiftUI grows a Figtree size with Dynamic Type as UIFontMetrics scales it, which at the accessibility sizes is less than the system
        // font's own `.body` grows: a flat sized from `.body` drew a tenth too large there. So the system font is given the scaled size itself.
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let scaled = UIFontMetrics(forTextStyle: uiTextStyle(relativeTo)).scaledValue(for: size, compatibleWith: traits)
        let system = Font.system(size: scaled, weight: systemWeight(face: face).swiftUI)
        // Joined Texts, not an AttributedString with a font on a run: a Library letter drew sixteen song rows with a key such as E♭, and the
        // attributed string cost each row's key about 3.5 ms (the same key as G, which has no run to set apart, cost nothing).
        let figtree = sans(weight, size, relativeTo: relativeTo)
        var joined = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: runs.count)
        for run in runs { joined.appendInterpolation(Text(verbatim: run.text).font(run.lacked ? system : figtree)) }
        return Text(LocalizedStringKey(stringInterpolation: joined))
    }

    /// `sansText` in a Figtree text style's face and size, for words drawn with `plText(style)` that may hold a key, chord or note name,
    /// such as "The team still plays in E♭.".
    static func sansText(_ text: String, _ style: PLText, typeSize: DynamicTypeSize) -> Text {
        let token = style.token
        assert(token.family == .sans, "\(style) is not drawn in Figtree")
        return sansText(text, token.weight, token.size, relativeTo: style.relativeTo, typeSize: typeSize)
    }

    /// What `sansText` draws, as UIKit measures it: `face` is the Figtree face at the size to measure, and `systemSize` the size of the
    /// characters it lacks, the face's own unless given. SwiftUI draws Figtree at a whole point and the system font at `sansText`'s scaled size.
    static func sansAttributed(_ text: String, face: UIFont, systemSize: CGFloat? = nil) -> NSAttributedString {
        let system = UIFont.systemFont(ofSize: systemSize ?? face.pointSize, weight: systemWeight(face: face.fontName).uiKit)
        let attributed = NSMutableAttributedString()
        for run in glyphRuns(text, face: face.fontName) {
            attributed.append(NSAttributedString(string: run.text, attributes: [.font: run.lacked ? system : face]))
        }
        return attributed
    }

    /// `text` cut into runs, in order, of characters the face draws and characters it has no glyph for.
    private static func glyphRuns(_ text: String, face: String) -> [(text: String, lacked: Bool)] {
        var runs: [(text: String, lacked: Bool)] = []
        for character in text {
            let lacked = lacksGlyph(character, face: face)
            if let last = runs.last, last.lacked == lacked {
                runs[runs.count - 1].text.append(character)
            } else {
                runs.append((String(character), lacked))
            }
        }
        return runs
    }

    private static func lacksGlyph(_ character: Character, face: String) -> Bool {
        // Each Figtree face has every ASCII character, so a name of letters and digits needs no lookup.
        guard !character.isASCII else { return false }
        let key = GlyphKey(face: face, character: character)
        glyphLookups.lock.lock()
        defer { glyphLookups.lock.unlock() }
        if let known = glyphLookups.lacked[key] { return known }
        var lacked = false
        if let font = UIFont(name: face, size: 12) {
            var units = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            lacked = !CTFontGetGlyphsForCharacters(font as CTFont, &units, &glyphs, units.count)
        }
        glyphLookups.lacked[key] = lacked
        return lacked
    }

    /// What a face holds never changes, and a key such as E♭ is asked about again by every row that shows it, on every redraw: a
    /// Library letter does it for sixteen rows (PLS-1166).
    private struct GlyphKey: Hashable { let face: String, character: Character }
    private final class GlyphLookups: @unchecked Sendable {
        let lock = NSLock()
        var lacked: [GlyphKey: Bool] = [:]
    }
    private static let glyphLookups = GlyphLookups()

    /// The system font's weight nearest the Figtree face.
    private static func systemWeight(face: String) -> (swiftUI: Font.Weight, uiKit: UIFont.Weight) {
        switch face {
        case "Figtree-Regular": (.regular, .regular)
        case "Figtree-Medium": (.medium, .medium)
        case "Figtree-SemiBold": (.semibold, .semibold)
        default: (.bold, .bold)
        }
    }

    private static func uiTextStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

private struct PLTextModifier: ViewModifier {
    let style: PLText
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
    func plText(_ style: PLText, color: Color? = nil) -> some View {
        modifier(PLTextModifier(style: style, uppercase: style == .overline)).foregroundStyle(color ?? PLColor.textPrimary)
    }
}

extension DynamicTypeSize {
    var uiCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}
