import SwiftUI

/// A post is anything a teammate shares, drawn as the design's generic `note` kind (PostCard.jsx); an announcement is the leader's.
enum PEPostKind {
    case announcement, post
    var label: String { self == .announcement ? "Announcement" : "Post" }
    var icon: String { self == .announcement ? "megaphone" : "sticky-note" }
    var color: Color { self == .announcement ? PEColor.warningSoftText : PEColor.textSecondary }
}

struct PEPostCard: View {
    var kind: PEPostKind = .post
    /// A word for the kind in place of its own, such as a band's "Note" for a post.
    var kindLabel: String?
    let author: String
    var role: String?
    var time: String?
    var title: String?
    var body_: String?
    var verse: String?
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
                PEWholeWords(pinned ? "Pinned · \((kindLabel ?? kind.label))" : (kindLabel ?? kind.label)).peText(.overline, color: kind.color)
            }
            .accessibilityElement(children: .combine)
            if let title { peLocalized(title).peText(.displayS).accessibilityAddTraits(.isHeader) }
            if let verse { Text(verse).font(PEFont.display(18, italic: true, relativeTo: .body)).foregroundStyle(PEColor.textPrimary) }
            if let body_ { Text(body_).peText(.body) }
        }
        .padding(PESpace.s6)
        .background(PEColor.surfaceCard, in: shape)
        .overlay { if pinned { shape.strokeBorder(PEColor.palette("dawn-300"), lineWidth: 1.5) } }
        .peShadow(.card)
    }
}
