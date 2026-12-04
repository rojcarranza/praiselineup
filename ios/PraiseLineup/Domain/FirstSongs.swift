import Foundation

/// A new player's first songs (PLS-923): a new start lists no Songbook songs, and the person picks the ones they want from the Songbook or
/// adds their own. It sits behind a feature switch (TECH-SPEC section 13) that stays off until the owner turns it on; while it is off the
/// app is as it was, and a new Just me start turns the Songbook switch on.
enum FirstSongs {
    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false`.
    static let switchKey = "first-songs"

    /// Release builds: set to true in the release that starts signed-out people with no songs. They have no server switch to read, so
    /// they follow this one (TECH-SPEC section 13). Debug builds turn it on for one run with `-plFirstSongs`.
    static let releaseEnabled = false

    #if DEBUG
        nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plFirstSongs")
    #else
        static let forced = false
    #endif

    /// Whether the feature is on: a signed-in person follows the server's switch, their open group's own setting first; a signed-out person
    /// follows the build-time switch, since no server answers them.
    static func isOn(signedIn: Bool, serverSwitch: () -> Bool) -> Bool {
        if forced { return true }
        return signedIn ? serverSwitch() : releaseEnabled
    }

    /// The picks after the picker's Add: songs picked before keep their place, newly ticked ones follow in the order they are listed,
    /// and unticked ones go.
    static func picks(_ earlier: [String], ticked: Set<String>, listed: [String]) -> [String] {
        let kept = earlier.filter(ticked.contains)
        let known = Set(kept)
        return kept + listed.filter { ticked.contains($0) && !known.contains($0) }
    }
}

extension ChurchStore {
    /// Whether a new player's first songs are on for this person (`FirstSongs.isOn`); the app sets `firstSongsSwitch` at launch.
    var firstSongsOn: Bool { firstSongsSwitch() }

    /// The Songbook songs picked into this person's lists, as Songbook ids in the order picked. Kept on this device only.
    var songbookPicks: [String] { state.songbookPicks ?? [] }

    func isPicked(_ id: String) -> Bool { state.songbookPicks?.contains(id) == true }

    /// Keep practising on Practice: their own songs first, then their Songbook picks in the order picked, then the other songs as the
    /// Library lists them, up to five.
    var practisingSongs: [Song] {
        let songs = self.songs
        let picks = songbookPicks
        let picked = picks.compactMap { id in songs.first { $0.id == id } }
        let pickedIDs = Set(picks)
        return Array((songs.filter { $0.own == true } + picked + songs.filter { $0.own != true && !pickedIDs.contains($0.id) }).prefix(5))
    }

    /// Whether a Songbook song is in this person's lists: picked, or every Songbook song is, with the Songbook switch on.
    func isInMySongs(_ id: String) -> Bool { showStarterSongs || isPicked(id) }

    /// The Songbook as the picker and the Songbook tab list it: every Songbook song the app carries or the server sent, A to Z.
    var songbookSongs: [Song] {
        let songs = state.library.filter { $0.starter && $0.archived != true }
        let titles = songs.map { String($0.title.drop { "’'\"“‘".contains($0) }) }
        return songs.indices.sorted { a, b in
            let order = titles[a].localizedStandardCompare(titles[b])
            return order == .orderedSame ? songs[a].id < songs[b].id : order == .orderedAscending
        }.map { songs[$0] }
    }

    /// Saves the picker's ticks (`FirstSongs.picks`); an empty list is saved as none, so Start over and a store saved before read the same.
    func setSongbookPicks(ticked: Set<String>) {
        let picks = FirstSongs.picks(songbookPicks, ticked: ticked, listed: songbookSongs.map(\.id))
        guard picks != songbookPicks else { return }
        mutate { $0.songbookPicks = picks.isEmpty ? nil : picks }
    }

    /// A Songbook song's page: Add to my songs puts it last among the picks, In my songs takes it out.
    func togglePick(_ id: String) {
        mutate { state in
            var picks = state.songbookPicks ?? []
            if let i = picks.firstIndex(of: id) { picks.remove(at: i) } else { picks.append(id) }
            state.songbookPicks = picks.isEmpty ? nil : picks
        }
    }

    /// Whether the group's library already holds this Songbook song: a song of the group with the same title and writers, in any case.
    func groupHolds(_ song: Song, group id: UUID) -> Bool {
        let title = song.title.lowercased()
        let artist = song.artist.lowercased()
        return librarySongs.contains { $0.groupID == id && $0.song.title.lowercased() == title && $0.song.artist.lowercased() == artist }
    }

    /// A leader's picks for a group: each Songbook song becomes the group's own song, a copy with an id of its own, so the group can edit or
    /// delete it and every member gets it from the server. Answers how many were added; a song refused by `add` (the limit) stops the rest.
    @discardableResult
    func copySongbookSongs(_ ids: [String], toGroup id: UUID) -> Int {
        let previous = addTarget
        addTarget = .group(id)
        defer { addTarget = previous }
        var added = 0
        for songID in ids {
            guard var copy = state.song(songID), copy.starter else { continue }
            copy.id = "copy-\(UUID().uuidString.prefix(8).lowercased())"
            copy.starter = false
            copy.own = nil
            copy.groupCopies = nil
            guard add(copy) else { break }
            added += 1
        }
        return added
    }
}
