import XCTest

@testable import PraiseLineup

/// The speed of every list of songs at 5,000 songs, as the work a screen does on the main thread (PLS-1237, from the speed budgets of
/// `docs/TECH-SPEC.md` section 16: a letter within 0.15 s on a Release build, a Debug simulator build being several times slower):
/// a letter in Library, a letter in Add from library, one song write with the redraw that follows it, and a second read of every song's chart.
/// The store here writes no file: saving church.json is the write's other main-thread cost (about 65 ms a save at 5,000 songs, and a song save
/// saves twice), and it is not the read model's. Medians over several runs, so one slow frame of the Mac's load does not fail it. Before the songs read model (`SongsReadModel`) a write cost
/// the main thread 0.2 s with the file and the redraw 0.18 s more, a letter in Add from library 17 to 22 ms, and 5,000 chart reads 0.68 s, each time.
@MainActor
final class SongsSpeedTests: XCTestCase {
    private var store: ChurchStore!

    override func setUp() async throws {
        store = ChurchStore(directory: nil)
        store.seedTwoGroups()
        store.seedLargeChurch(songs: 5000)
        _ = store.library
        await store.libraryIsReady()
    }

    override func tearDown() async throws {
        store = nil
    }

    /// Milliseconds the main thread spends in `body`.
    private func ms(_ body: () -> Void) -> Double {
        let start = ContinuousClock.now
        body()
        let d = ContinuousClock.now - start
        return Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000
    }

    private func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }

    private static let letters = ["g", "gr", "gra", "gl", "glo"]

    func testALetterInLibraryStaysUnderTheBudget() {
        let model = store.library
        let times = Self.letters.map { query in
            ms {
                let found = model.songs(in: .library("All"), query: query, tags: [], order: .scope)
                _ = model.tags(in: "All")
                XCTAssertLessThanOrEqual(found.rows.count, found.count)
            }
        }
        print("PL-SPEED library letters \(times)")
        XCTAssertLessThan(median(times), 25, "a letter in Library, ms on the main thread")
    }

    func testALetterInAddFromLibraryStaysUnderTheBudget() {
        let besides = Set(store.songs.prefix(20).map(\.id))
        let times = Self.letters.map { query in
            ms {
                let model = store.library
                let found = model.songs(in: .setlist(besides: besides), query: query, tags: [], order: .alphabetical)
                _ = model.tags(in: .setlist(besides: besides))
                XCTAssertFalse(found.rows.contains { besides.contains($0.song.id) })
            }
        }
        print("PL-SPEED add letters \(times)")
        XCTAssertLessThan(median(times), 15, "a letter in Add from library, ms on the main thread")
    }

    func testOneSongWriteAndTheRedrawAfterItStayUnderTheBudget() async {
        var times: [Double] = []
        for round in 0..<5 {
            var song = store.songs[10 + round]
            song.title = "Changed title \(round)"
            let write = ms { store.saveEdited(song) }
            await store.libraryIsReady()
            let redraw = ms {
                _ = store.library.songs(in: .library("All"), query: "g", tags: [], order: .scope)
                _ = store.songs.count
            }
            times.append(write + redraw)
            print("PL-SPEED write \(write) redraw \(redraw)")
        }
        XCTAssertLessThan(median(times), 50, "one song write and the redraw after it, ms on the main thread")
    }

    func testASecondReadOfEverySongsChartDoesNoParsing() {
        let songs = store.songs
        for song in songs { _ = song.chart }
        let again = ms { for song in songs { _ = song.chart } }
        let keys = ms { for song in songs { _ = song.originalKey } }
        print("PL-SPEED charts again \(again) keys \(keys)")
        XCTAssertLessThan(again, 20, "5,000 chart reads after the first, ms")
        XCTAssertLessThan(keys, 100, "5,000 original keys, ms")
    }
}
