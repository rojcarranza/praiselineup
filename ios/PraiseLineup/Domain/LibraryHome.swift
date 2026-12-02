import Foundation

/// The libraries-first Library (PLS-765): Library opens on the person's libraries with one search across them, and each library opens
/// on its own list. It sits behind a feature switch (TECH-SPEC section 13) that stays off until the owner turns it on.
enum LibraryHome {
    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false`.
    static let switchKey = "library-home"

    /// Release builds: set to true in the release that shows the new Library to signed-out people. They have no server switch to read, so
    /// they follow this one (TECH-SPEC section 13). Debug builds turn it on for one run with `-plLibraryHome`.
    static let releaseEnabled = false

    #if DEBUG
    nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plLibraryHome")
    #else
    static let forced = false
    #endif

    /// The charts in Recently opened, newest first.
    static let recentLimit = 10

    /// Songs a library shows under its name in a search across libraries before "See all".
    static let resultsPerLibrary = 4

    /// The first letter a song sits under in A to Z: its title without leading quotes, in capitals; anything that is not a letter goes under #.
    static func letter(of title: String) -> String {
        let trimmed = title.drop { "’'\"“‘".contains($0) }
        guard let first = trimmed.first?.uppercased().first, first.isLetter, let base = String(first).folding(options: .diacriticInsensitive, locale: nil).first,
              ("A"..."Z").contains(base) else { return "#" }
        return String(base)
    }

    /// The positions of `songs` A to Z: by title without leading quotes, then by writers, then by id, so the order never depends on how
    /// the store listed them.
    static func alphabeticalOrder(_ songs: [LibrarySong]) -> [Int] {
        let titles = songs.map { String($0.song.title.drop { "’'\"“‘".contains($0) }) }
        return songs.indices.sorted { a, b in
            let order = titles[a].localizedStandardCompare(titles[b])
            if order != .orderedSame { return order == .orderedAscending }
            return (songs[a].song.artist, songs[a].song.id) < (songs[b].song.artist, songs[b].song.id)
        }
    }

    /// The songs under each letter in order, # last.
    static func sections(_ sorted: [LibrarySong]) -> [(letter: String, songs: [LibrarySong])] {
        var sections: [(letter: String, songs: [LibrarySong])] = []
        var others: [LibrarySong] = []
        for song in sorted {
            let letter = letter(of: song.song.title)
            if letter == "#" { others.append(song) }
            else if sections.last?.letter == letter { sections[sections.count - 1].songs.append(song) } else { sections.append((letter, [song])) }
        }
        return others.isEmpty ? sections : sections + [("#", others)]
    }

    /// Newest first. A song with no date comes after every dated one, the later-listed first, since a new song is listed last.
    static func recentlyAdded(_ songs: [LibrarySong]) -> [LibrarySong] {
        songs.enumerated().sorted { a, b in
            switch (a.element.song.addedAt, b.element.song.addedAt) {
            case let (x?, y?) where x != y: return x > y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.offset > b.offset
            }
        }.map(\.element)
    }

    /// The ids in Recently opened after opening `id`: it moves to the front, and the list keeps `recentLimit` charts.
    static func recording(_ id: String, in list: [String]) -> [String] {
        Array(([id] + list.filter { $0 != id }).prefix(recentLimit))
    }
}

/// One library on the home: where its songs come from, its name and its tile.
struct LibraryEntry: Identifiable, Equatable {
    enum Kind: Equatable { case group(UUID), mine, catalog, songbook }
    /// The chip `LibraryModel` holds this library's songs under.
    let id: String
    let kind: Kind
    let name: String
    let count: Int

    var groupID: UUID? { if case .group(let id) = kind { id } else { nil } }
}

extension ChurchStore {
    /// The libraries this person has, in the order Library lists them and a search ranks them: each group, then Mine, then the licensed
    /// catalog, then the Songbook. Mine is always there, so a person can add a first song; the catalog and the Songbook only while the
    /// model lists songs of them, which keeps the catalog away while its switch is off.
    var libraryEntries: [LibraryEntry] {
        let model = library
        let groupIDs = groups.map(\.church.id)
        var entries: [LibraryEntry] = []
        for chip in model.chips where chip != "All" && chip != "Mine" && chip != "Catalog" && chip != "Starter" {
            // With one group the chip is the group's word ("Church"); with several it is the group's id.
            let id = UUID(uuidString: chip) ?? state.account?.church?.id
            guard let id, groupIDs.contains(id) || state.account?.church?.id == id else { continue }
            let name = groups.first { $0.church.id == id }?.church.name ?? churchName
            entries.append(LibraryEntry(id: chip, kind: .group(id), name: name, count: model.count(in: chip)))
        }
        entries.append(LibraryEntry(id: "Mine", kind: .mine, name: libraryName, count: model.count(in: "Mine")))
        if model.chips.contains("Catalog") {
            entries.append(LibraryEntry(id: "Catalog", kind: .catalog, name: String(localized: "Catalog"), count: model.count(in: "Catalog")))
        }
        if model.chips.contains("Starter") {
            let songbook = String(localized: "Songbook")
            entries.append(LibraryEntry(id: "Starter", kind: .songbook, name: songbook, count: model.count(in: "Starter")))
        }
        return entries
    }

    /// Where Library opens: straight on the group for a person in one group, on Mine for Just me, on the home otherwise.
    var libraryStart: LibraryPlace { libraryPlace(nil, in: libraryEntries) }

    /// Where Library is: where it was left while that library is still listed, else where it opens. Library's column and the iPad
    /// sidebar both read it, so they agree on a library that went away.
    func libraryPlace(_ remembered: LibraryPlace?, in entries: [LibraryEntry]) -> LibraryPlace {
        switch remembered {
        case .home?: return .home
        case .library(let id)? where entries.contains(where: { $0.id == id }): return .library(id)
        default:
            if hasSeveralGroups { return .home }
            return .library(entries.first { $0.groupID != nil }?.id ?? "Mine")
        }
    }

    /// Whether the person may add songs to this library: Mine always, a group only for its leaders.
    func canAdd(to entry: LibraryEntry) -> Bool {
        switch entry.kind {
        case .mine: true
        case .group(let id): groupsToAddTo.contains { $0.church.id == id }
        case .catalog, .songbook: false
        }
    }
}

extension [LibraryEntry] {
    /// The library a song is listed in, for the tile at the end of its row in a list that mixes libraries.
    func entry(of song: LibrarySong) -> LibraryEntry? {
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
enum LibraryPlace: Hashable {
    case home
    case library(String)
}

/// Where Library was left, shared by Library's own column and the iPad sidebar's library rows. It is only memory of a place; nothing is saved.
@MainActor @Observable
final class LibraryNav {
    /// nil until Library first opens, then it takes `ChurchStore.libraryStart`.
    var place: LibraryPlace?
    /// A search carried from "See all" into the library it opened.
    var carriedQuery = ""
}

/// The charts opened last, kept on this device only and never synced.
@MainActor @Observable
final class RecentlyOpened {
    private let defaults: UserDefaults
    private static let key = "recentlyOpenedCharts"
    private(set) var ids: [String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = defaults.stringArray(forKey: Self.key) ?? []
    }

    func opened(_ id: String) {
        guard ids.first != id else { return }
        ids = LibraryHome.recording(id, in: ids)
        defaults.set(ids, forKey: Self.key)
    }

    /// This device is erased: no chart was opened yet, as on a new install.
    func forgetAll() {
        ids = []
        defaults.removeObject(forKey: Self.key)
    }
}
