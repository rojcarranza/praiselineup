import Foundation

/// Whose song a Library row is. A catalog song is the licensed catalog's (library layer 3), not the group's.
enum LibraryOwner: Hashable {
    case mine, starter, catalog
    case group(String)

    var tag: String? {
        switch self {
        case .mine: "Mine"
        case .starter: nil
        case .catalog: String(localized: "Catalog")
        case .group(let name): name
        }
    }
}

struct LibrarySong: Identifiable {
    var song: Song
    var owner: LibraryOwner
    /// The group that owns the song, by id: names are not unique, so marks and chips find a group's look by this (PLS-89).
    var groupID: UUID?
    var id: String { song.id }
}

extension Array where Element == LibrarySong {
    /// Library's All list order: songs of the person's own and of their groups, then the licensed catalog, then the Songbook, so a
    /// group's first song is never hundreds of rows down once the Songbook grows. Stable, so each part keeps its order.
    func ownFirst() -> [LibrarySong] {
        func rank(_ owner: LibraryOwner) -> Int {
            switch owner {
            case .mine, .group: 0
            case .catalog: 1
            case .starter: 2
            }
        }
        return enumerated().sorted { (rank($0.element.owner), $0.offset) < (rank($1.element.owner), $1.offset) }.map(\.element)
    }
}
