import Foundation

extension ChurchStore {
    /// The Songbook songs picked into this person's lists, as Songbook ids in the order picked. Kept on this device only.
    var songbookPicks: [String] { contentState.songbookPicks }

    func isPicked(_ id: String) -> Bool { contentState.songbookPicks.contains(id) == true }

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
        let songs = contentState.library.filter { $0.starter && $0.archived != true }
        return LibraryHome.alphabeticalOrder(songs.map { LibrarySong(song: $0, owner: .starter, groupID: nil) }).map { songs[$0] }
    }

    /// The group a new song from Add song goes to, nil for the person's own songs: the chosen group, or for a leader of one group the
    /// open group, where every row of Add song adds (`newSongIsMine`). Pick from the Songbook on that sheet copies into it.
    var newSongGroup: UUID? {
        if case .group(let id) = addTarget { return id }
        return newSongIsMine ? nil : contentState.account?.church?.id
    }

    /// Saves the picker's ticks (`FirstSongs.picks`); an empty list is saved as none, so Start over and a store saved before read the same.
    func setSongbookPicks(ticked: Set<String>) {
        let picks = FirstSongs.picks(songbookPicks, ticked: ticked, listed: songbookSongs.map(\.id))
        guard picks != songbookPicks else { return }
        mutate { $0.songbookPicks = picks }
    }

    /// A Songbook song's page: Add to my songs puts it last among the picks, In my songs takes it out.
    func togglePick(_ id: String) {
        mutate { state in
            var picks = state.songbookPicks
            if let i = picks.firstIndex(of: id) { picks.remove(at: i) } else { picks.append(id) }
            state.songbookPicks = picks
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
