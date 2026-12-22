import XCTest

@testable import PraiseLineup

/// The speed of every list of songs at 5,000 songs, as the work a screen does on the main thread (PLS-1237, from the speed budgets of
/// `docs/TECH-SPEC.md` section 16: a letter within 0.15 s on a Release build, a Debug simulator build being several times slower):
/// a letter in Library, a letter in Add from library, one song write with the redraw that follows it, and a second read of every song's chart.
/// The store here writes no file: saving church.json is the write's other main-thread cost (about 65 ms a save at 5,000 songs, and a song save
/// saves twice), and it is not the read model's. Medians over several runs (the write test takes the best of its rounds), so one slow frame of the Mac's load does not fail it.
/// On the commit before the songs read model (`SongsReadModel`) the same calls cost, on this simulator: a letter in Add from library 55 to 63 ms,
/// a song write and the redraw right after it 160 ms (about 80 ms with the model, of which the build of the rows is 60), and 5,000 chart reads after the first 571 ms; a letter in Library was already 4 to 5 ms there.
/// Each screen's call is the one the screen makes: `LibraryListView` and `AddToLineupSheet` ask `songs(in:query:tags:)` and `tags(in:)`.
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
                let found = model.songs(in: .library("All"), query: query, tags: [])
                _ = model.tags(in: "All")
                if query == "g" { XCTAssertGreaterThan(found.count, 0, "the letter finds songs, so the measured work was a search") }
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
                let found = model.songs(in: .setlist(besides: besides), query: query, tags: [])
                _ = model.tags(in: .setlist(besides: besides))
                if query == "g" { XCTAssertGreaterThan(found.count, 0, "the letter finds songs, so the measured work was a search") }
            }
        }
        print("PL-SPEED add letters \(times)")
        XCTAssertLessThan(median(times), 15, "a letter in Add from library, ms on the main thread")
    }

    /// The redraw right after a write, before any background build has had a turn: the read builds the rows itself, from what the model
    /// before it worked out for the songs that did not change, so it does not fold, sort or parse all 5,000 songs again.
    func testOneSongWriteAndTheRedrawRightAfterItStayUnderTheBudget() async {
        var times: [Double] = []
        for round in 0..<5 {
            var song = store.songs[10 + round]
            song.title = "Changed title \(round)"
            let write = ms { store.saveEdited(song) }
            let redraw = ms {
                let found = store.library.songs(in: .library("All"), query: "changed", tags: [])
                XCTAssertTrue(found.rows.contains { $0.song.id == song.id }, "the redraw shows the write")
                _ = store.songs.count
            }
            times.append(write + redraw)
            print("PL-SPEED write \(write) redraw \(redraw)")
            await store.libraryIsReady()
        }
        // The best of the rounds: the Mac running other work only adds time to a round, so the fastest is the one that is the code's own.
        XCTAssertLessThan(times.min() ?? .infinity, 100, "one song write and the redraw right after it, ms on the main thread")
    }

    /// A letter typed once the background build the write started has finished.
    func testALetterAfterAWriteAndItsBuildStaysUnderTheBudget() async {
        var song = store.songs[20]
        song.title = "Glorious changed"
        store.saveEdited(song)
        await store.libraryIsReady()
        let model = store.library
        let times = Self.letters.map { query in ms { _ = model.songs(in: .library("All"), query: query, tags: []) } }
        print("PL-SPEED letters after a write \(times)")
        XCTAssertLessThan(median(times), 25, "a letter in Library after a write, ms on the main thread")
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
