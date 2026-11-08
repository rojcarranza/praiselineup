import SwiftUI

// MARK: List group

/// A rounded group of rows with an optional header and footer. Separators are drawn between rows.
struct PEListGroup<Content: View>: View {
    var header: String?
    var footer: String?
    var inset = true
    /// Where separators start (16 for plain rows, 58 under a row icon).
    var separatorInset: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                peLocalized(header).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
                    .padding(.horizontal, PESpace.s6).accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content()) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.offset) { i, view in
                        view
                        if i < subviews.count - 1 {
                            Rectangle().fill(PEColor.separator).frame(height: 0.5).padding(.leading, separatorInset)
                        }
                    }
                }
            }
            // One clip over the rows as a whole. Without the group SwiftUI gives each text near a corner a clip layer of its own, and a text moved into
            // a new one while a launch route's page settles its width can draw at 1x, which blurred Lineup published on the iPhone Duo (PREB-66).
            .compositingGroup()
            .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.lg, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: PERadius.lg, style: .continuous))
            .peShadow(.xs)
            if let footer {
                peLocalized(footer).peText(.footnote, color: PEColor.textSecondary).padding(.horizontal, PESpace.s6)
            }
        }
        .padding(.horizontal, inset ? PELayout.screenMargin : 0)
    }
}

// MARK: List row

enum PERowAccessory { case none, chevron, check }

struct PEListRow<Trailing: View>: View {
    var icon: String?
    /// The tile's colour. Left out, the tile is the accent with its glyph in text-on-accent, the pair the design made to read in light
    /// and dark: white on green, and night on dark mode's lime, where a white glyph read at 1.3:1 (PLS-91). A colour of the caller's
    /// keeps a white glyph.
    var iconBg: Color?
    /// A group's own mark instead of an icon on `iconBg` (PLS-89).
    var look: GroupLook?
    let title: String
    var subtitle: String?
    var detail: String?
    var accessory: PERowAccessory = .none
    var destructive = false
    var action: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let row = HStack(spacing: PESpace.s5) {
            let words = VStack(alignment: .leading, spacing: 2) {
                peLocalized(title).peText(.body, color: destructive ? PEColor.danger : PEColor.textPrimary)
                if let subtitle { peLocalized(subtitle).peText(.subhead, color: PEColor.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let look {
                HStack(spacing: PESpace.s5) {
                    PEGroupMark(look: look)
                    words
                }
                .accessibilityElement(children: .combine)
            } else if let icon {
                // The tile and its words read as one element: alone, a tile such as Smallest text size's "AA" is text no
                // element holds, which the accessibility audit reports.
                HStack(spacing: PESpace.s5) {
                    PEIcon(name: icon, size: 17, color: iconBg == nil ? PEColor.textOnAccent : .white).frame(width: 30, height: 30)
                        .background(iconBg ?? PEColor.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    words
                }
                .accessibilityElement(children: .combine)
            } else {
                words
            }
            if let detail { peLocalized(detail).peText(.body, color: PEColor.textSecondary) }
            trailing()
            switch accessory {
            case .chevron: PEIcon(name: "chevron-right", size: 18, color: PEColor.textTertiary)
            case .check: PEIcon(name: "check", size: 20, color: PEColor.accent)
            case .none: EmptyView()
            }
        }
        .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s4)
        .frame(minHeight: PELayout.rowHeight)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(PERowPressStyle())
        } else {
            row
        }
    }
}

extension PEListRow where Trailing == EmptyView {
    init(icon: String? = nil, iconBg: Color? = nil, look: GroupLook? = nil, title: String, subtitle: String? = nil, detail: String? = nil,
         accessory: PERowAccessory = .none, destructive: Bool = false, action: (() -> Void)? = nil) {
        self.init(icon: icon, iconBg: iconBg, look: look, title: title, subtitle: subtitle, detail: detail, accessory: accessory,
                  destructive: destructive, action: action, trailing: { EmptyView() })
    }
}

struct PERowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? PEColor.surfaceSunken : .clear)
    }
}

// MARK: Song row

struct PESongRow: View {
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
        let parts = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: PESpace.s3)) : AnyLayout(HStackLayout(spacing: PESpace.s5))
        let row = HStack(alignment: large ? .firstTextBaseline : .center, spacing: PESpace.s5) {
            // Secondary rather than the bundle's tertiary: tertiary text is 3.1:1 on a card, under WCAG AA for a row number.
            if let index { Text("\(index)").font(PEText.mono.font).foregroundStyle(PEColor.textSecondary).fixedSize().frame(minWidth: 20) }
            parts {
                VStack(alignment: .leading, spacing: 3) {
                    // At the accessibility text sizes the badges go under the title, so neither shares the width with the other (PREB-42).
                    // Fixed vertically because a badge's height gives way first, down to a line through its word.
                    let titleLine = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: PESpace.s3)) : AnyLayout(HStackLayout(spacing: PESpace.s3))
                    titleLine {
                        PEWholeWords(title).peText(.headline)
                        if starter { PEBadge(text: "Starter", tone: .starter, compact: true) }
                        if combined { PEBadge(text: "Combined", tone: .accent, icon: "layers", compact: true) }
                        if let owner {
                            if let ownerLook { PEGroupTag(look: ownerLook, name: owner) } else { PEBadge(text: owner, tone: .neutral, compact: true) }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !subtitle.isEmpty { PEWholeWords(subtitle).peText(.subhead, color: PEColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: PESpace.s5) {
                    if let keyName {
                        Text(keyName).font(PEFont.sans(700, 15, relativeTo: .subheadline))
                            .foregroundStyle(notTeamKey ? PEColor.warningSoftText : PEColor.accentSoftText)
                            .padding(.horizontal, PESpace.s4).frame(minWidth: 34, minHeight: 28)
                            .background(notTeamKey ? PEColor.warningSoft : PEColor.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityLabel(keyLabel ?? (notTeamKey ? "Key \(keyName), not the team key" : "Key \(keyName)"))
                    }
                    if let ready {
                        ZStack {
                            Circle().fill(ready ? PEColor.ready : .clear)
                            if !ready { Circle().strokeBorder(PEColor.palette("linen-400"), lineWidth: 1.5) }
                            if ready { PEIcon(name: "check", size: 13, color: .white) }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityLabel(ready ? "Ready" : "Not ready")
                    }
                }
            }
        }
        .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s5)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(PERowPressStyle())
        } else {
            row
        }
    }
}
