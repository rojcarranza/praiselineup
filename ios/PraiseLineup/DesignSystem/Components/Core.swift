import SwiftUI

// MARK: Icon

/// Icons are SF Symbols (the design system uses Lucide names as a stand-in, mapped here).
struct PLIcon: View {
    static let symbols: [String: String] = [
        "sun": "sun.max", "library-big": "books.vertical", "audio-lines": "waveform", "users": "person.2",
        "metronome": "metronome", "guitar": "guitars", "mic-vocal": "music.mic", "type": "textformat.size",
        "music-2": "music.note", "play": "play.fill", "pause": "pause.fill", "check": "checkmark",
        "hand-heart": "hands.sparkles", "book-open": "book", "megaphone": "megaphone", "cloud-off": "icloud.slash",
        "repeat-2": "repeat", "calendar": "calendar", "bell": "bell", "chevron-left": "chevron.left",
        "chevron-right": "chevron.right", "plus": "plus", "minus": "minus", "x": "xmark", "ellipsis": "ellipsis",
        "search": "magnifyingglass", "circle-x": "xmark.circle.fill", "rotate-ccw": "arrow.counterclockwise",
        "info": "info.circle", "calendar-check": "calendar.badge.checkmark", "calendar-x": "calendar.badge.minus",
        "circle-alert": "exclamationmark.circle", "pin": "pin", "skip-back": "backward.end.fill",
        "skip-forward": "forward.end.fill", "square": "stop.fill", "arrow-down-to-line": "arrow.down.to.line",
        "settings": "gearshape", "languages": "globe", "presentation": "play.rectangle", "moon-star": "moon.stars",
        "library": "books.vertical", "user": "person.crop.circle",
        "layers": "square.3.layers.3d", "photo-on-rectangle": "photo.on.rectangle", "scan-line": "doc.viewfinder", "file-down": "arrow.down.doc", "pencil-line": "pencil.line", "chevrons-up-down": "chevron.up.chevron.down",
        "chevron-up": "chevron.up", "chevron-down": "chevron.down", "maximize-2": "arrow.up.left.and.arrow.down.right",
        "minimize-2": "arrow.down.right.and.arrow.up.left", "a-arrow-down": "textformat.size.smaller", "a-arrow-up": "textformat.size.larger",
        "undo-2": "arrow.uturn.backward", "redo-2": "arrow.uturn.forward", "eye-off": "eye.slash", "strikethrough": "strikethrough", "swap": "arrow.left.arrow.right", "move": "arrow.right", "history": "clock.arrow.circlepath", "clipboard-paste": "doc.on.clipboard",
        "refresh-cw": "arrow.triangle.2.circlepath", "folder-open": "folder", "share": "square.and.arrow.up",
        // This Sunday, the schedule and stage mode (SF Symbols has no drum; a cylinder stands in).
        "flag": "flag", "piano": "pianokeys", "drum": "cylinder", "clock": "clock", "list-music": "music.note.list",
        "user-round-x": "person.crop.circle.badge.xmark", "pencil": "pencil", "pen-tool": "pencil.tip", "lock": "lock", "lock-open": "lock.open",
        "scroll-text": "scroll", "file-music": "music.pages", "church": "building.columns", "sticky-note": "note.text",
        "map-pin": "mappin.and.ellipse", "truck": "box.truck", "trash": "trash", "grip": "line.3.horizontal",
        // Stage mode's pad (PLS-329): a held sound.
        "audio-waveform": "waveform.path",
    ]

    /// Icons the design system draws that SF Symbols has no symbol for: image sets in the asset catalog, drawn as a template in the text colour.
    static let drawn: [String: String] = ["ukulele": "Icon-ukulele", "bass": "Icon-bass"]

    /// Symbols whose badge sits past their right edge, so they draw wider than their square frame: words placed beside one need
    /// a little more room.
    static let wide: Set<String> = ["calendar-x", "calendar-check"]

    let name: String
    var size: CGFloat = 20
    var color: Color?
    var label: String?

    @ViewBuilder private var glyph: some View {
        if let asset = Self.drawn[name] {
            Image(asset).renderingMode(.template).resizable().scaledToFit()
        } else {
            Image(systemName: Self.symbols[name] ?? name).font(.system(size: size, weight: .semibold)).imageScale(.medium)
        }
    }

    var body: some View {
        let image = glyph
            .frame(width: size, height: size)
        if let label {
            image.foregroundStyle(color ?? .primary).accessibilityLabel(plLocalizedString(label))
        } else {
            image.foregroundStyle(color ?? .primary).accessibilityHidden(true)
        }
    }
}

// MARK: Button

enum PLButtonVariant { case filled, tinted, secondary, plain, destructive }
enum PLButtonSize {
    case sm, md, lg
    var height: CGFloat { switch self { case .sm: 32; case .md: 44; case .lg: 56 } }
    var padding: CGFloat { switch self { case .sm: 14; case .md: 20; case .lg: 26 } }
    var font: CGFloat { switch self { case .sm: 15; case .md: 17; case .lg: 17 } }
    var icon: CGFloat { switch self { case .sm: 16; case .md: 18; case .lg: 20 } }
    var gap: CGFloat { switch self { case .sm: 6; case .md: 8; case .lg: 10 } }
}

struct PLButton: View {
    let title: String
    var variant: PLButtonVariant = .filled
    var size: PLButtonSize = .md
    var icon: String?
    var iconRight: String?
    var full = false
    var action: () -> Void = {}
    @Environment(\.isEnabled) private var enabled

    private var colors: (bg: Color, fg: Color) {
        switch variant {
        case .filled: (PLColor.accentFill, PLColor.textOnAccent)
        case .tinted: (PLColor.accentSoft, PLColor.accentSoftText)
        case .secondary: (PLColor.surfaceSunken, PLColor.textPrimary)
        case .plain: (.clear, PLColor.accent)
        case .destructive: (PLColor.dangerSoft, PLColor.dangerSoftText)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: size.gap) {
                if let icon { PLIcon(name: icon, size: size.icon, color: colors.fg) }
                plLocalized(title).font(PLFont.sans(600, size.font, relativeTo: .body)).tracking(-0.17)
                if let iconRight { PLIcon(name: iconRight, size: size.icon, color: colors.fg) }
            }
            .foregroundStyle(colors.fg)
            .padding(.horizontal, size.padding)
            .frame(maxWidth: full ? .infinity : nil, minHeight: size.height)
            .background(colors.bg, in: Capsule())
            .modifier(FilledShadow(on: variant == .filled && enabled))
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: variant != .filled))
        .opacity(enabled ? 1 : 0.4)
    }
}

private struct FilledShadow: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.plShadow(.accent) } else { content }
    }
}

enum PLIconButtonVariant { case plain, tinted, filled, secondary, glass }

struct PLIconButton: View {
    let icon: String
    var variant: PLIconButtonVariant = .plain
    var size: CGFloat = 44
    let label: String
    var active = false
    var action: () -> Void = {}
    @Environment(\.isEnabled) private var enabled

    private var colors: (bg: Color, fg: Color) {
        if active { return (PLColor.accentFill, PLColor.textOnAccent) }
        switch variant {
        case .plain: return (.clear, PLColor.accent)
        case .tinted: return (PLColor.accentSoft, PLColor.accentSoftText)
        case .filled: return (PLColor.accentFill, PLColor.textOnAccent)
        case .secondary: return (PLColor.surfaceSunken, PLColor.textPrimary)
        case .glass: return (.clear, PLColor.textPrimary)
        }
    }

    var body: some View {
        Button(action: action) {
            PLIcon(name: icon, size: (size * 0.45).rounded(), color: colors.fg)
                .frame(width: size, height: size)
                .background { if variant != .glass || active { Circle().fill(colors.bg) } }
                .modifier(GlassIf(on: variant == .glass && !active))
                .contentShape(Circle())
        }
        .buttonStyle(PLPressStyle(scale: 0.94))
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(plLocalizedString(label))
    }
}

private struct GlassIf: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.plGlass(in: Circle()) } else { content }
    }
}

// MARK: Badge

enum PLBadgeTone { case neutral, accent, solid, starter, warning, danger }

struct PLBadge: View {
    let text: String
    var tone: PLBadgeTone = .neutral
    var icon: String?
    var compact = false
    /// The text is a person's own words, shown as typed and never translated.
    var verbatim = false
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1

    private var minHeight: CGFloat { compact ? 18 : 22 }
    /// A capsule on one line. Its corners grow with the text and no further, so a badge that wraps at the largest text sizes keeps its words inside them (PREB-49). The one outlined badge is the one-word Songbook, whose outline stays a capsule.
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: minHeight / 2 * max(textScale, 1), style: .continuous) }

    /// The neutral and warning badges write in the text colour: the bundle's text-secondary on surface-sunken (4.2:1) and
    /// warning-soft-text on warning-soft (4.2:1) sit under WCAG AA for badge-sized text, which the accessibility audit measures.
    /// Their icon keeps the tone's colour.
    private var colors: (bg: Color, fg: Color, icon: Color, border: Color?) {
        switch tone {
        case .neutral: (PLColor.surfaceSunken, PLColor.textPrimary, PLColor.textSecondary, nil)
        case .accent: (PLColor.accentSoft, PLColor.accentSoftText, PLColor.accentSoftText, nil)
        case .solid: (PLColor.accentFill, PLColor.textOnAccent, PLColor.textOnAccent, nil)
        case .starter: (.clear, PLColor.accent, PLColor.accent, PLColor.accent)
        case .warning: (PLColor.warningSoft, PLColor.textPrimary, PLColor.warningSoftText, nil)
        case .danger: (PLColor.dangerSoft, PLColor.dangerSoftText, PLColor.dangerSoftText, nil)
        }
    }

    var body: some View {
        HStack(spacing: PLSpace.s2) {
            if let icon { PLIcon(name: icon, size: 12, color: colors.icon).padding(.trailing, PLIcon.wide.contains(icon) ? 3 : 0) }
            (verbatim ? Text(verbatim: text) : plLocalized(text)).font(PLFont.sans(600, compact ? 11 : 12, relativeTo: .caption))
        }
        .foregroundStyle(colors.fg)
        .padding(.horizontal, PLSpace.s4)
        .frame(minHeight: minHeight)
        .background(colors.bg, in: shape)
        .overlay { if let b = colors.border { Capsule().strokeBorder(b, lineWidth: 1) } }
    }
}

// MARK: Card

enum PLCardVariant { case elevated, tint, outline }

struct PLCard<Content: View>: View {
    var variant: PLCardVariant = .elevated
    var padding: CGFloat = PLSpace.s6
    var outlined = false
    var onTap: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        let inner = content().padding(padding).frame(maxWidth: .infinity, alignment: .leading)
        let shape = RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)
        let styled = inner
            .background {
                switch variant {
                case .elevated: shape.fill(PLColor.surfaceCard).plShadow(.card)
                case .tint: shape.fill(PLColor.surfaceTint)
                case .outline: shape.strokeBorder(PLColor.borderStrong, lineWidth: 1)
                }
            }
            .overlay { if outlined { shape.strokeBorder(PLColor.palette("dawn-300"), lineWidth: 1.5) } }
            .contentShape(shape)
        if let onTap {
            Button(action: onTap) { styled }.buttonStyle(PLPressStyle(scale: 0.985, dims: false))
        } else {
            styled
        }
    }
}

// MARK: Avatar

/// A person's initials, or their profile photo when the phone has one (PLS-569): this person's own by `userID`, anyone else by their name,
/// which must match exactly one member of the open group. Without `ProfilePhotos` in the environment (the gallery) it is always initials.
struct PLAvatar: View {
    let name: String
    var userID: UUID?
    var size: CGFloat = 32
    var ready = false
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Environment(ProfilePhotos.self) private var photos: ProfilePhotos?

    init(name: String, userID: UUID? = nil, size: CGFloat = 32, ready: Bool = false) {
        self.name = name; self.userID = userID; self.size = size; self.ready = ready
    }

    private var photo: UIImage? { userID.map { photos?.image(of: $0) } ?? photos?.image(named: name) }

    /// The bundle's five tints; the dawn and sky pairs take dark initials because dawn-600 on dawn-100 (3.8:1) and sky-500 on
    /// sky-50 (4.0:1) miss WCAG AA for initials-sized text, which the accessibility audit gate measures.
    private static let hues: [(String, String)] = [("green-100", "green-800"), ("dawn-100", "linen-700"), ("sky-50", "linen-700"), ("linen-100", "linen-700"), ("red-50", "red-600")]

    private var initials: String { String(name.split(separator: " ").compactMap(\.first).prefix(2)).uppercased() }
    private var hue: (String, String) {
        let sum = name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % Self.hues.count }
        return Self.hues[sum]
    }

    var body: some View {
        let size = self.size * scale
        return ZStack(alignment: .bottomTrailing) {
            Circle().fill(PLColor.palette(hue.0))
                .frame(width: size, height: size)
                // Initials never go under 12 pt: a 10 pt label reads as partial Dynamic Type support in the accessibility audit.
                .overlay(Text(initials).font(PLFont.sans(600, max(12, (self.size * 0.4).rounded()), relativeTo: .body)).foregroundStyle(PLColor.palette(hue.1)).accessibilityHidden(true))
                .overlay {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
                    }
                }
            if ready {
                let d = max(14, size * 0.42)
                Circle().fill(PLColor.ready).frame(width: d, height: d)
                    .overlay(PLIcon(name: "check", size: max(9, size * 0.26), color: .white))
                    .overlay(Circle().strokeBorder(PLColor.surfaceCard, lineWidth: 2))
                    .offset(x: 2, y: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ready ? String(localized: "\(name), ready") : name)
    }
}

// MARK: Whole words

/// Text that breaks only between words. The system breaks a word wider than its line, and at the accessibility text sizes a narrow
/// column has such words ("Righteousness" in the iPad's Library), so there each word keeps one line and scales down to fit it (PREB-42).
/// Styled as a Text is, with `plText` or `font`. Below those sizes it is a Text.
struct PLWholeWords: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.lineSpacing) private var lineSpacing

    init(_ text: String) { self.text = text }

    var body: some View {
        if typeSize.isAccessibilitySize {
            WordLines(lineSpacing: lineSpacing) {
                Text(" ").hidden()
                ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
                    Text(word).lineLimit(1).minimumScaleFactor(0.01)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isStaticText)
        } else {
            Text(text)
        }
    }
}

/// Words left to right, onto a new line when the next does not fit. A word wider than a line takes the line's width. The first subview
/// is a space: it sets the gap between words and, as in any text, may hang past the end of a line.
private struct WordLines: Layout {
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .zero)
        for (subview, frame) in zip(subviews.dropFirst(), arrange(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let space = subviews[0].sizeThatFits(.unspecified).width
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        return subviews.dropFirst().map { subview in
            let natural = subview.sizeThatFits(.unspecified)
            let wordWidth = min(natural.width, width)
            if x > 0, x + wordWidth > width {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            defer {
                x += wordWidth + space
                lineHeight = max(lineHeight, natural.height)
            }
            return CGRect(x: x, y: y, width: wordWidth, height: natural.height)
        }
    }
}

/// Words a component is given as a String: looked up in the String Catalog when the phone is set to another language. A name, a
/// song title or any text a person typed has no entry there, so it shows exactly as it is.
func plLocalizedString(_ text: String) -> String {
    Bundle.main.localizedString(forKey: text, value: text, table: nil)
}

func plLocalized(_ text: String) -> Text { Text(verbatim: plLocalizedString(text)) }

/// The device the person holds, as words name it: "iPad" on an iPad and "iPhone" on an iPhone. Words that say what stays on, or is
/// erased from, this device use it, so an iPad never reads "this iPhone" (PLS-612).
@MainActor var plDeviceName: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

/// The device the person holds, as the sentences that call an iPhone "this phone" name it: "iPad" on an iPad and "phone" (in the
/// person's language) on an iPhone, so an iPad reads "this iPad" and an iPhone keeps its words (PLS-618).
@MainActor var plDeviceWord: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : String(localized: "phone") }
