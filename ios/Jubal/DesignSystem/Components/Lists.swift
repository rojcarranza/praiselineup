import SwiftUI

// MARK: List group

/// A rounded group of rows with an optional header and footer. Separators are drawn between rows.
struct JBListGroup<Content: View>: View {
    var header: String?
    var footer: String?
    var inset = true
    /// Where separators start (16 for plain rows, 58 under a row icon).
    var separatorInset: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                peLocalized(header).font(JBFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(JBColor.textSecondary)
                    .padding(.horizontal, JBSpace.s6).accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content()) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.offset) { i, view in
                        view
                        if i < subviews.count - 1 {
                            Rectangle().fill(JBColor.separator).frame(height: 0.5).padding(.leading, separatorInset)
                        }
                    }
                }
            }
            // One clip over the rows as a whole. Without the group SwiftUI gives each text near a corner a clip layer of its own, and a text moved into
            // a new one while a launch route's page settles its width can draw at 1x, which blurred Lineup published on the iPhone Duo (PREB-66).
            .compositingGroup()
            .background(JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: JBRadius.lg, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: JBRadius.lg, style: .continuous))
            .peShadow(.xs)
            if let footer {
                peLocalized(footer).peText(.footnote, color: JBColor.textSecondary).padding(.horizontal, JBSpace.s6)
            }
        }
        .padding(.horizontal, inset ? JBLayout.screenMargin : 0)
    }
}

// MARK: List row

enum JBRowAccessory { case none, chevron, check }

/// A row icon's tile: its colour and the colour of the glyph on it. Every pair reads at 4.5:1 or better in light and dark (PLS-91,
/// PLS-147), which the accessibility audit reads from pictures of the pages that show them. A tile keeps the design's colour wherever
/// a glyph can read on it, with the glyph in night where white cannot, as on the design's gold group tile. On green-500 and sky-500
/// neither white nor night reaches 4.5:1, so those tiles move a step darker, where white does.
enum JBRowTile {
    /// App features: the accent, its glyph in text-on-accent (white on green, night on dark mode's lime, where white read at 1.3:1).
    case accent
    /// Dawn gold (dawn-500), with a night glyph: white read at 2.9:1.
    case dawn
    /// The warning colour, dawn gold, with a night glyph.
    case warning
    /// Shout orange (shout-500), with a night glyph: white read at 2.9:1.
    case shout
    /// Green-700, with a white glyph: on green-500 white read at 4.3:1 and night at 4.4:1. Green-600 is light mode's accent, which
    /// Paste chords and lyrics would then share with Type ChordPro beside it.
    case green
    /// Light mode's sky group tile, with a white glyph, in both modes: on sky-500 white read at 4.497:1 and night at 4.2:1.
    case sky
    /// Red-500, with a white glyph.
    case red
    /// The danger colour, with a white glyph.
    case danger
    /// Night-500, with a white glyph.
    case night
    /// The secondary text colour, with a white glyph in light mode and night in dark, where it is pale and white read at 2.2:1.
    case secondary

    /// The tile's colour in light or dark, from the design's tokens.
    func tile(dark: Bool) -> JBColorValue {
        let theme = dark ? DesignTokens.dark : DesignTokens.light
        let value: JBColorValue? = switch self {
        case .accent: theme["accent"]
        case .dawn: DesignTokens.palette["dawn-500"]
        case .warning: theme["warning"]
        case .shout: DesignTokens.palette["shout-500"]
        case .green: DesignTokens.palette["green-700"]
        // In dark mode the sky group tile turns pale, for a night glyph; a row keeps the light one in both, as its other tiles keep theirs.
        case .sky: DesignTokens.light["look-sky-solid"]
        case .red: DesignTokens.palette["red-500"]
        case .danger: theme["danger"]
        case .night: DesignTokens.palette["night-500"]
        case .secondary: theme["text-secondary"]
        }
        guard let value else { preconditionFailure("No colour token for the \(self) row tile") }
        return value
    }

    /// The glyph's colour on the tile in light or dark.
    func glyph(dark: Bool) -> JBColorValue {
        let value: JBColorValue? = switch self {
        case .accent: (dark ? DesignTokens.dark : DesignTokens.light)["text-on-accent"]
        case .dawn, .warning, .shout: DesignTokens.palette["night-900"]
        case .secondary: DesignTokens.palette[dark ? "night-900" : "linen-0"]
        case .green, .sky, .red, .danger, .night: DesignTokens.palette["linen-0"]
        }
        guard let value else { preconditionFailure("No colour token for the glyph on the \(self) row tile") }
        return value
    }

    var color: Color { Self.following(light: tile(dark: false), dark: tile(dark: true)) }
    var glyphColor: Color { Self.following(light: glyph(dark: false), dark: glyph(dark: true)) }

    private static func following(light: JBColorValue, dark: JBColorValue) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark.uiColor : light.uiColor })
    }
}

struct JBListRow<Trailing: View>: View {
    var icon: String?
    /// The icon's tile and its glyph's colour; app features keep the accent.
    var tile: JBRowTile = .accent
    /// A group's own mark instead of an icon on a tile (PLS-89).
    var look: GroupLook?
    let title: String
    var subtitle: String?
    var detail: String?
    var accessory: JBRowAccessory = .none
    var destructive = false
    var action: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let row = HStack(spacing: JBSpace.s5) {
            let words = VStack(alignment: .leading, spacing: 2) {
                peLocalized(title).peText(.body, color: destructive ? JBColor.danger : JBColor.textPrimary)
                if let subtitle { peLocalized(subtitle).peText(.subhead, color: JBColor.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let look {
                HStack(spacing: JBSpace.s5) {
                    JBGroupMark(look: look)
                    words
                }
                .accessibilityElement(children: .combine)
            } else if let icon {
                // The tile and its words read as one element: alone, a tile such as Smallest text size's "AA" is text no
                // element holds, which the accessibility audit reports.
                HStack(spacing: JBSpace.s5) {
                    JBIcon(name: icon, size: 17, color: tile.glyphColor).frame(width: 30, height: 30)
                        .background(tile.color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    words
                }
                .accessibilityElement(children: .combine)
            } else {
                words
            }
            if let detail { peLocalized(detail).peText(.body, color: JBColor.textSecondary) }
            trailing()
            switch accessory {
            case .chevron: JBIcon(name: "chevron-right", size: 18, color: JBColor.textTertiary)
            case .check: JBIcon(name: "check", size: 20, color: JBColor.accent)
            case .none: EmptyView()
            }
        }
        .padding(.horizontal, JBSpace.s6).padding(.vertical, JBSpace.s4)
        .frame(minHeight: JBLayout.rowHeight)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(JBRowPressStyle())
        } else {
            row
        }
    }
}

extension JBListRow where Trailing == EmptyView {
    init(icon: String? = nil, tile: JBRowTile = .accent, look: GroupLook? = nil, title: String, subtitle: String? = nil, detail: String? = nil,
         accessory: JBRowAccessory = .none, destructive: Bool = false, action: (() -> Void)? = nil) {
        self.init(icon: icon, tile: tile, look: look, title: title, subtitle: subtitle, detail: detail, accessory: accessory,
                  destructive: destructive, action: action, trailing: { EmptyView() })
    }
}

struct JBRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? JBColor.surfaceSunken : .clear)
    }
}

// MARK: Song row

struct JBSongRow: View {
    var index: Int?
    let title: String
    var artist: String?
    var keyName: String?
    var tempo: Int?
    var time: String?
    var starter = false
    var combined = false
    /// Whose song this is when the Library holds several groups': "Mine" or a group's name.
    var owner: String?
    /// The owning group's look, when the owner is a group: its tag then shows the icon in the group's colour (PLS-89).
    var ownerLook: GroupLook?
    /// nil hides the ready mark.
    var ready: Bool?
    var notTeamKey = false
    /// What the key chip reads as when it holds something else (a drummer's tempo).
    var keyLabel: String?
    var action: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// A part a song does not have, such as writers on a picture sheet, is left out rather than leaving a dot (PLS-50).
    private var subtitle: String {
        [artist, time, tempo.map { "\($0) BPM" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        // At the largest text size the key and ready mark go under the song, which then has the row's width and shows its words whole (PREB-44).
        let large = typeSize >= .accessibility5
        let parts = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: JBSpace.s3)) : AnyLayout(HStackLayout(spacing: JBSpace.s5))
        let row = HStack(alignment: large ? .firstTextBaseline : .center, spacing: JBSpace.s5) {
            // Secondary rather than the bundle's tertiary: tertiary text is 3.1:1 on a card, under WCAG AA for a row number.
            if let index { Text("\(index)").font(JBText.mono.font).foregroundStyle(JBColor.textSecondary).fixedSize().frame(minWidth: 20) }
            parts {
                VStack(alignment: .leading, spacing: 3) {
                    // At the accessibility text sizes the badges go under the title, so neither shares the width with the other (PREB-42).
                    // Fixed vertically because a badge's height gives way first, down to a line through its word.
                    let titleLine = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: JBSpace.s3)) : AnyLayout(HStackLayout(spacing: JBSpace.s3))
                    titleLine {
                        JBWholeWords(title).peText(.headline)
                        if starter { JBBadge(text: "Starter", tone: .starter, compact: true) }
                        if combined { JBBadge(text: "Combined", tone: .accent, icon: "layers", compact: true) }
                        if let owner {
                            if let ownerLook { JBGroupTag(look: ownerLook, name: owner) } else { JBBadge(text: owner, tone: .neutral, compact: true) }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !subtitle.isEmpty { JBWholeWords(subtitle).peText(.subhead, color: JBColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: JBSpace.s5) {
                    if let keyName {
                        Text(keyName).font(JBFont.sans(700, 15, relativeTo: .subheadline))
                            .foregroundStyle(notTeamKey ? JBColor.warningSoftText : JBColor.accentSoftText)
                            .padding(.horizontal, JBSpace.s4).frame(minWidth: 34, minHeight: 28)
                            .background(notTeamKey ? JBColor.warningSoft : JBColor.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityLabel(keyLabel ?? (notTeamKey ? "Key \(keyName), not the team key" : "Key \(keyName)"))
                    }
                    if let ready {
                        ZStack {
                            Circle().fill(ready ? JBColor.ready : .clear)
                            if !ready { Circle().strokeBorder(JBColor.palette("linen-400"), lineWidth: 1.5) }
                            if ready { JBIcon(name: "check", size: 13, color: .white) }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityLabel(ready ? "Ready" : "Not ready")
                    }
                }
            }
        }
        .padding(.horizontal, JBSpace.s6).padding(.vertical, JBSpace.s5)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(JBRowPressStyle())
        } else {
            row
        }
    }
}
