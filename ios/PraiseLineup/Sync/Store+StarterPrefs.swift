import Domain
import Foundation
import StarterSongs

/// A person's settings on the starter songs the app carries itself: key, capo, chord marks, added chords and the rest of `PrefBody`.
/// The server holds no row for those songs, so their settings do not go through a group's queue: the server keeps one row per person
/// and song for all their groups (`PUT me/starter-prefs/{id}`), and each group's `/changes` brings it to the person's other devices.
/// A change made here stays marked unsent, with the person who made it, until the server has taken it.
struct UnsentStarterPrefs: Codable, Equatable {
    /// Who changed them: a phone another person signs in on never sends or keeps them.
    var userID: UUID
    var songs: Set<String> = []
}

extension SavedState {
    /// One of the starter songs bundled in the app, not a song of this phone's own under the same id.
    func isBundledStarter(_ id: String) -> Bool {
        !Self.isServerID(id) && SampleGroup.bundled.contains { $0.id == id } && !customSongs.contains { $0.id == id }
    }

    /// Whether the signed-in person changed this starter song's settings here and the server has not taken them yet.
    func hasUnsentStarterPrefs(_ id: String) -> Bool {
        guard let unsent = starterPrefsUnsent, unsent.userID == account?.user.id else { return false }
        return unsent.songs.contains(id)
    }

    /// Marks the song's settings unsent for the signed-in person; marks left by someone else on this phone go.
    mutating func markStarterPrefsUnsent(_ id: String) {
        guard let user = account?.user.id else { return }
        var unsent = starterPrefsUnsent.flatMap { $0.userID == user ? $0 : nil } ?? UnsentStarterPrefs(userID: user)
        unsent.songs.insert(id)
        starterPrefsUnsent = unsent
    }

    mutating func dropStarterPrefsMark(_ id: String) {
        guard starterPrefsUnsent?.songs.remove(id) != nil else { return }
        if starterPrefsUnsent?.songs.isEmpty == true { starterPrefsUnsent = nil }
    }
}

extension Store {
    /// What goes to the server next: each starter song the signed-in person changed here, with the settings it holds now.
    func starterPrefsToSend() -> [(id: String, body: PrefBody)] {
        guard let unsent = state.starterPrefsUnsent, unsent.userID == myUserID else { return [] }
        return unsent.songs.sorted().map { ($0, state.prefBody(prefs($0))) }
    }

    /// The server took `sent`. A change made while it was on its way stays unsent, to go next.
    func starterPrefSent(_ id: String, _ sent: PrefBody) {
        guard state.hasUnsentStarterPrefs(id), state.prefBody(prefs(id)) == sent else { return }
        mutate { $0.dropStarterPrefsMark(id) }
    }

    /// The server refused the settings: the change is dropped, as a group song's refused change is, and Settings' sync line says why.
    func starterPrefRefused(_ id: String, because message: String) {
        mutate {
            $0.dropStarterPrefsMark(id)
            $0.sync?.lastRefusal = message
        }
    }
}
