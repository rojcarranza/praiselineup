import Domain
import SwiftUI

/// What holding a song in the Library offers. The row holds the question itself, so it opens from the song that was held.
struct RemoveSongMenu: ViewModifier {
    let song: Song
    let removable: Bool
    @Environment(Store.self) private var store
    @State private var removing: Song?

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if removable {
                    Button(store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                }
            }
            .removeSongDialog($removing, store: store)
    }
}

/// Delete a song, from its row in Library or the song page's More, which the question points at.
/// A song a setlist or lineup uses is archived instead: it leaves the lists and keeps playing there.
extension View {
    func removeSongDialog(_ song: Binding<Song?>, store: Store, done: @escaping () -> Void = {}) -> some View {
        let item = song.wrappedValue
        let used = item.map { store.isUsed($0.id) } ?? false
        let own = item?.own == true
        return confirmationDialog(
            used ? "Archive “\(item?.title ?? "")”?" : "Delete “\(item?.title ?? "")”?",
            isPresented: Binding(get: { song.wrappedValue != nil }, set: { if !$0 { song.wrappedValue = nil } }), titleVisibility: .visible
        ) {
            Button(used ? "Archive song" : "Delete song", role: .destructive) {
                if let item { store.removeSong(item.id) }
                song.wrappedValue = nil
                done()
            }
            .accessibilityIdentifier("remove-song-confirm")
            Button("Cancel", role: .cancel) { song.wrappedValue = nil }
        } message: {
            if used {
                Text("A setlist uses this song. It leaves the Library and keeps playing in that setlist.")
            } else if own {
                Text("This frees a place in your 30 free songs.")
            } else {
                Text("This removes the song from the group's library for everyone.")
            }
        }
    }
}
