import SwiftUI

extension View {
    /// Asks "your version or theirs" when a song was changed on the server while this device edited it (tech spec 6). `answer` carries out the
    /// pick: the app's navigation does, which this folder may not use, since the open page can have to turn to another song.
    func songConflictAlert(answer: @escaping (SongConflict, SongConflict.Choice) -> Void) -> some View { modifier(SongConflictAlert(answer: answer)) }
}

private struct SongConflictAlert: ViewModifier {
    let answer: (SongConflict, SongConflict.Choice) -> Void
    @Environment(Store.self) private var store
    @Environment(SyncEngine.self) private var sync

    func body(content: Content) -> some View {
        let conflict = store.conflicts.first
        let gone = conflict?.state == .songGone
        let title = conflict?.mine.title ?? String(localized: "This song")
        content.alert(gone ? "\(title) was removed" : "\(title) changed on the server", isPresented: Binding(get: { conflict != nil }, set: { _ in })) {
            if let conflict {
                Button(gone ? "Let it go" : "Keep theirs") { answer(conflict, .theirs) }
                Button(gone ? "Bring mine back" : "Use mine") {
                    answer(conflict, .mine)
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
