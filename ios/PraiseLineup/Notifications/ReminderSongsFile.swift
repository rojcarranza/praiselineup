import SwiftUI
import os

/// Keeps `ReminderSongs` current for the notification extension that names a day-before reminder's songs (PLS-331): the titles of
/// the songs of every group this person is in on the server, the open one and the parked ones. Nothing is kept for a person in no
/// group on the server, and signing out empties it.
@MainActor
enum ReminderSongsFile {
    static func make(from store: ChurchStore) -> ReminderSongs {
        guard store.state.isSynced else { return ReminderSongs(titles: [:]) }
        var titles: [String: String] = [:]
        for song in store.state.library + store.state.visibleParked.values.flatMap(\.songs) {
            titles[ReminderSongs.key(song.id)] = song.title
        }
        return ReminderSongs(titles: titles)
    }

    private static let log = Logger(subsystem: "com.rojcarranza.praiselineup", category: "notifications")

    static func publish(_ songs: ReminderSongs) {
        guard ReminderSongs.read() != songs else { return }
        do {
            try songs.write()
        } catch {
            log.error("The song names for the practice reminder could not be written: \(StoreFile.describe(error), privacy: .public)")
        }
    }
}

private struct KeepsReminderSongsCurrent: ViewModifier {
    @Environment(ChurchStore.self) private var store
    func body(content: Content) -> some View {
        let songs = ReminderSongsFile.make(from: store)
        content.task(id: songs) { ReminderSongsFile.publish(songs) }
    }
}

extension View {
    func keepsReminderSongsCurrent() -> some View { modifier(KeepsReminderSongsCurrent()) }
}
