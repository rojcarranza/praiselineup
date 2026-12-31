import Domain
import SwiftUI

/// Request a song (PRD 6.3, Q15): a member tells the leaders which song the group could learn, with the title and who sings it. It is
/// sent as a song-request post the whole group and its leaders see in the feed (`SongRequestWire`). The word filter holds back a filtered word, as for a post.
struct RequestSongSheet: View {
    @Environment(Store.self) private var store
    let onDone: () -> Void
    @Drafted("text") private var text = ""
    @State private var held = false
    @State private var keyboardTop: CGFloat?
    @FocusState private var focused: Bool

    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var height: CGFloat { PLSheetDetent.height(clearOfKeyboardTop: keyboardTop) }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: "Request a song", onClose: onDone) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                Text(verbatim: String(localized: "Your \(group.words.group) and its leaders will see your request.")).plText(
                    .footnote, color: PLColor.textSecondary)
                PLTextField(
                    placeholder: String(localized: "Song title and artist"), text: $text, error: held ? WordFilter.message : nil,
                    multiline: true, rows: height >= 368 ? 3 : 2
                )
                .focused($focused)
                .accessibilityIdentifier("request-song-text")
                .onChange(of: text) { held = false }
            }
        } footer: {
            PLButton(title: String(localized: "Send request"), size: .lg, full: true) {
                guard !WordFilter.isFiltered(text) else {
                    held = true
                    return
                }
                if group.save(in: store, { store.post(.songRequest, body: text.trimmingCharacters(in: .whitespacesAndNewlines)) }) != nil { onDone() }
            }
            .accessibilityIdentifier("request-song-send")
            .disabled(!ready)
        }
        .onAppear { focused = true }
        .onKeyboardTop { keyboardTop = $0 }
    }
}
