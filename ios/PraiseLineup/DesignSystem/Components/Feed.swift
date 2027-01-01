import SwiftUI

/// A post is anything a teammate shares, drawn as the design's generic `note` kind (PostCard.jsx); an announcement is the leader's.
enum PLPostKind {
    case announcement, post, songRequest
    var label: String {
        switch self {
        case .announcement: String(localized: "Announcement")
        case .post: String(localized: "Post")
        case .songRequest: String(localized: "Song request")
        }
    }
    var icon: String {
        switch self {
        case .announcement: "megaphone"
        case .post: "sticky-note"
        case .songRequest: "music-2"
        }
    }
    var color: Color { self == .announcement ? PLColor.warningSoftText : PLColor.textSecondary }
}

struct PLPostCard<More: View>: View {
    var kind: PLPostKind = .post
    /// A word for the kind in place of its own, such as a band's "Note" for a post.
    var kindLabel: String?
    let author: String
    /// The author's account, for their picture: two members can share a name (PLS-587).
    var authorID: UUID?
    var role: String?
    var time: String?
    var title: String?
    // The label is what callers write, and `body` is taken by View.
    // swift-format-ignore: AlwaysUseLowerCamelCase
    var body_: String?
    var verse: String?
    var pinned = false
    /// The card's `PLPostMoreButton`, or nothing. The caller makes it, so what it asks is attached to it and opens from it.
    @ViewBuilder var more: () -> More

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            HStack(spacing: 10) {
                PLAvatar(name: author, userID: authorID, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    PLWholeWords(author).plText(.headline)
                    PLWholeWords([role, time].compactMap { $0 }.joined(separator: " · ")).plText(.footnote, color: PLColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                more().padding(.vertical, -PLSpace.s4)
            }
            HStack(spacing: 6) {
                PLIcon(name: pinned ? "pin" : kind.icon, size: 14, color: kind.color)
                PLWholeWords(pinned ? String(localized: "Pinned · \(kindLabel ?? kind.label)") : (kindLabel ?? kind.label)).plText(.overline, color: kind.color)
            }
            .accessibilityElement(children: .combine)
            if let title { plLocalized(title).plText(.displayS).accessibilityAddTraits(.isHeader) }
            if let verse { Text(verse).font(PLFont.display(18, italic: true, relativeTo: .body)).foregroundStyle(PLColor.textPrimary) }
            if let text = body_ { Text(text).plText(.body) }
        }
        .padding(PLSpace.s6)
        .background(PLColor.surfaceCard, in: shape)
        .overlay { if pinned { shape.strokeBorder(PLColor.palette("dawn-300"), lineWidth: 1.5) } }
        .plShadow(.card)
    }
}

/// The ⋯ at the end of a post's first line.
struct PLPostMoreButton: View {
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            PLIcon(name: "ellipsis", size: 20, color: PLColor.textSecondary).frame(width: PLLayout.hitMin, height: PLLayout.hitMin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("More")
    }
}
