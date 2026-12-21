// Which writes tell which readers to redraw: a screen that reads one area of the store is told only when that area is written.

import Observation
import XCTest

@testable import PraiseLineup

/// Intent (PLS-1091 item 6, second half): "Stop a write in one area redrawing screens that read another", as PLS-1086's program measured it with
/// `withObservationTracking`. A read is one `read` closure; it is told to redraw (`onChange` ran) or not after one write. The store is the
/// two-group seed (`seedTwoGroups`); the song, group and values are the ones that seed holds.
@MainActor
final class StoreRedrawTests: XCTestCase {
    private var dir: URL!
    private let ownSong = "own-wayfaring"
    private let churchSong = "11111111-1111-1111-1111-111111111111"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-redraw-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func seeded() -> ChurchStore {
        // A folder of its own for each store, so a second one in the same test does not read the first one's saved file.
        let store = ChurchStore(directory: dir.appendingPathComponent(UUID().uuidString, isDirectory: true))
        store.seedTwoGroups()
        return store
    }

    /// True when `write` told the reader to redraw.
    private func told(_ store: ChurchStore, reading read: @escaping (ChurchStore) -> Void, after write: (ChurchStore) -> Void) -> Bool {
        let redraws = Redraws()
        withObservationTracking({ read(store) }, onChange: { redraws.count += 1 })
        write(store)
        return redraws.count > 0
    }

    /// `onChange` runs outside the main actor, so the count sits in a box that says it is safe to share.
    private final class Redraws: @unchecked Sendable { var count = 0 }

    private let drawing = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))

    private func draw(_ store: ChurchStore) { store.setInk([drawing], for: ownSong, key: "D", capo: 0, lyricsOnly: false) }
    private func note(_ store: ChurchStore) { store.setLineNote("Hold the last chord", for: churchSong, section: 0, line: 0) }
    private func endSyncRound(_ store: ChurchStore) { store.recordSync(at: Date(timeIntervalSince1970: 1_700_000_000), since: nil) }
    private func addSong(_ store: ChurchStore) {
        _ = store.add(Song(id: "own-new", title: "New", artist: "Ruth", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello"))
    }
    private func markProgress(_ store: ChurchStore) { store.setProgress(.learning, for: ownSong) }

    func testWritingInkDoesNotTellAReaderOfSongs() {
        XCTAssertFalse(told(seeded(), reading: { _ = $0.songs }, after: draw))
    }

    func testWritingInkTellsAReaderOfThatInk() {
        XCTAssertTrue(told(seeded(), reading: { _ = $0.ink(self.ownSong, key: "D", capo: 0, lyricsOnly: false) }, after: draw))
    }

    /// Drawings and typed notes are one area, so a note tells a reader of notes and of ink, and no reader of songs or settings.
    func testWritingALineNoteTellsAReaderOfNotesButNotOfSongsOrSettings() {
        XCTAssertFalse(told(seeded(), reading: { _ = $0.songs }, after: note))
        XCTAssertFalse(told(seeded(), reading: { _ = $0.prefs(self.churchSong) }, after: note))
        XCTAssertTrue(told(seeded(), reading: { _ = $0.lineNotes(self.churchSong) }, after: note))
    }

    func testEndingASyncRoundDoesNotTellAReaderOfSongsOrOfTheLibrary() {
        XCTAssertFalse(told(seeded(), reading: { _ = $0.songs }, after: endSyncRound))
        XCTAssertFalse(told(seeded(), reading: { _ = $0.library }, after: endSyncRound))
    }

    /// A team tempo on a Songbook song is held with the practice marks but listed on the song (`listedSongs`), so it tells a reader of the songs and of the library.
    func testATeamTempoOnAStarterSongTellsAReaderOfSongsAndOfTheLibrary() {
        let starter = seeded().songbookSongs.first?.id
        XCTAssertNotNil(starter)
        let setTempo: (ChurchStore) -> Void = { store in store.mutate { $0.teamBpm[starter ?? ""] = 97 } }
        XCTAssertTrue(told(seeded(), reading: { _ = $0.songs }, after: setTempo))
        XCTAssertTrue(told(seeded(), reading: { _ = $0.library }, after: setTempo))
    }

    /// A member that reads the store's value without naming an area is not told when a sync round ends (PLS-567's freeze).
    func testEndingASyncRoundDoesNotTellADefaultReader() {
        XCTAssertFalse(
            told(
                seeded(),
                reading: {
                    _ = $0.isJustMe
                    _ = $0.thisSunday
                    _ = $0.song(self.ownSong)
                }, after: endSyncRound))
        XCTAssertFalse(
            told(
                seeded(),
                reading: {
                    _ = $0.librarySongs
                    _ = $0.lineupDates()
                }, after: endSyncRound))
    }

    /// The reads a screen makes through the area stores: the person, the song page and the date page. Ink, notes and settings are other areas.
    private func screenReads(_ store: ChurchStore) {
        _ = store.isJustMe
        _ = store.account
        _ = store.me
        _ = store.song(ownSong)
        _ = store.thisSunday
        _ = store.lineup(for: store.thisSunday.id)
        // What the song page and the Sunday page read besides those.
        _ = store.currentSongID(ownSong)
        _ = store.canRemove(ownSong)
        _ = store.isUsed(ownSong)
        _ = store.isSynced
        _ = store.churchName
        _ = store.teamName
        _ = store.parts
        _ = store.myRoles(in: store.thisSunday)
        _ = store.isReady(ownSong)
    }

    func testInkNotesAndSettingsDoNotTellAReaderOfThePersonTheSongOrTheDate() {
        XCTAssertFalse(told(seeded(), reading: screenReads, after: draw))
        XCTAssertFalse(told(seeded(), reading: screenReads, after: note))
        XCTAssertFalse(told(seeded(), reading: screenReads, after: markProgress))
    }

    func testAnEditToTheSongOrTheDateOrThePersonTellsThatReader() {
        XCTAssertTrue(told(seeded(), reading: { _ = $0.me }, after: { $0.setMe("Ruth") }))
        XCTAssertTrue(
            told(
                seeded(), reading: { _ = $0.lineup(for: $0.thisSunday.id) },
                after: { $0.saveLineup(Lineup(entries: [], scriptNote: "Hold the last chord"), for: $0.thisSunday.id) }))
        var edited = Song(id: "own-new", title: "New", artist: "Ruth", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello")
        edited.own = true
        XCTAssertTrue(told(seeded(), reading: { _ = $0.song("own-new") }, after: { _ = $0.add(edited) }))
    }

    func testMarkingASongReadyTellsAReaderOfThatMark() {
        XCTAssertTrue(told(seeded(), reading: { _ = $0.isReady(self.ownSong) }, after: { $0.setReady(true, for: self.ownSong) }))
    }

    func testMarkingProgressDoesNotTellAReaderOfSongsButTellsAReaderOfThatSongsSettings() {
        XCTAssertFalse(told(seeded(), reading: { _ = $0.songs }, after: markProgress))
        XCTAssertTrue(told(seeded(), reading: { _ = $0.prefs(self.ownSong) }, after: markProgress))
    }

    func testAddingASongTellsAReaderOfSongsAndOfTheLibraryButNotOfInk() {
        XCTAssertTrue(told(seeded(), reading: { _ = $0.songs }, after: addSong))
        XCTAssertTrue(told(seeded(), reading: { _ = $0.library }, after: addSong))
        XCTAssertFalse(told(seeded(), reading: { _ = $0.ink(self.ownSong, key: "D", capo: 0, lyricsOnly: false) }, after: addSong))
    }

    func testOpeningAnotherGroupTellsAReaderOfSongs() {
        let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
        XCTAssertTrue(told(seeded(), reading: { _ = $0.songs }, after: { $0.open(group: band) }))
    }
}
