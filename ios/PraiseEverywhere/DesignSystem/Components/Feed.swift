import SwiftUI

enum PEPostKind {
    case announcement, devotion, prayer
    var label: String { switch self { case .announcement: "Announcement"; case .devotion: "Devotion"; case .prayer: "Prayer request" } }
    var icon: String { switch self { case .announcement: "megaphone"; case .devotion: "book-open"; case .prayer: "hand-heart" } }
    var color: Color { switch self { case .announcement: PEColor.warningSoftText; case .devotion: PEColor.accent; case .prayer: PEColor.palette("sky-500") } }
}

struct PEPostCard: View {
    var kind: PEPostKind = .devotion
    let author: String
    var role: String?
    var time: String?
    var title: String?
    var body_: String?
    var verse: String?
    var praying = 0
    @Binding var prayed: Bool
    var showsPray = false
    var expires: String?
    var pinned = false
    var onMenu: (() -> Void)?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)
        VStack(alignment: .leading, spacing: PESpace.s5) {
            HStack(spacing: 10) {
                PEAvatar(name: author, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    PEWholeWords(author).peText(.headline)
                    PEWholeWords([role, time].compactMap { $0 }.joined(separator: " · ")).peText(.footnote, color: PEColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let onMenu {
                    Button(action: onMenu) { PEIcon(name: "ellipsis", size: 20, color: PEColor.textSecondary).frame(width: PELayout.hitMin, height: PELayout.hitMin).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("More")
                        .padding(.vertical, -PESpace.s4)
                }
            }
            HStack(spacing: 6) {
                PEIcon(name: pinned ? "pin" : kind.icon, size: 14, color: kind.color)
                PEWholeWords(pinned ? "Pinned · \(kind.label)" : kind.label).peText(.overline, color: kind.color)
            }
            .accessibilityElement(children: .combine)
            if let title { Text(title).peText(.displayS).accessibilityAddTraits(.isHeader) }
            if let verse { Text(verse).font(PEFont.display(18, italic: true, relativeTo: .body)).foregroundStyle(PEColor.textPrimary) }
            if let body_ { Text(body_).peText(.body) }
            if kind == .prayer || showsPray {
                HStack(spacing: 10) {
                    Button { prayed.toggle() } label: {
                        HStack(spacing: 6) {
                            PEIcon(name: "hand-heart", size: 16, color: prayed ? PEColor.accentSoftText : PEColor.textPrimary)
                            Text((prayed ? "Praying" : "Pray") + (praying > 0 ? " · \(praying)" : "")).font(PEFont.sans(600, 14, relativeTo: .subheadline))
                                .foregroundStyle(prayed ? PEColor.accentSoftText : PEColor.textPrimary)
                        }
                        .padding(.horizontal, 14).frame(minHeight: PELayout.hitMin)
                        .background(prayed ? PEColor.accentSoft : PEColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(PEPressStyle(dims: false)).accessibilityAddTraits(prayed ? .isSelected : [])
                    if let expires { Text(expires).peText(.footnote, color: PEColor.textSecondary).frame(maxWidth: .infinity, alignment: .trailing) }
                }
            }
        }
        .padding(PESpace.s6)
        .background(PEColor.surfaceCard, in: shape)
        .overlay { if pinned { shape.strokeBorder(PEColor.palette("dawn-300"), lineWidth: 1.5) } }
        .peShadow(.card)
    }
}
