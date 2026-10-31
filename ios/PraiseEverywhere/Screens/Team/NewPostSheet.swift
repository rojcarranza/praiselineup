import SwiftUI

/// New post (design TeamScreen sheet): the kind, the words, and for a prayer request whether to keep it past 30 days.
/// Only the leader can post an announcement, which pins to the top of the feed.
struct NewPostSheet: View {
    @Environment(ChurchStore.self) private var store
    let onDone: () -> Void
    @State private var kind: PostKind = .prayer
    @State private var text = ""
    @State private var keep = false
    @State private var keyboardTop: CGFloat?
    @FocusState private var focused: Bool

    private var kinds: [PostKind] { store.isLeader ? [.prayer, .devotion, .announcement] : [.prayer, .devotion] }
    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var height: CGFloat { PESheetDetent.height(clearOfKeyboardTop: keyboardTop) }
    /// A sheet made short to sit below the system's floors (see `PESheetDetent.height`) has no room for a fourth row of the field.
    private var rows: Int { height >= 368 ? 4 : 2 }
    /// Post under a two-row field and the Keep row takes 327 points. A shorter sheet (240 on an iPad mini on its side) would hide the row behind Post, so Post moves
    /// up beside the title, small, and the gaps close: 48 for the title row, 191 for the body. The system's higher floor would not help: a turn takes it away on the mini too.
    private var postInTitleRow: Bool { height < 327 }

    var body: some View {
        PESheetContent(title: "New post", onClose: onDone, footerInTitleRow: postInTitleRow) {
            VStack(alignment: .leading, spacing: postInTitleRow ? PESpace.s4 : PESpace.s5) {
                PESegmentedControl(options: kinds.map { PEOption(value: $0, label: $0.title) }, selection: $kind)
                PETextField(placeholder: kind.placeholder, text: $text, multiline: true, rows: rows)
                    .focused($focused)
                    .accessibilityIdentifier("post-text")
                if kind == .prayer {
                    PEListGroup(inset: false) {
                        PEListRow(title: "Keep after 30 days", subtitle: "Prayer requests expire by default") {
                            PESwitch(isOn: $keep, label: "Keep after 30 days")
                        }
                    }
                }
            }
        } footer: {
            if postInTitleRow {
                // Beside the title, a long team name or a large text size leaves room only for the one word.
                ViewThatFits(in: .horizontal) {
                    postButton("Post to \(store.teamName)", size: .sm)
                    postButton("Post", size: .sm)
                }
            } else {
                postButton("Post to \(store.teamName)", size: .lg, full: true)
            }
        }
        .onAppear { focused = true }
        .onKeyboardTop { keyboardTop = $0 }
    }

    private func postButton(_ title: String, size: PEButtonSize, full: Bool = false) -> some View {
        PEButton(title: title, size: size, full: full) {
            store.post(kind, body: text.trimmingCharacters(in: .whitespacesAndNewlines), keep: keep)
            onDone()
        }
        .accessibilityLabel("Post to \(store.teamName)")
        .disabled(!ready)
    }
}
