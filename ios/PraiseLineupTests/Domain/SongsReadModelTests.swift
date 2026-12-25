import StarterSongs
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-743, piece 1): at 5,000 songs search and the first Library open are as quick as at 400, and nothing looks different. A song
/// keeps its own tags with no limit on how many songs do, and Library's list, tabs, tags and search text are built once per edit. The speeds
/// are the nightly Library journeys (`PerformanceUITests`); these pin that the faster answers are the answers the screen gave before.
@MainActor
final class SongsReadModelTests: XCTestCase {
    private func largeStore(songs: Int) -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-library-\(UUID().uuidString)")
        let store = Store(directory: dir, reset: true)
        store.seedTwoGroups()
        store.seedLargeChurch(songs: songs)
        return (store, dir)
    }

    func testASongKeepsItsTagsAcrossTheLimitTheOldCacheHad() {
        let songs = (0..<5000).map { i -> Song in
            var s = SampleGroup.allStarters[0]
            s.id = "s\(i)"
            s.chordPro = "{tag: Tag\(i % 7)}\n{comment: song \(i)}\n" + s.chordPro
            return s
        }
        XCTAssertEqual(songs[4999].tags, ["Tag\(4999 % 7)"])
        XCTAssertEqual(songs[0].tags, ["Tag0"], "the first song's tags are still there after 5,000 songs were made")
    }

    func testTagsFollowTheChartAndAreNotSavedBesideIt() throws {
        var song = SampleGroup.allStarters[0]
        song.chordPro = "{tag: Fast}\n" + song.chordPro
        XCTAssertEqual(song.tags, ["Fast"])
        let json = try JSONEncoder().encode(song)
        XCTAssertFalse(String(decoding: json, as: UTF8.self).contains("\"tags\""), "the chart holds the tags")
        XCTAssertEqual(try JSONDecoder().decode(Song.self, from: json).tags, ["Fast"], "a saved song reads them from its chart")
        song.chordPro = song.chordPro.replacingOccurrences(of: "{tag: Fast}\n", with: "")
        XCTAssertEqual(song.tags, [])
    }

    /// Intent (PLS-1192): the search index built off the main thread before the first letter answers what the screen's own rules answer: the
    /// songs that match, in the tab's order, and A to Z by `LibraryHome.alphabeticalOrder`.
    func testAWarmedModelAnswersWhatTheScreenRulesAnswer() async {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = SongsReadModel(SongsModelBuild.parts(store.libraryInputs()))
        XCTAssertFalse(model.isWarm)
        await model.warm()
        XCTAssertTrue(model.isWarm)
        for chip in model.chips {
            let tab = model.songs(in: chip)
            let alphabetical = LibraryHome.alphabeticalOrder(tab).map { tab[$0] }
            for query in ["", "grace", "G", "a", "d♯", "no such song"] {
                let ids = { (songs: [LibrarySong]) in songs.filter { SongSearch.matches($0.song, query: query) }.map(\.id) }
                XCTAssertEqual(model.rows(in: chip, query: query, picked: []).map(\.id), ids(tab), "\(chip) \(query)")
                XCTAssertEqual(model.rows(in: chip, query: query, picked: [], alphabetical: true).map(\.id), ids(alphabetical), "\(chip) \(query) A to Z")
            }
        }
    }

    func testSearchAnswersWhatTheScreenAnsweredBefore() {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = store.library
        for chip in model.chips {
            let tab = model.songs(in: chip)
            XCTAssertFalse(tab.isEmpty, chip)
            for query in ["", "grace", "GRACE", " grace ", "G", "a", "d♯", "newton", "no such song"] {
                XCTAssertEqual(
                    model.rows(in: chip, query: query, picked: []).map(\.id), tab.filter { SongSearch.matches($0.song, query: query) }.map(\.id),
                    "\(chip) \(query)")
                // The count and first rows a search across libraries shows come from the same songs as the library it opens (PLS-1152).
                let rows = model.rows(in: chip, query: query, picked: [], alphabetical: true)
                let found = model.firstMatches(in: chip, query: query, limit: 4)
                XCTAssertEqual(found.count, rows.count, "\(chip) \(query)")
                XCTAssertEqual(found.first.map(\.id), rows.prefix(4).map(\.id), "\(chip) \(query)")
            }
        }
    }

    func testPickedTagsKeepOnlySongsWithEveryOne() {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = store.library
        let tags = model.tags(in: "All")
        XCTAssertTrue(tags.contains("Communion"), "the seeded church tags a third of its songs")
        let picked: Set<String> = [SongTags.key("communion")]
        let rows = model.rows(in: "All", query: "", picked: picked)
        XCTAssertFalse(rows.isEmpty)
        XCTAssertTrue(rows.allSatisfy { $0.song.tags.contains("Communion") })
        XCTAssertEqual(rows.count, model.songs(in: "All").filter { $0.song.tags.contains("Communion") }.count)
    }

    func testTheModelIsBuiltOncePerEdit() throws {
        let (store, dir) = largeStore(songs: 60)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = store.library
        XCTAssertTrue(store.library === first, "a redraw with no edit reads the model it has")
        store.recordSync(at: .now, since: nil)
        XCTAssertTrue(store.library === first, "the end of a sync round is no edit of the list")
        var song = try XCTUnwrap(store.songs.first { $0.own != true && !$0.starter })
        let before = first.songs(in: "All").count
        song.title = "Brand new title"
        store.mutate { state in if let i = state.customSongs.firstIndex(where: { $0.id == song.id }) { state.customSongs[i] = song } }
        let next = store.library
        XCTAssertFalse(next === first, "an edit builds it again")
        XCTAssertEqual(next.songs(in: "All").count, before)
        XCTAssertEqual(next.rows(in: "All", query: "brand new", picked: []).map(\.id), [song.id])
    }

    /// Intent (issue #1000, the scan test's "the library holds the one scanned song"): a song saved from Import songs is in Library as
    /// soon as Library shows again. Playing alone and in the sample church before sign-in no sync write follows the save, so the save
    /// itself must build the list again.
    func testASongSavedFromTheImportReviewIsListedAtOnce() {
        for start in ["Just me", "the sample church's leader"] {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-library-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            let store = Store(directory: dir, reset: true)
            if start == "Just me" { store.startJustMe(starterSongs: false) } else { store.setIdentity(.leader) }
            XCTAssertEqual(store.library.songs(in: "All").map(\.id), [], "\(start): Library is shown, and empty, before the save")
            var song = SampleGroup.allStarters[0]
            song.id = "typed-\(song.id)"
            song.starter = false
            XCTAssertTrue(store.add(song, to: .mine), "\(start): Save keeps the song")
            XCTAssertEqual(store.library.songs(in: "All").map(\.id), [song.id], "\(start): Library lists the saved song")
        }
    }

    /// Intent (PLS-1237): a model a write built on another thread and warmed, and one the next read built itself, answer every question as one built
    /// from nothing does, whatever the scope, order, search or picked tags, so no list depends on whether the background build ran first or on what
    /// the model before it had worked out for the songs the writes left as they were.
    func testAModelBuiltAfterWritesAnswersAsOneBuiltFromNothingDoes() async {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        await store.library.warm()
        var songs = store.songs
        songs[3].title = "Grace changed"
        songs[40].title = "\u{2019}Zebra crossing"
        songs[41].title = "Aardvark"
        for song in [songs[3], songs[40], songs[41]] { store.saveEdited(song) }
        store.addTarget = .mine
        XCTAssertTrue(store.add(Song(id: "added-late", title: "Grace anew", artist: "Trad", key: "G", time: "4/4", bpm: 80, chordPro: "[G]La")))
        let besides = Set(store.songs.prefix(5).map(\.id))
        func scopes(_ model: SongsReadModel) -> [SongScope] {
            let sheets: [SongScope] = [.listed(), .listed(besides: besides), .setlist(besides: besides)]
            return model.chips.map { SongScope.library($0) } + sheets + sheets.flatMap { sheet in model.sources(in: sheet).map { .source($0, of: sheet) } }
        }
        func check(_ model: SongsReadModel, _ label: String) {
            let fresh = SongsReadModel(SongsModelBuild.parts(store.libraryInputs()))
            for scope in scopes(fresh) {
                for query in ["", "grace", "G", "d♯", "zebra", "no such song"] {
                    for order in [SongSort.scope, .alphabetical, .recent, .source] {
                        XCTAssertEqual(
                            model.rows(in: scope, query: query, order: order), fresh.rows(in: scope, query: query, order: order),
                            "\(label) \(scope) \(query) \(order)")
                    }
                }
                XCTAssertEqual(model.tags(in: scope), fresh.tags(in: scope), "\(label) \(scope) tags")
                XCTAssertEqual(model.sources(in: scope), fresh.sources(in: scope), "\(label) \(scope) sources")
                if case .library(let chip) = scope {
                    XCTAssertEqual(
                        model.sections(in: chip, tags: []).map { [$0.letter] + $0.songs.map(\.id) },
                        fresh.sections(in: chip, tags: []).map { [$0.letter] + $0.songs.map(\.id) },
                        "\(label) \(chip) sections")
                }
            }
        }
        check(store.library, "built by the read")
        await store.libraryIsReady()
        songs[5].title = "A later change"
        store.saveEdited(songs[5])
        await store.libraryIsReady()
        XCTAssertTrue(store.library.isWarm)
        check(store.library, "built in the background")
        XCTAssertTrue(store.library.rows(in: .library("All"), query: "Grace changed").ids.contains(songs[3].id), "the write is in the answer")
    }

    /// Intent (PLS-1194): the count a library shows under a search across libraries is the count its own list opens with, and both are the number of
    /// songs of that tab that `SongSearch.matches`, the rule a short list applies to one song at a time.
    func testTheCountUnderALibraryIsTheCountItsListOpensWith() {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = store.library
        for chip in model.chips {
            for query in ["", "g", "grace", "a"] {
                let expected = model.songs(in: chip).filter { SongSearch.matches($0.song, query: query) }
                let opened = model.rows(in: .library(chip), query: query)
                XCTAssertEqual(opened.count, expected.count, "\(chip) \(query): the opened library's count")
                XCTAssertEqual(opened.ids, expected.map(\.id), "\(chip) \(query): its rows")
                XCTAssertEqual(model.firstMatches(in: chip, query: query, limit: 3).count, expected.count, "\(chip) \(query): the count under it in a search")
            }
        }
    }

    /// Intent (PLS-1237): Add from library lists the listed songs a setlist can still take: none already in it, and none that is the leader's own
    /// copy of a group song (the group's copy stands for it), while Library lists both.
    func testASetlistScopeLeavesOutWhatTheSetlistHoldsAndTheSongAGroupCopyStandsFor() throws {
        let (store, dir) = largeStore(songs: 50)
        defer { try? FileManager.default.removeItem(at: dir) }
        store.mutate { $0.account?.church?.role = .leader }
        store.addTarget = .mine
        XCTAssertTrue(
            store.add(Song(id: "my-wayfaring", title: "Wayfaring Stranger", artist: "Trad", key: "Em", time: "4/4", bpm: 72, chordPro: "[Em]I'm a poor")))
        let copy = try XCTUnwrap(store.copyToGroup("my-wayfaring", group: try XCTUnwrap(store.state.account?.church?.id)))
        let besides = Set(store.songs.prefix(10).map(\.id))
        let model = store.library
        let offered = model.rows(in: .setlist(besides: besides), query: "").ids
        XCTAssertTrue(besides.isDisjoint(with: offered), "a song already in the setlist is not offered")
        XCTAssertFalse(offered.contains("my-wayfaring"), "the leader's own song is not offered beside the group's copy of it")
        XCTAssertTrue(offered.contains(copy.id), "the group's copy is offered")
        let listed = model.rows(in: .listed(), query: "").ids
        XCTAssertTrue(listed.contains("my-wayfaring") && listed.contains(copy.id), "Library lists both")
        XCTAssertEqual(offered.count, listed.filter { !besides.contains($0) && $0 != "my-wayfaring" }.count)
    }

    /// Intent (PLS-1237): a song's parsed chart follows its text, and church.json holds no parsed chart.
    func testASongsParsedChartFollowsItsTextAndIsNotSaved() throws {
        var song = SampleGroup.allStarters[0]
        let first = song.chart.meta["title"]
        let copy = song
        song.chordPro = "{title: Another}\n[G]Hello"
        XCTAssertEqual(song.chart.meta["title"], "Another")
        XCTAssertEqual(copy.chart.meta["title"], first, "a copy made before the edit keeps its own chart")
        let json = String(decoding: try JSONEncoder().encode(song), as: UTF8.self)
        XCTAssertFalse(json.lowercased().contains("parsed"))
    }
}
