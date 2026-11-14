import SwiftUI

extension View {
    /// Asks "your version or theirs" when a song was changed on the server while this device edited it (tech spec 6).
    func songConflictAlert() -> some View { modifier(SongConflictAlert()) }
}

private struct SongConflictAlert: ViewModifier {
    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync

    func body(content: Content) -> some View {
        let conflict = store.conflicts.first
        content.alert("\(conflict?.mine.title ?? String(localized: "This song")) changed on the server", isPresented: Binding(get: { conflict != nil }, set: { _ in })) {
            if let conflict {
                Button("Keep theirs") { store.resolve(conflict, keepingMine: false) }
                Button("Use mine") {
                    store.resolve(conflict, keepingMine: true)
                    Task { await sync.syncNow() }
                }
            }
        } message: {
            Text("Someone saved a newer version while you were editing. Both are kept in the song's history.")
        }
    }
}
