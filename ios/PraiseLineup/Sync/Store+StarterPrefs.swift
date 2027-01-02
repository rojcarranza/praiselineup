import Domain
import Foundation
import StarterSongs

/// A person's settings on the starter songs the app carries itself: key, capo, chord marks, added chords and the rest of `KeptSetting`.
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

    /// Marks the song's settings unsent for the person they belong to; marks left by someone else on this phone go. After a sign-out that is
    /// the person whose settings stayed. With nobody known they wait for the first who signs in (`handStarterPrefs`).
    mutating func markStarterPrefsUnsent(_ id: String) {
        guard let user = settingsOwner ?? starterPrefsUnsent?.userID else { return }
        var unsent = starterPrefsUnsent.flatMap { $0.userID == user ? $0 : nil } ?? UnsentStarterPrefs(userID: user)
        unsent.songs.insert(id)
        starterPrefsUnsent = unsent
    }

    /// What a Just me player set with nobody known on this phone goes to the account they sign in to, and is unsent there, so the first pull
    /// does not put the server's older settings over it. What was only found here at an update is not theirs to send yet (`applyStarterPrefs`).
    mutating func handStarterPrefs(to user: UUID) {
        guard starterPrefsUnsent == nil else { return }
        let songs = prefs.filter { $0.value.holdsChanges && isBundledStarter($0.key) }.keys
        if !songs.isEmpty { starterPrefsUnsent = UnsentStarterPrefs(userID: user, songs: Set(songs)) }
    }

    mutating func dropStarterPrefsMark(_ id: String) {
        guard starterPrefsUnsent?.songs.remove(id) != nil else { return }
        if starterPrefsUnsent?.songs.isEmpty == true { starterPrefsUnsent = nil }
    }

    /// A store saved by a version that sent every setting with each save does not say which ones the server lacks. Where a save waits, in any
    /// group's queue or for a starter song, it still goes whole, clears included. On any other starter song what is set was found here: a Just
    /// me player's settings never left the phone, but they may as well be old, or a person's who signed out. Each group is then read whole once,
    /// and that read says which (`applyStarterPrefs`). A progress mark does not count, since it could be lower than the server's.
    mutating func countHeldSettings() {
        guard !heldSettingsCounted else { return }
        heldSettingsCounted = true
        let settings = SongPrefs.KeptSetting.allCases.filter { $0 != .progress }
        let queues = groups.values.compactMap(\.rows.sync?.outbox) + [looseRows.sync?.outbox].compactMap { $0 }
        for id in prefs.keys {
            if starterPrefsUnsent?.songs.contains(id) == true || queues.contains(where: { $0.contains(.prefs(id)) }) {
                for setting in settings where prefs[id]?.isUnsent(setting) == false { prefs[id]?.changed(setting) }
            } else if isBundledStarter(id) {
                prefs[id]?.found(settings)
            }
        }
        for key in groups.keys { groups[key]?.rows.sync?.since = nil }
    }

    /// The signed-in person's settings on the starter songs, as the server has them. What they changed here and it has not taken stays; what was
    /// only found here at an update gives way to the server's own, and where it has none, goes with the next save.
    mutating func applyStarterPrefs(_ rows: [StarterPrefDTO]) {
        for dto in rows {
            takePref(dto, to: dto.songID, waits: hasUnsentStarterPrefs(dto.songID))
        }
        // A group's song goes through its group's queue, which reads the server right before it sends one (`readsBeforeNext`).
        for id in prefs.keys where !Self.isServerID(id) && prefs[id]?.holdsFound == true { prefs[id]?.serverLacksFound() }
    }

    /// The server's copy of a person's settings on a song. While this phone's wait to be sent (`waits`), it goes before only what the person
    /// did not choose here: what was found at an update, and chords a changed chart moved, which another device of theirs may have saved since.
    mutating func takePref(_ dto: some SongPrefValues, to id: String, waits: Bool) {
        guard waits, let held = prefs[id] else { return applyPref(dto, to: id) }
        guard held.holdsFound else { return }
        applyPref(dto, to: id)
        prefs[id]?.keepChanges(of: held)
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

    /// The server refused a group's save of a song's settings. A save that waits in another group's queue still carries them.
    func prefsRefused(_ id: String, _ sent: SongPrefs) {
        if !state.prefsWaitInAnotherGroup(id) { prefsSettled(id, sent) }
    }

    /// What goes to the server next: each starter song the signed-in person changed here, with the settings it holds now. One that still holds
    /// settings found at an update waits for the read that settles them.
    func starterPrefsToSend() -> [(id: String, prefs: SongPrefs)] {
        guard let unsent = state.starterPrefsUnsent, unsent.userID == myUserID else { return [] }
        return unsent.songs.sorted().map { ($0, prefs($0)) }.filter { !$0.prefs.holdsFound }
    }

    /// The changed starter songs that `starterPrefsToSend` leaves out until the server was read.
    var starterPrefsAwaitingRead: Set<String> {
        guard let unsent = state.starterPrefsUnsent, unsent.userID == myUserID else { return [] }
        return unsent.songs.filter { prefs($0).holdsFound }
    }

    /// The server took or refused `sent`. A change made while it was on its way stays unsent, to go next.
    func starterPrefSettled(_ id: String, _ sent: SongPrefs) {
        prefsSettled(id, sent)
        guard state.hasUnsentStarterPrefs(id), state.prefs[id]?.unsent == nil else { return }
        mutate { $0.dropStarterPrefsMark(id) }
    }

    /// The server refused the settings: the change is dropped, as a group song's refused change is, and Settings' sync line says why.
    func starterPrefRefused(_ id: String, _ sent: SongPrefs, because message: String) {
        starterPrefSettled(id, sent)
        mutate { $0.sync?.lastRefusal = message }
    }
}
