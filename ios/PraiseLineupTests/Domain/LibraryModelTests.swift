import XCTest

@testable import PraiseLineup

/// Intent (PLS-743, piece 1): at 5,000 songs search and the first Library open are as quick as at 400, and nothing looks different. A song
/// keeps its own tags with no limit on how many songs do, and Library's list, tabs, tags and search text are built once per edit. The speeds
/// are the nightly Library journeys (`PerformanceUITests`); these pin that the faster answers are the answers the screen gave before.
@MainActor
final class LibraryModelTests: XCTestCase {
    private func largeStore(songs: Int) -> (ChurchStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-library-\(UUID().uuidString)")
        let store = ChurchStore(directory: dir, reset: true)
        store.seedTwoGroups()
        store.seedLargeChurch(songs: songs)
        return (store, dir)
    }

    func testASongKeepsItsTagsAcrossTheLimitTheOldCacheHad() {
        let songs = (0..<5000).map { i -> Song in
            var s = SampleChurch.allStarters[0]
            s.id = "s\(i)"
            s.chordPro = "{tag: Tag\(i % 7)}\n{comment: song \(i)}\n" + s.chordPro
            return s
        }
        XCTAssertEqual(songs[4999].tags, ["Tag\(4999 % 7)"])
        XCTAssertEqual(songs[0].tags, ["Tag0"], "the first song's tags are still there after 5,000 songs were made")
    }

    func testTagsFollowTheChartAndAreNotSavedBesideIt() throws {
        var song = SampleChurch.allStarters[0]
        song.chordPro = "{tag: Fast}\n" + song.chordPro
        XCTAssertEqual(song.tags, ["Fast"])
        let json = try JSONEncoder().encode(song)
        XCTAssertFalse(String(decoding: json, as: UTF8.self).contains("\"tags\""), "the chart holds the tags")
        XCTAssertEqual(try JSONDecoder().decode(Song.self, from: json).tags, ["Fast"], "a saved song reads them from its chart")
        song.chordPro = song.chordPro.replacingOccurrences(of: "{tag: Fast}\n", with: "")
        XCTAssertEqual(song.tags, [])
    }

    /// Intent (PLS-1192): the search index built off the main thread before the first letter gives the answers a model that builds it on the
    /// first letter gives, in the same order.
    func testAWarmedModelAnswersAsAColdOneDoes() async {
        let (store, dir) = largeStore(songs: 300)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cold = store.makeLibraryModel()
        let warm = store.makeLibraryModel()
        XCTAssertFalse(warm.isWarm)
        await warm.warm()
        XCTAssertTrue(warm.isWarm)
        XCTAssertFalse(cold.isWarm, "a model nobody warmed builds its index on the first letter")
        for chip in warm.chips {
            for query in ["", "grace", "G", "a", "d♯", "no such song"] {
                for alphabetical in [false, true] {
                    XCTAssertEqual(
                        warm.rows(in: chip, query: query, picked: [], alphabetical: alphabetical).map(\.id),
                        cold.rows(in: chip, query: query, picked: [], alphabetical: alphabetical).map(\.id), "\(chip) \(query)")
                }
                XCTAssertEqual(
                    warm.firstMatches(in: chip, query: query, limit: 4).first.map(\.id), cold.firstMatches(in: chip, query: query, limit: 4).first.map(\.id))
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
                    model.rows(in: chip, query: query, picked: []).map(\.id), tab.filter { LibraryScreen.matches($0.song, query: query) }.map(\.id),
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
            let store = ChurchStore(directory: dir, reset: true)
            if start == "Just me" { store.startJustMe(starterSongs: false) } else { store.setIdentity(.leader) }
            XCTAssertEqual(store.library.songs(in: "All").map(\.id), [], "\(start): Library is shown, and empty, before the save")
            var song = SampleChurch.allStarters[0]
            song.id = "typed-\(song.id)"
            song.starter = false
            XCTAssertTrue(store.add(song, to: .mine), "\(start): Save keeps the song")
            XCTAssertEqual(store.library.songs(in: "All").map(\.id), [song.id], "\(start): Library lists the saved song")
        }
    }
}
