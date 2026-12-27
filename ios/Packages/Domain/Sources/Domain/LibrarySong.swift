import Foundation

/// Whose song a Library row is. A catalog song is the licensed catalog's (library layer 3), not the group's.
public enum LibraryOwner: Hashable, Sendable {
    case mine, starter, catalog
    case group(String)

    public var tag: String? {
        switch self {
        case .mine: "Mine"
        case .starter: nil
        case .catalog: String(localized: "Catalog")
        case .group(let name): name
        }
    }
}

public struct LibrarySong: Identifiable, Sendable {
    public var song: Song
    public var owner: LibraryOwner
    /// The group that owns the song, by id: names are not unique, so marks and chips find a group's look by this (PLS-89).
    public var groupID: UUID?
    public var id: String { song.id }

    public init(song: Song, owner: LibraryOwner, groupID: UUID? = nil) {
        self.song = song
        self.owner = owner
        self.groupID = groupID
    }
}

/// The library a new song is saved in (`Store.newSongHome`).
public enum SongHome: Hashable, Sendable {
    case mine
    /// nil is the sample church, which no account holds.
    case group(UUID?)
}

extension LibrarySong {
    /// Whether a new song saved in `home` may hold part of this one (docs/PRD.md section 8, rules 1 and 6): a group's song stays in that group,
    /// nobody copies a catalog song, and the person's own and the Songbook's go anywhere.
    public func mayGo(into home: SongHome) -> Bool {
        switch owner {
        case .mine, .starter: true
        case .catalog: false
        case .group: home == .group(groupID)
        }
    }
}

extension Array where Element == LibrarySong {
    /// Library's All list order: songs of the person's own and of their groups, then the licensed catalog, then the Songbook, so a
    /// group's first song is never hundreds of rows down once the Songbook grows. Stable, so each part keeps its order.
    public func ownFirst() -> [LibrarySong] {
        var own: [LibrarySong] = []
        var catalog: [LibrarySong] = []
        var starter: [LibrarySong] = []
        for entry in self {
            switch entry.owner {
            case .mine, .group: own.append(entry)
            case .catalog: catalog.append(entry)
            case .starter: starter.append(entry)
            }
        }
        return own + catalog + starter
    }
}
