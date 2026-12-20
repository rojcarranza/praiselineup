import Foundation

/// What Library draws, built once per edit of the store (and once a listed licence ends) and not once per redraw (PLS-743): the rows each tab holds, the tabs, each tab's
/// tags and the text a search reads. A search then costs one pass over the rows' text; at 5,000 songs the old redraw rebuilt and parsed all
/// of it for every letter typed (693 ms a letter, against 22 ms at 400 songs).
@MainActor
final class LibraryModel {
    /// The libraries in order, as `LibraryScreen` lists them ("All" is the list a search across libraries reads): "All", "Mine", a group's id, "Catalog", "Starter", or the church or band tab.
    let chips: [String]
    /// When the first licence among the listed catalog songs ends: that song leaves Library then, so the model is built again.
    let until: Date?
    private let all: [LibrarySong]
    private let rowsByChip: [String: [Int]]
    private let indexByID: [String: Int]
    private var tagsByChip: [String: [String]] = [:]
    /// What a first search reads, built on first use or ahead of it by `warm()` (below).
    private var built: SearchIndex?
    private var warming = false
    private var searchIndex: SearchIndex {
        if let built { return built }
        let index = Self.buildIndex(all, rowsByChip)
        built = index
        return index
    }
    private var textBytes: [[UInt8]] { searchIndex.textBytes }
    private var alphabeticalRank: [Int] { searchIndex.rank }

    /// UTF-8 of each song's folded text (searched by bytes: `String.contains` took 10 µs a song, 54 ms a letter at 5,000 songs), each song's
    /// place A to Z and each tab's songs in that order. Building it costs about 10 µs a song, which a person's first letter after a store
    /// write paid at 5,000 songs: the store builds a new model per write, so this is built once per model, beside the first letter.
    private struct SearchIndex: Sendable {
        let textBytes: [[UInt8]]
        let rank: [Int]
        let alphabetical: [String: [Int]]
    }

    private nonisolated static func buildIndex(_ all: [LibrarySong], _ rowsByChip: [String: [Int]]) -> SearchIndex {
        var rank = [Int](repeating: 0, count: all.count)
        for (position, i) in LibraryHome.alphabeticalOrder(all).enumerated() { rank[i] = position }
        return SearchIndex(
            textBytes: all.map { Array(searchText(of: $0.song).utf8) }, rank: rank,
            alphabetical: rowsByChip.mapValues { $0.sorted { rank[$0] < rank[$1] } })
    }

    /// Whether the search index is built.
    var isWarm: Bool { built != nil }

    /// Builds the search index off the main thread, so the first letter typed finds it ready (PLS-1192: at 5,000 songs it was built inside that
    /// letter's 0.166 s). A letter typed before it is done builds the same index itself, so the answer never depends on this having run.
    func warm() async {
        guard built == nil, !warming else { return }
        warming = true
        defer { warming = false }
        let songs = all
        let rows = rowsByChip
        let index = await Task.detached(priority: .utility) { Self.buildIndex(songs, rows) }.value
        if built == nil { built = index }
    }
    private lazy var tagKeys: [Set<String>] = all.map { Set($0.song.tags.map(SongTags.key)) }

    /// `chips` and `rows(for:)` come from the store, which knows which tab holds which song; this holds them.
    init(songs: [LibrarySong], chips: [String], holds: (String, LibrarySong) -> Bool) {
        all = songs
        self.chips = chips
        until = songs.compactMap(\.song.licence?.until).min()
        var byChip: [String: [Int]] = [:]
        for chip in chips { byChip[chip] = songs.indices.filter { holds(chip, songs[$0]) } }
        rowsByChip = byChip
        indexByID = Dictionary(songs.indices.map { (songs[$0].song.id, $0) }) { first, _ in first }
    }

    /// How many songs the library lists in all.
    var count: Int { all.count }

    /// The song with this id, wherever it is listed; nil when Library does not list it (it was removed, or it is of a group this person left).
    func song(id: String) -> LibrarySong? { indexByID[id].map { all[$0] } }

    /// How many songs the tab holds, before a search and the tags.
    func count(in chip: String) -> Int { rowsByChip[chip]?.count ?? 0 }

    /// The songs the tab holds, before a search and the tags.
    func songs(in chip: String) -> [LibrarySong] { (rowsByChip[chip] ?? []).map { all[$0] } }

    /// Every tag on the songs of the tab once, in alphabetical order.
    func tags(in chip: String) -> [String] {
        if let known = tagsByChip[chip] { return known }
        let tags = SongTags.all(in: songs(in: chip).map(\.song))
        tagsByChip[chip] = tags
        return tags
    }

    /// The tab's songs that match the search and have every picked tag (picked by `SongTags.key`), in the tab's order, or A to Z
    /// (`LibraryHome.alphabeticalOrder`), which is sorted once per build of the model and not once per redraw.
    func rows(in chip: String, query: String, picked: Set<String>, alphabetical: Bool = false) -> [LibrarySong] {
        let indices = alphabetical ? alphabeticalIndices(in: chip) : rowsByChip[chip] ?? []
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty || !picked.isEmpty else { return indices.map { all[$0] } }
        let match = matcher(for: q)
        return indices.filter { i in match(i) && (picked.isEmpty || picked.isSubset(of: tagKeys[i])) }.map { all[$0] }
    }

    /// How many of the tab's songs match the search, and the first `limit` of them A to Z: what a search across libraries shows under each
    /// library. It builds no row for the rest, as `rows(in:query:picked:alphabetical:)` does for thousands of songs on every letter typed.
    func firstMatches(in chip: String, query: String, limit: Int) -> (count: Int, first: [LibrarySong]) {
        let match = matcher(for: query.trimmingCharacters(in: .whitespaces))
        var count = 0
        var first: [LibrarySong] = []
        for i in alphabeticalIndices(in: chip) where match(i) {
            count += 1
            if first.count < limit { first.append(all[i]) }
        }
        return (count, first)
    }

    /// Whether song `i` answers the (trimmed) query: its title or writers hold it, or it is the key the query names. `rows` and `firstMatches`
    /// share this, so a library's count under a search and the list it opens agree.
    private func matcher(for q: String) -> (Int) -> Bool {
        guard !q.isEmpty else { return { _ in true } }
        let needle = Array(Self.fold(q).utf8)
        let byKey = q.count <= 2 ? KeyNames.normalized(q) : nil
        let texts = textBytes
        return { i in Self.contains(texts[i], needle) || self.all[i].song.key == byKey }
    }

    private static func contains(_ text: [UInt8], _ needle: [UInt8]) -> Bool {
        guard text.count >= needle.count else { return false }
        return text.withUnsafeBufferPointer { t in needle.withUnsafeBufferPointer { n in memmem(t.baseAddress, t.count, n.baseAddress, n.count) != nil } }
    }

    private func alphabeticalIndices(in chip: String) -> [Int] {
        searchIndex.alphabetical[chip] ?? []
    }

    /// Case folded and composed, so "é" typed as one character finds a title that stores it as "e" and an accent (a Mac file name, Hangul),
    /// which a byte search would otherwise miss.
    private nonisolated static func fold(_ text: String) -> String {
        text.folding(options: .caseInsensitive, locale: .current).precomposedStringWithCanonicalMapping
    }

    /// Title and artist on two lines, so a search of one line never matches across the two.
    private nonisolated static func searchText(of song: Song) -> String { fold(song.title + "\n" + song.artist) }
}
