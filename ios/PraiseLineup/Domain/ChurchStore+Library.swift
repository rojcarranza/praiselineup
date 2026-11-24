import Foundation

extension ChurchStore {
    /// What Library draws, built again only after a write to the store or once a listed catalog song's licence ends, so typing a search or picking a tag reads it instead of building it.
    var library: LibraryModel {
        _ = state // a screen that reads this redraws when the state changes, as it did reading the songs
        if let cache = libraryCache, cache.writes == libraryWrites, cache.model.until.map({ $0 > Date() }) ?? true { return cache.model }
        let model = makeLibraryModel()
        libraryCache = (libraryWrites, model)
        return model
    }

    /// The tabs and the songs each holds, as `LibraryScreen` showed them: with two or more groups All, Mine, each group, Catalog and Starter;
    /// otherwise All, Mine, the church or band tab, Catalog and Starter (PRD L, PLS-310, PLS-493, PLS-524).
    private func makeLibraryModel() -> LibraryModel {
        let several = hasSeveralGroups
        let songs = several ? librarySongs : openLibrarySongs
        let starter = showStarterSongs ? ["Starter"] : []
        let mine = hasOwnSongs ? ["Mine"] : []
        let catalog = songs.contains { $0.owner == .catalog } ? ["Catalog"] : []
        if several {
            return LibraryModel(songs: songs, chips: ["All"] + mine + groups.map { $0.id.uuidString } + catalog + starter) { chip, entry in
                switch chip {
                case "All": true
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
            case "Starter" where showStarterSongs: entry.song.starter
            default: true
            }
        }
    }
}
