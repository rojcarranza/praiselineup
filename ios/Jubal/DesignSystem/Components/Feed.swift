import SwiftUI

/// A post is anything a teammate shares, drawn as the design's generic `note` kind (PostCard.jsx); an announcement is the leader's.
enum JBPostKind {
    case announcement, post
    var label: String { self == .announcement ? "Announcement" : "Post" }
    var icon: String { self == .announcement ? "megaphone" : "sticky-note" }
    var color: Color { self == .announcement ? JBColor.warningSoftText : JBColor.textSecondary }
}

struct JBPostCard: View {
    var kind: JBPostKind = .post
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
        let shape = RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous)
        VStack(alignment: .leading, spacing: JBSpace.s5) {
            HStack(spacing: 10) {
                JBAvatar(name: author, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    JBWholeWords(author).peText(.headline)
                    JBWholeWords([role, time].compactMap { $0 }.joined(separator: " · ")).peText(.footnote, color: JBColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let onMenu {
                    Button(action: onMenu) { JBIcon(name: "ellipsis", size: 20, color: JBColor.textSecondary).frame(width: JBLayout.hitMin, height: JBLayout.hitMin).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("More")
                        .padding(.vertical, -JBSpace.s4)
                }
            }
            HStack(spacing: 6) {
                JBIcon(name: pinned ? "pin" : kind.icon, size: 14, color: kind.color)
                JBWholeWords(pinned ? "Pinned · \((kindLabel ?? kind.label))" : (kindLabel ?? kind.label)).peText(.overline, color: kind.color)
            }
            .accessibilityElement(children: .combine)
            if let title { peLocalized(title).peText(.displayS).accessibilityAddTraits(.isHeader) }
            if let verse { Text(verse).font(JBFont.display(18, italic: true, relativeTo: .body)).foregroundStyle(JBColor.textPrimary) }
            if let body_ { Text(body_).peText(.body) }
        }
        .padding(JBSpace.s6)
        .background(JBColor.surfaceCard, in: shape)
        .overlay { if pinned { shape.strokeBorder(JBColor.palette("dawn-300"), lineWidth: 1.5) } }
        .peShadow(.card)
    }
}
