import Domain
import Foundation
import StarterSongs

/// A person's settings on the starter songs the app carries itself: key, capo, chord marks, added chords and the rest of `PrefBody`.
/// The server holds no row for those songs, so their settings do not go through a group's queue: the server keeps one row per person
/// and song for all their groups (`PUT me/starter-prefs/{id}`), and each group's `/changes` brings it to the person's other devices.
/// A change made here stays marked unsent, with the person who made it, until the server has taken it. It may have been made with none of
/// their groups open, and then goes once one is.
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

    /// Whose settings a change here is: the signed-in person's, or those of the person whose sign-in the server ended, who keeps the Library
    /// when they began as Just me. Nil when nobody was signed in or they signed out by choice: the phone cannot say who comes next.
    private var settingsOwner: UUID? {
        if case .ended(let user) = session { return user }
        return account?.user.id
    }

    /// Marks the song's settings unsent for the person they belong to; marks left by someone else on this phone go.
    mutating func markStarterPrefsUnsent(_ id: String) {
        guard let user = settingsOwner else { return }
        var unsent = starterPrefsUnsent.flatMap { $0.userID == user ? $0 : nil } ?? UnsentStarterPrefs(userID: user)
        unsent.songs.insert(id)
        starterPrefsUnsent = unsent
    }

    mutating func dropStarterPrefsMark(_ id: String) {
        guard starterPrefsUnsent?.songs.remove(id) != nil else { return }
        if starterPrefsUnsent?.songs.isEmpty == true { starterPrefsUnsent = nil }
    }

    /// A store saved before `SongPrefs.unsent` does not say which chord marks and added chords the server lacks, so those that could still have
    /// to go count as unsent: on a song whose settings wait in any group's queue, and on every starter song, which a Just me player's
    /// never left. The next save would leave them out otherwise, and the pull after it would remove them. A progress mark does not
    /// count, since it could be lower than the server's.
    mutating func countHeldChords() {
        guard !heldChordsCounted else { return }
        heldChordsCounted = true
        let queues = groups.values.compactMap(\.rows.sync?.outbox) + [looseRows.sync?.outbox].compactMap { $0 }
        for id in prefs.keys where isBundledStarter(id) || queues.contains(where: { $0.contains(.prefs(id)) }) {
            prefs[id]?.countHeldChords()
        }
    }
}

extension Store {
    /// The server took or refused a save of a song's settings, a group's song or a starter: what it carried is no longer unsent. A refused
    /// change left unsent would go again with a later one, over what the person has done on another device since.
    func prefsSettled(_ id: String, _ sent: SongPrefs) {
        guard var p = state.prefs[id], p.unsent != nil else { return }
        p.settled(sent)
        mutate { $0.prefs[id] = p }
    }

    /// What goes to the server next: each starter song the signed-in person changed here, with the settings it holds now.
    func starterPrefsToSend() -> [(id: String, prefs: SongPrefs)] {
        guard let unsent = state.starterPrefsUnsent, unsent.userID == myUserID else { return [] }
        return unsent.songs.sorted().map { ($0, prefs($0)) }
    }

    /// The server took or refused `sent`. A change made while it was on its way stays unsent, to go next.
    func starterPrefSettled(_ id: String, _ sent: SongPrefs) {
        let now = prefs(id)
        prefsSettled(id, sent)
        guard state.hasUnsentStarterPrefs(id), now.unsent == sent.unsent, state.prefBody(now) == state.prefBody(sent) else { return }
        mutate { $0.dropStarterPrefsMark(id) }
    }

    /// The server refused the settings: the change is dropped, as a group song's refused change is, and Settings' sync line says why.
    func starterPrefRefused(_ id: String, _ sent: SongPrefs, because message: String) {
        starterPrefSettled(id, sent)
        mutate { $0.sync?.lastRefusal = message }
    }
}
