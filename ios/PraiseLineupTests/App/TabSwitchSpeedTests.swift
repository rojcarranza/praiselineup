import Observation
import StarterSongs
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-567): switching tabs took 0.6 to 1.1 s in a church of 400 songs. Three parts of the fix change what the app answers, so they
/// are pinned here with the large church the speed test draws: a song found by id is the song the library holds, a chart's tags are read once
/// and read again after an edit, and the end of a sync round redraws no screen but the one that shows its time. The speeds themselves are
/// `PerformanceUITests.testTabSwitches`, in the full run.
/// Set from an observation's change handler, which is not on the main actor.
final class Flag: @unchecked Sendable { var value = false }

@MainActor
final class TabSwitchSpeedTests: XCTestCase {
    private func largeStore(songs: Int = 90) -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-speed-\(UUID().uuidString)")
        let store = Store(directory: dir, reset: true)
        store.seedTwoGroups()
        store.seedLargeChurch(songs: songs)
        return (store, dir)
    }

    func testFindingASongByIdAnswersWhatTheLibraryHolds() {
        let (store, dir) = largeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.mutate { state in
            // A starter whose tempo the team changed, and a bundled hymn a lineup adopted, as a signed-in church has.
            if let last = state.library.last(where: \.starter) { state.teamBpm[last.id] = 71 }
            state.sync?.adopted.insert(SampleGroup.bundled[0].id)
        }
        let state = store.state
        let library = state.library
        XCTAssertGreaterThan(library.count, 90)
        for song in library { XCTAssertEqual(state.song(song.id), song, "\(song.title)") }
        XCTAssertNil(state.song("no-such-song"))
        XCTAssertEqual(state.teamBpm.first.map { state.song($0.key)?.bpm }, 71, "the team's tempo shows on the song found by id")
    }

    func testASavedSongHidesTheStarterOfItsIdWhenFoundById() throws {
        let (store, dir) = largeStore(songs: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        var edited = try XCTUnwrap(SampleGroup.bundled.first)
        edited.title = "Edited here"
        store.mutate { $0.customSongs.append(edited) }
        XCTAssertEqual(store.state.song(edited.id)?.title, "Edited here")
        XCTAssertEqual(store.state.library.first { $0.id == edited.id }?.title, "Edited here")
    }

    func testTagsAreReadFromTheChartOnceAndAgainAfterAnEdit() {
        var song = SampleGroup.allStarters[0]
        song.chordPro = "{tag: Communion}\n{tag: Fast}\n" + song.chordPro
        XCTAssertEqual(song.tags, ChordPro.tags(in: song.chordPro))
        XCTAssertEqual(song.tags, ["Communion", "Fast"])
        XCTAssertEqual(song.tags, ["Communion", "Fast"], "a second read gives the same tags")
        song.chordPro = song.chordPro.replacingOccurrences(of: "{tag: Fast}\n", with: "{tag: Slow}\n")
        XCTAssertEqual(song.tags, ["Communion", "Slow"], "an edited chart is read again")
    }

    func testEndingASyncRoundRedrawsNoScreenThatReadsTheStore() {
        let (store, dir) = largeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let redrawn = Flag()
        withObservationTracking {
            _ = store.librarySongs.count
            _ = store.lineupDates().count
        } onChange: {
            redrawn.value = true
        }
        let ended = Date(timeIntervalSince1970: 1_800_000_000)
        let served = Date(timeIntervalSince1970: 1_799_999_000)
        store.recordSync(at: ended, since: served)
        XCTAssertFalse(redrawn.value, "the sync line's time is not what a list draws")
        XCTAssertEqual(store.lastSyncedAt, ended)
        XCTAssertEqual(store.since, served)
        XCTAssertEqual(Store(directory: dir).lastSyncedAt, ended, "the time is saved with the store")
    }

    func testThePageThatShowsWhenTheLastSyncEndedIsToldWhenAnotherRoundEnds() {
        let (store, dir) = largeStore(songs: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        let told = Flag()
        withObservationTracking {
            _ = store.lastSyncedAt
        } onChange: {
            told.value = true
        }
        store.recordSync(at: .now, since: nil)
        XCTAssertTrue(told.value)
    }
}
