import Domain
import SwiftUI

/// New post (design TeamScreen sheet): the words, and for the leader whether they are a post or an announcement, which pins to the top
/// of the feed. A post is anything, a devotion or a prayer request included (PLS-7).
struct NewPostSheet: View {
    @Environment(Store.self) private var store
    let onDone: () -> Void
    @State private var kind: PostKind = .post
    @State private var text = ""
    @State private var held = false
    @State private var keyboardTop: CGFloat?
    @FocusState private var focused: Bool

    private var kinds: [PostKind] { store.isLeader ? [.post, .announcement] : [.post] }
    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var height: CGFloat { PLSheetDetent.height(clearOfKeyboardTop: keyboardTop) }
    /// A sheet made short to sit below the system's floors (see `PLSheetDetent.height`) has no room for a fourth row of the field.
    private var rows: Int { height >= 368 ? 4 : 2 }
    /// The leader's kinds and Post under a two-row field take 255 points. A shorter sheet (240 on an iPad mini on its side) would hide the field behind Post, so Post moves
    /// up beside the title, small, and the gaps close. The system's higher floor would not help: a turn takes it away on the mini too.
    private var postInTitleRow: Bool { height < 255 }

    var body: some View {
        PLSheetContent(title: store.words.isBand ? "New note" : "New post", onClose: onDone, footerInTitleRow: postInTitleRow) {
            VStack(alignment: .leading, spacing: postInTitleRow ? PLSpace.s4 : PLSpace.s5) {
                if kinds.count > 1 { PLSegmentedControl(options: kinds.map { PLOption(value: $0, label: store.words.title(of: $0)) }, selection: $kind) }
                PLTextField(placeholder: store.words.postPrompt, text: $text, error: held ? WordFilter.message : nil, multiline: true, rows: rows)
                    .focused($focused)
                    .accessibilityIdentifier("post-text")
                    .onChange(of: text) { held = false }
            }
        } footer: {
            if postInTitleRow {
                // Beside the title, a long team name or a large text size leaves room only for the one word.
                ViewThatFits(in: .horizontal) {
                    postButton(String(localized: "Post to \(store.teamName)"), size: .sm)
                    postButton("Post", size: .sm)
                }
            } else {
                postButton(String(localized: "Post to \(store.teamName)"), size: .lg, full: true)
            }
        }
        .onAppear { focused = true }
        .onKeyboardTop { keyboardTop = $0 }
    }

    private func postButton(_ title: String, size: PLButtonSize, full: Bool = false) -> some View {
        PLButton(title: title, size: size, full: full) {
            // PRD 6.1 G: a post with a filtered word is held back with a plain message, never sent.
            guard !WordFilter.isFiltered(text) else {
                held = true
                return
            }
            store.post(kind, body: text.trimmingCharacters(in: .whitespacesAndNewlines))
            onDone()
        }
        .accessibilityLabel("Post to \(store.teamName)")
        .disabled(!ready)
    }
}
