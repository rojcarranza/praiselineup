import Foundation

/// The libraries-first Library (PLS-765): Library opens on the person's libraries with one search across them, and each library opens
/// on its own list.
public enum LibraryHome: Sendable {
    /// The charts in Recently opened, newest first.
    public static let recentLimit = 10

    /// Songs a library shows under its name in a search across libraries before "See all".
    public static let resultsPerLibrary = 4

    /// The first letter a song sits under in A to Z: its title without leading quotes, in capitals; anything that is not a letter goes under #.
    public static func letter(of title: String) -> String {
        let trimmed = title.drop { "’'\"“‘".contains($0) }
        guard let first = trimmed.first?.uppercased().first, first.isLetter,
            let base = String(first).folding(options: .diacriticInsensitive, locale: nil).first,
            ("A"..."Z").contains(base)
        else { return "#" }
        return String(base)
    }

    /// A song's title as A to Z sorts it: without leading quotes.
    private static func sortTitle(_ song: LibrarySong) -> String { String(song.song.title.drop { "’'\"“‘".contains($0) }) }

    /// The one definition of the A-to-Z order, for two songs and their `sortTitle`s: by title, then by writers, then by id.
    private static func precedes(_ a: LibrarySong, _ left: String, _ b: LibrarySong, _ right: String) -> Bool {
        let order = left.localizedStandardCompare(right)
        if order != .orderedSame { return order == .orderedAscending }
        return (a.song.artist, a.song.id) < (b.song.artist, b.song.id)
    }

    /// Whether `a` comes before `b` A to Z: the order `alphabeticalOrder` sorts by, for one pair.
    public static func isAlphabetical(_ a: LibrarySong, before b: LibrarySong) -> Bool { precedes(a, sortTitle(a), b, sortTitle(b)) }

    /// The positions of `songs` A to Z: by title without leading quotes, then by writers, then by id, so the order never depends on how
    /// the store listed them.
    public static func alphabeticalOrder(_ songs: [LibrarySong]) -> [Int] {
        let titles = songs.map(sortTitle)
        return songs.indices.sorted { precedes(songs[$0], titles[$0], songs[$1], titles[$1]) }
    }

    /// The songs under each letter in order, # last.
    public static func sections(_ sorted: [LibrarySong]) -> [(letter: String, songs: [LibrarySong])] {
        sections(sorted) { letter(of: $0.song.title) }
    }

    /// The same, with the letter of each song read from `letterOf`, for a caller that holds them.
    public static func sections(_ sorted: [LibrarySong], letterOf: (LibrarySong) -> String) -> [(letter: String, songs: [LibrarySong])] {
        var sections: [(letter: String, songs: [LibrarySong])] = []
        var others: [LibrarySong] = []
        for song in sorted {
            let letter = letterOf(song)
            if letter == "#" {
                others.append(song)
            } else if sections.last?.letter == letter {
                sections[sections.count - 1].songs.append(song)
            } else {
                sections.append((letter, [song]))
            }
        }
        return others.isEmpty ? sections : sections + [("#", others)]
    }

    /// Newest first. A song with no date comes after every dated one, the later-listed first, since a new song is listed last.
    public static func recentlyAdded(_ songs: [LibrarySong]) -> [LibrarySong] { recentOrder(songs.map(\.song.addedAt)).map { songs[$0] } }

    /// The positions of songs added on `dates`, newest first, by the rule of `recentlyAdded`.
    public static func recentOrder(_ dates: [Date?]) -> [Int] {
        dates.indices.sorted { a, b in
            switch (dates[a], dates[b]) {
            case (let x?, let y?) where x != y: return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a > b
            }
        }
    }

    /// The ids in Recently opened after opening `id`: it moves to the front, and the list keeps `recentLimit` charts.
    public static func recording(_ id: String, in list: [String]) -> [String] {
        Array(([id] + list.filter { $0 != id }).prefix(recentLimit))
    }
}

/// One library on the home: where its songs come from, its name and its tile.
public struct LibraryEntry: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case group(UUID)
        case mine, catalog, songbook
    }
    /// The chip `SongsReadModel` holds this library's songs under.
    public let id: String
    public let kind: Kind
    public let name: String
    public let count: Int

    public var groupID: UUID? { if case .group(let id) = kind { id } else { nil } }

    public init(id: String, kind: Kind, name: String, count: Int) {
        self.id = id
        self.kind = kind
        self.name = name
        self.count = count
    }
}

extension [LibraryEntry] {
    /// The library a song is listed in, for the tile at the end of its row in a list that mixes libraries.
    public func entry(of song: LibrarySong) -> LibraryEntry? {
        first { entry in
            switch (entry.kind, song.owner) {
            case (.mine, .mine), (.catalog, .catalog), (.songbook, .starter): true
            case (.group(let id), .group): song.groupID == id
            default: false
            }
        }
    }
}

/// Where Library is: its home, or one library by `LibraryEntry.id`.
public enum LibraryPlace: Hashable, Sendable {
    case home
    case library(String)
}

/// Where Library was left, kept by Library's own column. It is only memory of a place; nothing is saved.
@MainActor @Observable
public final class LibraryNav {
    /// nil until Library first opens, then it takes `Store.libraryStart`.
    public var place: LibraryPlace?
    /// A search carried from "See all" into the library it opened.
    public var carriedQuery = ""

    public init() {}
}

/// The charts opened last, kept on this device only and never synced.
@MainActor @Observable
public final class RecentlyOpened {
    private let defaults: UserDefaults
    private static let key = "recentlyOpenedCharts"
    public private(set) var ids: [String]

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        ids = defaults.stringArray(forKey: Self.key) ?? []
    }

    public func opened(_ id: String) {
        guard ids.first != id else { return }
        ids = LibraryHome.recording(id, in: ids)
        defaults.set(ids, forKey: Self.key)
    }

    /// Forgets the charts of songs that are not on this device any more.
    public func forget(allBut songs: Set<String>) {
        let kept = ids.filter(songs.contains)
        guard kept != ids else { return }
        ids = kept
        defaults.set(ids, forKey: Self.key)
    }

    /// This device is erased: no chart was opened yet, as on a new install.
    public func forgetAll() {
        ids = []
        defaults.removeObject(forKey: Self.key)
    }
}
