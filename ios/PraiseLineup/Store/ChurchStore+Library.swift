import Foundation

extension ChurchStore {
    /// What Library draws, built again only after a write to the songs, the groups or the practice area (team tempos) or once a listed
    /// catalog song's licence ends, so typing a search or picking a tag reads it instead of building it. A screen that reads it is redrawn
    /// by those writes only.
    var library: LibraryModel {
        reading(.songs, .groups, .practice) { _ in
            untracked {
                if let cache = libraryCache, cache.revision == libraryRevision, cache.model.until.map({ $0 > Date() }) ?? true {
                    return cache.model
                }
                let model = makeLibraryModel()
                libraryCache = (libraryRevision, model)
                return model
            }
        }
    }

    /// The tabs and the songs each holds, as `LibraryScreen` showed them: with two or more groups All, Mine, each group, Catalog and Starter;
    /// otherwise All, Mine, the church or band tab, Catalog and Starter (PRD L, PLS-310, PLS-493, PLS-524).
    /// The Starter tab (shown as Songbook) is always there and lists every Songbook song, so a person can browse it; while the Songbook switch
    /// is off, All and the other tabs hold only the Songbook songs picked into the lists (PLS-923).
    func makeLibraryModel() -> LibraryModel {
        let several = hasSeveralGroups
        var songs = several ? librarySongs : openLibrarySongs
        let browseOnly: Set<String>
        if !showStarterSongs {
            let listed = Set(songs.map(\.song.id))
            let unpicked = songbookSongs.filter { !listed.contains($0.id) }
            songs += unpicked.map { LibrarySong(song: $0, owner: .starter, groupID: nil) }
            browseOnly = Set(unpicked.map(\.id))
        } else {
            browseOnly = []
        }
        let starter = ["Starter"]
        let mine = hasOwnSongs ? ["Mine"] : []
        let catalog = songs.contains { $0.owner == .catalog } ? ["Catalog"] : []
        if several {
            return LibraryModel(songs: songs, chips: ["All"] + mine + groups.map { $0.id.uuidString } + catalog + starter) { chip, entry in
                switch chip {
                case "All": !browseOnly.contains(entry.song.id)
                case "Mine": entry.owner == .mine
                case "Catalog": entry.owner == .catalog
                case "Starter": entry.owner == .starter
                default: entry.groupID?.uuidString == chip
                }
            }
        }
        let groupChip = words.libraryChip
        return LibraryModel(songs: songs, chips: ["All"] + mine + (isJustMe ? [] : [groupChip]) + catalog + starter) { chip, entry in
            switch chip {
            case "Mine": entry.song.own == true
            case "Catalog": entry.owner == .catalog
            case groupChip: !entry.song.starter && !entry.song.isCatalog && entry.song.own != true
            case "Starter": entry.song.starter
            default: !browseOnly.contains(entry.song.id)
            }
        }
    }
}
