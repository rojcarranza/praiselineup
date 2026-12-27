import ChordKit
import Foundation

/// Where a query looks: one library's tab, every listed song, or the listed songs a setlist can still take.
public enum SongScope: Hashable, Sendable {
    /// A tab of Library, by the chip `SongsReadModel.chips` names it with: "All", "Mine", a group's id, "Catalog", "Starter" or the church tab.
    case library(String)
    /// Every song the lists offer (`Store.songs`), less the ones named, in the order the store lists them.
    case listed(besides: Set<String> = [])
    /// Add from library: the listed songs not named (the ones already in the setlist), and not an own song whose group's copy stands for it
    /// (PLS-517).
    case setlist(besides: Set<String>)
    /// Combine songs: the listed songs that may go into a new song saved there (`LibrarySong.mayGo(into:)`).
    case mix(SongHome)
    /// The songs of another scope that one library holds, by its chip: a song sheet with that source button picked (issue #1260).
    indirect case source(String, of: SongScope)
}

/// How a query orders what it finds: the scope's own order, A to Z by `LibraryHome.alphabeticalOrder`, newest added first, or each library's
/// songs together, the libraries as `SongsReadModel.sources(in:)` orders them and A to Z in each.
public enum SongSort: Hashable, Sendable { case scope, alphabetical, recent, source }

/// What a query found: the ids of the first `limit` songs (all of them with no limit), in order, and how many songs matched in all.
public struct SongRows: Equatable, Sendable {
    public let ids: [String]
    public let count: Int
}

/// What a `SongsReadModel` holds before any search is built: the rows, the tabs and which rows each tab holds. Plain values, so it can be made
/// off the main thread from a copy of the store's state (`SongsModelBuild`) and handed to the model whole.
public struct SongsParts: Sendable {
    public var songs: [LibrarySong]
    public var chips: [String]
    public var rowsByChip: [String: [Int]]
    public var listed: [Song]
    public var removable: Set<String>
    public var copied: Set<String>
    public var indexByID: [String: Int]
    public var listedIndices: [Int]
    public var until: Date?
    public var hasOwnSongs: Bool

    /// `holds` says which tab holds a song. `listed` is the store's listed songs, which parts built from library rows alone take from them.
    /// `openGroup` is the group whose songs `listed` has. A Songbook song edited offline keeps its id, so a row of another group can share its id
    /// with a listed song: the id is then the listed song's, or the song sheets of one group's date would offer the other group's song.
    public init(
        songs: [LibrarySong], chips: [String], listed: [Song]? = nil, removable: Set<String> = [], copied: Set<String> = [], openGroup: UUID? = nil,
        holds: (String, LibrarySong) -> Bool
    ) {
        self.songs = songs
        self.chips = chips
        self.removable = removable
        self.copied = copied
        until = songs.compactMap(\.song.licence?.until).min()
        var byChip: [String: [Int]] = [:]
        for chip in chips { byChip[chip] = songs.indices.filter { holds(chip, songs[$0]) } }
        rowsByChip = byChip
        let elsewhere = { (row: Int) in songs[row].groupID != nil && songs[row].groupID != openGroup }
        let byID = Dictionary(songs.indices.map { (songs[$0].song.id, $0) }) { elsewhere($0) && !elsewhere($1) ? $1 : $0 }
        indexByID = byID
        let listedSongs = listed ?? songs.map(\.song)
        self.listed = listedSongs
        listedIndices = listedSongs.compactMap { byID[$0.id] }
        hasOwnSongs = listedSongs.contains { $0.own == true }
    }
}

/// The one place every list of songs reads from, built once per write to the songs, groups or practice area (and once a listed licence ends)
/// and not once per redraw (PLS-743, PLS-1234 part 3). It holds the listed songs and a lookup by id, the songs of each Library tab, A to Z
/// order, the folded text a search reads, each song's tags, the tags of each scope, and the ids a person may delete. Library, Add from
/// library, Build a setlist, Combine and the song editor's tag list ask it one question, `rows`, so they share one search rule
/// (`SongSearch`) and a count that is the length of what they show. At 5,000 songs the old redraw rebuilt and parsed all of it for every
/// letter typed (693 ms a letter, against 22 ms at 400 songs).
///
/// The store builds it after a song write off the main thread (`Store.library`); the parts a letter reads are built there too, or on
/// first use when a draw or a letter asks first, so the answers never depend on which came first.
@MainActor
public final class SongsReadModel {
    /// The libraries in order, as `LibraryScreen` lists them ("All" is the list a search across libraries reads): "All", "Mine", a group's id, "Catalog", "Starter", or the church or band tab.
    public let chips: [String]
    /// When the first licence among the listed catalog songs ends: that song leaves Library then, so the model is built again.
    public let until: Date?
    /// The songs every list offers, in the store's order (`SavedState.listedSongs`): what `Store.songs` answers.
    public let listed: [Song]
    /// The ids of the songs this person may delete: their own, and a group's when they lead it (`Store.canRemove`).
    public let removable: Set<String>
    /// Whether any listed song is the person's own, which is what shows Library's Mine tab.
    public let hasOwnSongs: Bool
    private let all: [LibrarySong]
    private let rowsByChip: [String: [Int]]
    private let indexByID: [String: Int]
    /// Where each listed song sits in `all`, in `listed` order.
    private let listedIndices: [Int]
    /// The own songs a group's copy stands in for, which a setlist does not offer.
    private let copied: Set<String>
    private var tagsByScope: [SongScope: [String]] = [:]
    private var sourcesByScope: [SongScope: [String]] = [:]
    /// The libraries' chips in the order a song sheet's source buttons stand (issue #1260): the groups, Mine, Catalog, Starter.
    private let libraries: [String]
    /// Where each song's library stands in `libraries`; a song no library holds comes after them all.
    private lazy var libraryOf: [Int] = {
        var found = [Int](repeating: libraries.count, count: all.count)
        for (place, chip) in libraries.enumerated().reversed() { for i in rowsByChip[chip] ?? [] { found[i] = place } }
        return found
    }()
    /// What the A-to-Z lists and a search read, each built on first use or ahead of it by `warm()`: every song's place A to Z, each tab's songs in
    /// that order, and the UTF-8 of every song's folded text (searched by bytes: `String.contains` took 10 µs a song, 54 ms a letter at 5,000
    /// songs). Building them costs about 10 µs a song in all, which the first letter after a store write paid at 5,000 songs (PLS-1192).
    private var rank: [Int]?
    private var alphabeticalByChip: [String: [Int]] = [:]
    private var alphabeticalListed: [Int]?
    private var searchBytes: [[UInt8]]?
    /// The letter each song sits under in A to Z (`LibraryHome.letter(of:)`), and a library's songs under their letters for the tags picked.
    private var letters: [String]?
    private var sectionsByKey: [SectionsKey: [(letter: String, songs: [LibrarySong])]] = [:]
    private struct SectionsKey: Hashable {
        let chip: String
        let picked: Set<String>
    }
    private var warming = false

    private var alphabeticalRank: [Int] {
        if let rank { return rank }
        let built = Self.rank(of: all, carry: carry)
        rank = built
        return built
    }

    private var textBytes: [[UInt8]] {
        if let searchBytes { return searchBytes }
        let built = Self.bytes(of: all, carry: carry)
        searchBytes = built
        return built
    }

    /// What the model before this one worked out for a song, kept for the songs a write left as they were: a write changes a few songs, and
    /// folding, sorting and parsing all 5,000 again on the main thread was the redraw after it (`SongsSpeedTests`).
    /// Only a song with the same title and writers takes it, so the answers are those of a model built with none.
    public struct Carry: Sendable {
        public let songs: [LibrarySong]
        public let index: [String: Int]
        public var bytes: [[UInt8]]?
        public var letters: [String]?
        public var rank: [Int]?

        public func earlier(of entry: LibrarySong) -> Int? {
            guard let j = index[entry.song.id], songs[j].song.title == entry.song.title, songs[j].song.artist == entry.song.artist else { return nil }
            return j
        }
    }

    private var carry: Carry?

    /// What this model has worked out so far, for the one built after it.
    public func carrying() -> Carry { Carry(songs: all, index: indexByID, bytes: searchBytes, letters: letters, rank: rank) }

    /// Every song's place A to Z. Songs the earlier model placed keep their order among themselves, and the changed ones are placed among
    /// them, which is the order a sort of all of them gives because the order is a total one (title, writers, id).
    private nonisolated static func rank(of all: [LibrarySong], carry: Carry?) -> [Int] {
        var order: [Int]
        if let carry, let earlier = carry.rank {
            var kept: [(rank: Int, at: Int)] = []
            var changed: [Int] = []
            for i in all.indices {
                if let j = carry.earlier(of: all[i]) { kept.append((earlier[j], i)) } else { changed.append(i) }
            }
            if changed.count * 8 <= all.count {
                order = kept.sorted { $0.rank < $1.rank }.map(\.at)
                for i in changed {
                    var low = 0
                    var high = order.count
                    while low < high {
                        let mid = (low + high) / 2
                        if LibraryHome.isAlphabetical(all[order[mid]], before: all[i]) { low = mid + 1 } else { high = mid }
                    }
                    order.insert(i, at: low)
                }
            } else {
                order = LibraryHome.alphabeticalOrder(all)
            }
        } else {
            order = LibraryHome.alphabeticalOrder(all)
        }
        var rank = [Int](repeating: 0, count: all.count)
        for (position, i) in order.enumerated() { rank[i] = position }
        return rank
    }

    private nonisolated static func letters(of all: [LibrarySong], carry: Carry?) -> [String] {
        all.map { entry in
            if let carry, let letters = carry.letters, let j = carry.earlier(of: entry) { return letters[j] }
            return LibraryHome.letter(of: entry.song.title)
        }
    }

    private nonisolated static func bytes(of all: [LibrarySong], carry: Carry?) -> [[UInt8]] {
        all.map { entry in
            if let carry, let bytes = carry.bytes, let j = carry.earlier(of: entry) { return bytes[j] }
            return Array(SongSearch.text(of: entry.song).utf8)
        }
    }

    /// Whether `warm()` has filled what the A-to-Z lists and a search read.
    public var isWarm: Bool { rank != nil && searchBytes != nil && letters != nil && alphabeticalByChip.count == rowsByChip.count && alphabeticalListed != nil }

    /// Builds all of it off the main thread, so the first letter typed finds it ready (PLS-1192: at 5,000 songs it was built inside that
    /// letter's 0.166 s). Anything a draw or a letter asked for first is built there as before, so the answers never depend on this having run.
    public func warm() async {
        guard !isWarm, !warming else { return }
        warming = true
        defer { warming = false }
        let songs = all
        let rows = rowsByChip
        let listedAt = listedIndices
        let earlier = carry
        let (builtRank, builtBytes, builtLetters, orders, listedOrder) = await Task.detached(priority: .utility) {
            let rank = Self.rank(of: songs, carry: earlier)
            let orders = rows.mapValues { $0.sorted { rank[$0] < rank[$1] } }
            return (rank, Self.bytes(of: songs, carry: earlier), Self.letters(of: songs, carry: earlier), orders, listedAt.sorted { rank[$0] < rank[$1] })
        }.value
        if rank == nil { rank = builtRank }
        if searchBytes == nil { searchBytes = builtBytes }
        if letters == nil { letters = builtLetters }
        alphabeticalByChip.merge(orders) { current, _ in current }
        if alphabeticalListed == nil { alphabeticalListed = listedOrder }
        carry = nil
    }
    private lazy var tagKeys: [Set<String>] = all.map { Set($0.song.tags.map(SongTags.key)) }

    /// `earlier` is the model this one follows: what it worked out for songs that did not change is not worked out again (`Carry`).
    public init(_ parts: SongsParts, after earlier: SongsReadModel? = nil) {
        carry = earlier?.carrying()
        all = parts.songs
        chips = parts.chips
        let own = ["Mine", "Catalog", "Starter"]
        libraries = parts.chips.filter { $0 != "All" && !own.contains($0) } + own.filter(parts.chips.contains)
        removable = parts.removable
        copied = parts.copied
        until = parts.until
        rowsByChip = parts.rowsByChip
        indexByID = parts.indexByID
        listed = parts.listed
        listedIndices = parts.listedIndices
        hasOwnSongs = parts.hasOwnSongs
    }

    /// `chips` and `holds` come from the caller, which knows which tab holds which song; this holds them.
    public convenience init(
        songs: [LibrarySong], chips: [String], listed: [Song]? = nil, removable: Set<String> = [], copied: Set<String> = [],
        holds: (String, LibrarySong) -> Bool
    ) {
        self.init(SongsParts(songs: songs, chips: chips, listed: listed, removable: removable, copied: copied, holds: holds))
    }

    /// How many songs the library lists in all.
    public var count: Int { all.count }

    /// The song with this id, wherever it is listed; nil when Library does not list it (it was removed, or it is of a group this person left).
    public func song(id: String) -> LibrarySong? { indexByID[id].map { all[$0] } }

    /// How many songs the tab holds, before a search and the tags.
    public func count(in chip: String) -> Int { rowsByChip[chip]?.count ?? 0 }

    /// The songs the tab holds, before a search and the tags.
    public func songs(in chip: String) -> [LibrarySong] { (rowsByChip[chip] ?? []).map { all[$0] } }

    /// Every tag on the songs of the tab once, in alphabetical order.
    public func tags(in chip: String) -> [String] { tags(in: .library(chip)) }

    /// Every tag on the songs of the scope once, in alphabetical order, spelled as the first song that has it spells it.
    public func tags(in scope: SongScope) -> [String] {
        if let known = tagsByScope[scope] { return known }
        let tags = SongTags.all(tagsOf: ordered(scope, by: .scope).lazy.map { self.all[$0].song.tags })
        tagsByScope[scope] = tags
        return tags
    }

    /// The libraries with a song in the scope, by chip, in the order a song sheet's source buttons stand: the group, Mine, the Catalog, the
    /// Songbook.
    public func sources(in scope: SongScope) -> [String] {
        if let known = sourcesByScope[scope] { return known }
        let held = Set(ordered(scope, by: .scope).map { libraryOf[$0] })
        let found = libraries.indices.filter(held.contains).map { libraries[$0] }
        sourcesByScope[scope] = found
        return found
    }

    /// The one question every list asks: the songs of `scope` that match the search and have every picked tag (picked by `SongTags.key`), in
    /// `order`. `ids` holds the first `limit` of them, and `count` how many matched in all, so a header's number and the list under it are
    /// the same answer. A to Z and Recently added are sorted once per build of the model and not once per redraw.
    public func rows(in scope: SongScope, query: String, tags picked: Set<String> = [], order: SongSort = .scope, limit: Int? = nil) -> SongRows {
        let found = matching(in: scope, query: query, picked: picked, order: order, limit: limit)
        return SongRows(ids: found.indices.map { all[$0].song.id }, count: found.count)
    }

    /// `rows` as Library draws them, each with its owner.
    public func songs(
        in scope: SongScope, query: String, tags picked: Set<String> = [], order: SongSort = .scope, limit: Int? = nil
    ) -> (count: Int, rows: [LibrarySong]) {
        let found = matching(in: scope, query: query, picked: picked, order: order, limit: limit)
        return (found.count, found.indices.map { all[$0] })
    }

    /// The tab's songs, A to Z, under the letter each starts with, # last, for the tags picked: what Library lists when nothing is searched.
    /// Built once per build of the model and set of picked tags, not once per redraw.
    public func sections(in chip: String, tags picked: Set<String>) -> [(letter: String, songs: [LibrarySong])] {
        let key = SectionsKey(chip: chip, picked: picked)
        if let known = sectionsByKey[key] { return known }
        let letters = self.letters ?? Self.letters(of: all, carry: carry)
        self.letters = letters
        let built = LibraryHome.sections(songs(in: .library(chip), query: "", tags: picked, order: .alphabetical).rows) { letters[self.indexByID[$0.id] ?? 0] }
        if sectionsByKey.count >= 16 { sectionsByKey.removeAll() }
        sectionsByKey[key] = built
        return built
    }

    /// The tab's songs that match the search and have every picked tag, in the tab's order or A to Z.
    public func rows(in chip: String, query: String, picked: Set<String>, alphabetical: Bool = false) -> [LibrarySong] {
        songs(in: .library(chip), query: query, tags: picked, order: alphabetical ? .alphabetical : .scope).rows
    }

    /// How many of the tab's songs match the search, and the first `limit` of them A to Z: what a search across libraries shows under each
    /// library. It builds no row for the rest, as `rows(in:query:picked:alphabetical:)` does for thousands of songs on every letter typed.
    public func firstMatches(in chip: String, query: String, limit: Int) -> (count: Int, first: [LibrarySong]) {
        let found = songs(in: .library(chip), query: query, order: .alphabetical, limit: limit)
        return (found.count, found.rows)
    }

    private func matching(in scope: SongScope, query: String, picked: Set<String>, order: SongSort, limit: Int?) -> (indices: [Int], count: Int) {
        let q = SongSearch.trimmed(query)
        let match = matcher(for: q)
        let filtering = !q.isEmpty || !picked.isEmpty
        var found: [Int] = []
        var count = 0
        for i in ordered(scope, by: order) where !filtering || (match(i) && (picked.isEmpty || SongTags.matches(keys: tagKeys[i], picked: picked))) {
            count += 1
            if limit.map({ found.count < $0 }) ?? true { found.append(i) }
        }
        return (found, count)
    }

    /// Whether song `i` answers the (trimmed) query: `SongSearch`'s rule, read from the songs' folded bytes.
    private func matcher(for q: String) -> (Int) -> Bool {
        guard !q.isEmpty else { return { _ in true } }
        let needle = Array(SongSearch.fold(q).utf8)
        let byKey = SongSearch.key(named: q)
        let texts = textBytes
        return { i in Self.contains(texts[i], needle) || self.all[i].song.key == byKey }
    }

    private static func contains(_ text: [UInt8], _ needle: [UInt8]) -> Bool {
        guard text.count >= needle.count else { return false }
        return text.withUnsafeBufferPointer { t in needle.withUnsafeBufferPointer { n in memmem(t.baseAddress, t.count, n.baseAddress, n.count) != nil } }
    }

    /// Whether the song at position `i`, one of `whole(of: scope)`, is in the scope.
    private func holds(_ i: Int, in scope: SongScope) -> Bool {
        switch scope {
        case .library: true
        case .listed(let besides): !besides.contains(all[i].song.id)
        case .setlist(let besides): !besides.contains(all[i].song.id) && !copied.contains(all[i].song.id)
        case .mix(let home): all[i].mayGo(into: home)
        case .source(let chip, let scope): libraryOf[i] < libraries.count && libraries[libraryOf[i]] == chip && holds(i, in: scope)
        }
    }

    /// The scope that leaves nothing out which this one narrows: a tab, or every listed song.
    private func whole(of scope: SongScope) -> SongScope {
        switch scope {
        case .library: scope
        case .listed, .setlist, .mix: .listed()
        case .source(_, let scope): whole(of: scope)
        }
    }

    /// What each scope holds in each order asked, kept because a list asks the same few on every letter typed: a song sheet the songs it may offer
    /// and those of the picked source.
    private var orderedByScope: [OrderedScope: [Int]] = [:]
    private struct OrderedScope: Hashable {
        let scope: SongScope
        let order: SongSort
    }

    /// The positions in `all` the scope holds, in that order. Every order places two songs by the songs alone, so a narrowed scope keeps the
    /// order of the whole one and is never sorted itself.
    private func ordered(_ scope: SongScope, by order: SongSort) -> [Int] {
        let key = OrderedScope(scope: scope, order: order)
        if let known = orderedByScope[key] { return known }
        let whole = whole(of: scope)
        let found = scope == whole ? sorted(whole, by: order) : ordered(whole, by: order).filter { holds($0, in: scope) }
        if orderedByScope.count >= 16 { orderedByScope.removeAll() }
        orderedByScope[key] = found
        return found
    }

    /// `ordered` for a tab or every listed song.
    private func sorted(_ whole: SongScope, by order: SongSort) -> [Int] {
        let chip: String? = if case .library(let chip) = whole { chip } else { nil }
        let rows = chip.map { rowsByChip[$0] ?? [] } ?? listedIndices
        switch order {
        case .scope: return rows
        case .alphabetical:
            if let known = chip.map({ alphabeticalByChip[$0] }) ?? alphabeticalListed { return known }
            let sorted = rows.sorted { alphabeticalRank[$0] < alphabeticalRank[$1] }
            if let chip { alphabeticalByChip[chip] = sorted } else { alphabeticalListed = sorted }
            return sorted
        case .recent: return LibraryHome.recentOrder(rows.map { all[$0].song.addedAt }).map { rows[$0] }
        case .source:
            var byLibrary = [[Int]](repeating: [], count: libraries.count + 1)
            for i in ordered(whole, by: .alphabetical) { byLibrary[libraryOf[i]].append(i) }
            return byLibrary.flatMap { $0 }
        }
    }
}
