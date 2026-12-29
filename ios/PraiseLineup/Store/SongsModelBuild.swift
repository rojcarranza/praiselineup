import Domain
import Foundation

/// What the read model is built from: a copy of the store's state and the few answers that need the store itself, taken on the main thread
/// in a moment, so the rest of the build (which walks every song) can run on another thread. A value copy of the state shares its arrays
/// and changes nothing the store does next.
struct SongsModelInputs: @unchecked Sendable {
    let state: SavedState
    let several: Bool
    let isJustMe: Bool
    let groupChip: String
    let groupIDs: [String]
    let leader: Bool
}

/// The tabs of Library and the songs each holds, as `LibraryScreen` shows them: with two or more groups All, Mine, each group, Catalog and
/// Starter; otherwise All, Mine, the church or band tab, Catalog and Starter (PRD L, PLS-310, PLS-493, PLS-524). The Starter tab (shown as
/// Songbook) is always there and lists every Songbook song, so a person can browse it; while the Songbook switch is off, All and the other tabs
/// hold only the Songbook songs picked into the lists (PLS-923). A function of its inputs alone, so the model a write builds in the background
/// and the one a read builds in the draw are the same.
enum SongsModelBuild {
    nonisolated static func parts(_ inputs: SongsModelInputs) -> SongsParts {
        let state = inputs.state
        let library = state.library
        let listed = state.listedSongs(of: library)
        let open = state.openLibrarySongs(from: listed)
        var songs = inputs.several ? state.librarySongs(open: open) : open
        let browseOnly: Set<String>
        if state.showStarterSongs != true {
            let listedIDs = Set(songs.map(\.song.id))
            let unpicked = state.songbookSongs(of: library).filter { !listedIDs.contains($0.id) }
            songs += unpicked.map { LibrarySong(song: $0, owner: .starter, groupID: nil) }
            browseOnly = Set(unpicked.map(\.id))
        } else {
            browseOnly = []
        }
        let removable = state.removableSongIDs(leader: inputs.leader)
        let copied = Set(state.customSongs.lazy.filter { $0.own == true && $0.groupCopies?.isEmpty == false && state.groupCopy(of: $0.id) != nil }.map(\.id))
        let mine = listed.contains { $0.own == true } ? ["Mine"] : []
        let catalog = songs.contains { $0.owner == .catalog } ? ["Catalog"] : []
        if inputs.several {
            return SongsParts(
                songs: songs, chips: ["All"] + mine + inputs.groupIDs + catalog + ["Starter"], listed: listed, removable: removable, copied: copied,
                openGroup: state.account?.church?.id
            ) { chip, entry in
                switch chip {
                case "All": !browseOnly.contains(entry.song.id)
                case "Mine": entry.owner == .mine
                case "Catalog": entry.owner == .catalog
                case "Starter": entry.owner == .starter
                default: entry.groupID?.uuidString == chip
                }
            }
        }
        let groupChip = inputs.groupChip
        return SongsParts(
            songs: songs, chips: ["All"] + mine + (inputs.isJustMe ? [] : [groupChip]) + catalog + ["Starter"], listed: listed, removable: removable,
            copied: copied
        ) { chip, entry in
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

extension SavedState {
    /// The open group's copy of a song of this person's, while the group still lists it; nil for any other song.
    func groupCopy(of songID: String) -> Song? {
        guard let group = account?.church?.id, let own = customSongs.first(where: { $0.id == songID && $0.own == true }),
            let linked = own.groupCopies?[group.uuidString]
        else { return nil }
        let id = currentSongID(linked)
        return customSongs.first { $0.id == id && $0.own != true && $0.archived != true }
    }

    /// The songs this phone lists from songs already listed, the open group's, this person's own and the starter songs, each with its owner (PRD screen 10).
    func openLibrarySongs(from listed: [Song]) -> [LibrarySong] {
        let open = account?.church?.name ?? ""
        let openID = account?.church?.id
        return listed.map { song -> LibrarySong in
            let mine = song.own == true
            let group = !mine && !song.starter && !song.isCatalog
            let owner: LibraryOwner = mine ? .mine : song.starter ? .starter : song.isCatalog ? .catalog : .group(open)
            return LibrarySong(song: song, owner: owner, groupID: group ? openID : nil)
        }.ownFirst()
    }

    /// The open group's rows and every other group's, each with its owner. Songs of a group that is not open show as the group last saved
    /// them. The licensed catalog is one list for every church, so a catalog song shows once, from whichever church group holds it first.
    func librarySongs(open: [LibrarySong]) -> [LibrarySong] {
        var all = open
        var listed = Set(all.map(\.song.id))
        let now = PLClock.now
        for group in visibleParked.values.sorted(by: { $0.church.name < $1.church.name }) {
            all += group.songs.filter { $0.archived != true }.map { LibrarySong(song: $0, owner: .group(group.church.name), groupID: group.church.id) }
            let catalog = (group.rows.sync?.catalog ?? []).filter { $0.archived != true && $0.licence?.isRunning(at: now) != false && !listed.contains($0.id) }
            all += catalog.map { LibrarySong(song: $0, owner: .catalog, groupID: nil) }
            listed.formUnion(catalog.map(\.id))
        }
        return all.ownFirst()
    }

    /// The groups this person is in: the open one and every parked one that is not hidden.
    var groupCount: Int { (account?.church == nil ? 0 : 1) + visibleParked.count }

    /// The Songbook as the picker and the Songbook tab list it: every Songbook song the app carries or the server sent, A to Z.
    var songbookSongs: [Song] { songbookSongs(of: library) }

    /// `songbookSongs` from a `library` already read.
    func songbookSongs(of library: [Song]) -> [Song] {
        let songs = library.filter { $0.starter && $0.archived != true }
        return LibraryHome.alphabeticalOrder(songs.map { LibrarySong(song: $0, owner: .starter, groupID: nil) }).map { songs[$0] }
    }

    /// Every song a person with this role may delete, found in one pass.
    func removableSongIDs(leader: Bool) -> Set<String> { Set(customSongs.lazy.filter { mayRemove($0, leader: leader) }.map(\.id)) }

    /// Whether this person may delete the song: their own, a group song when they lead the group, or one the server never took, which only this
    /// phone holds and nobody else could delete. Starter songs never.
    func mayRemove(_ song: Song, leader: Bool) -> Bool {
        !song.starter && (song.own == true || leader || (isSynced && !Self.isServerID(song.id)))
    }
}
