import SwiftUI

/// Listen: open the song in Spotify, from a search for its title or from a link this device remembers for it.
struct ListenSheet: View {
    let song: Song
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var remembered: URL?
    @State private var pasted = ""
    @State private var rejected = false
    private let store = RememberedRecordings()

    var body: some View {
        PESheetContent(title: "Listen", onClose: onClose) {
            VStack(alignment: .leading, spacing: 16) {
                Text(remembered == nil
                     ? "Hear \(song.title) in your own Spotify and copy how it is played or sung."
                     : "Opens the recording you saved for this song in Spotify.")
                    .peText(.callout, color: PEColor.textSecondary)
                PEButton(title: "Open in Spotify", icon: "play", full: true) {
                    openURL(SpotifyListen.url(title: song.title, remembered: remembered))
                }
                .accessibilityIdentifier("listen-open")
                if let remembered {
                    HStack(spacing: 10) {
                        Text(remembered.absoluteString).peText(.footnote, color: PEColor.textSecondary).lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        PEButton(title: "Forget", variant: .secondary, size: .sm) { forget() }.accessibilityIdentifier("listen-forget")
                    }
                } else {
                    PETextField(label: "Already know the recording? Paste its Spotify link.", placeholder: "open.spotify.com/track/…", text: $pasted,
                                helper: "Kept on this device only.", error: rejected ? "That is not a Spotify link." : nil)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    PEButton(title: "Save link", variant: .secondary, full: true) { save() }
                        .disabled(pasted.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("listen-save")
                }
            }
            .padding(.top, 4)
        }
        .onAppear { remembered = store.link(for: song.id) }
    }

    private func save() {
        guard let url = SpotifyListen.parse(pasted) else { rejected = true; return }
        store.set(url, for: song.id)
        remembered = url; pasted = ""; rejected = false
    }

    private func forget() {
        store.set(nil, for: song.id)
        remembered = nil
    }
}
