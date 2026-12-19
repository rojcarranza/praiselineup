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
        let gone = conflict?.state == .songGone
        let title = conflict?.mine.title ?? String(localized: "This song")
        content.alert(gone ? "\(title) was removed" : "\(title) changed on the server", isPresented: Binding(get: { conflict != nil }, set: { _ in })) {
            if let conflict {
                Button(gone ? "Let it go" : "Keep theirs") { store.resolve(conflict, choosing: .theirs) }
                Button(gone ? "Bring mine back" : "Use mine") {
                    store.resolve(conflict, choosing: .mine)
                    Task { await sync.syncNow() }
                }
            }
        } message: {
            Text(
                gone
                    ? "A leader removed this song while you were editing it. Bring your version back as a new song, or let it go."
                    : "Someone saved a newer version while you were editing. Both are kept in the song's history.")
        }
    }
}
