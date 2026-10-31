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

    /// A sheet made short to sit below the system's floors (see `PESheetDetent.height`) has no room for a fourth row of the field.
    private var rows: Int { PESheetDetent.height(clearOfKeyboardTop: keyboardTop) >= 368 ? 4 : 2 }

    var body: some View {
        PESheetContent(title: "New post", onClose: onDone) {
            VStack(alignment: .leading, spacing: PESpace.s5) {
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
            PEButton(title: "Post to \(store.teamName)", size: .lg, full: true) {
                store.post(kind, body: text.trimmingCharacters(in: .whitespacesAndNewlines), keep: keep)
                onDone()
            }
            .disabled(!ready)
        }
        .onAppear { focused = true }
        .onKeyboardTop { keyboardTop = $0 }
    }
}
