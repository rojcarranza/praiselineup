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

    /// The Songbook as the picker and the Songbook tab list it: every Songbook song the app carries or the server sent, A to Z.
    var songbookSongs: [Song] {
        let songs = state.library.filter { $0.starter && $0.archived != true }
        return LibraryHome.alphabeticalOrder(songs.map { LibrarySong(song: $0, owner: .starter, groupID: nil) }).map { songs[$0] }
    }

    /// The group a new song from Add song goes to, nil for the person's own songs: the chosen group, or for a leader of one group the
    /// open group, where every row of Add song adds (`newSongIsMine`). Pick from the Songbook on that sheet copies into it.
    var newSongGroup: UUID? {
        if case .group(let id) = addTarget { return id }
        return newSongIsMine ? nil : state.account?.church?.id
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

    /// The songs a group's library already holds, by title and writers in any case, so the picker marks a Songbook song the group has.
    func groupHeld(group id: UUID) -> Set<String> {
        Set(librarySongs.filter { $0.groupID == id }.map { Self.heldKey($0.song) })
    }

    static func heldKey(_ song: Song) -> String { song.title.lowercased() + "\n" + song.artist.lowercased() }

    /// A leader's picks for a group: each Songbook song becomes the group's own song, a copy with an id of its own, so the group can edit or
    /// delete it and every member gets it from the server. Answers how many were added; a song refused by `add` (the limit) stops the rest.
    @discardableResult
    func copySongbookSongs(_ ids: [String], toGroup id: UUID) -> Int {
        var added = 0
        for songID in ids {
            guard let song = state.song(songID), song.starter else { continue }
            guard addGroupCopy(of: song, group: id) != nil else { break }
            added += 1
        }
        return added
    }
}
