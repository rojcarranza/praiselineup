// Moved from ios/README.md, where this suite was described (README line 99):
//
// the share panel's one state (nothing handed over before Save, a song already held never handed over) and the app's
// pickup of songs saved in the panel: the picked library, the fall-back to the person's own songs, and a held song
// never written over (`SharedSongsTests`)

import XCTest
@testable import PraiseLineup

/// Intent (PLS-649, "Import a chord page shared from Safari or Chrome"): the share panel waits for Save, hands the song to the app through
/// the app group, and the app adds it the next time it opens or comes to the front, to the library the person picked. A song the library
/// already holds is never saved over, and a group the person no longer leads takes nothing.
@MainActor
final class SharedSongsTests: XCTestCase {
    private var folder: URL!
    private let song = Song(id: "cho-amazinggrace", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80, chordPro: "{title: Amazing Grace}\n[G]Amazing grace")

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-shared-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func store() -> ChurchStore {
        let store = ChurchStore(directory: folder.appendingPathComponent("store", isDirectory: true))
        store.startJustMe(starterSongs: false)
        return store
    }

    // MARK: The panel

    func testNothingIsHandedOverUntilSave() {
        var panel = ShareImport()
        XCTAssertEqual(panel.handle(.read(song, heldIn: [])), [])
        XCTAssertEqual(panel.handle(.pick(.mine)), [])
        XCTAssertEqual(panel.state, .ready(.init(song: song, heldIn: [])))
    }

    func testSaveHandsTheSongToThePickedLibraryOnce() {
        let group = UUID()
        var panel = ShareImport()
        panel.handle(.read(song, heldIn: []))
        panel.handle(.pick(.group(group)))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(panel.handle(.save, now: now), [.hand(SharedSongFile(song: song, target: .group(group), savedAt: now)), .remember(.group(group)), .close])
        XCTAssertEqual(panel.state, .saved)
        XCTAssertEqual(panel.handle(.save), [], "a second tap saves nothing more")
    }

    /// The fault this rule answers: Save on a song the library holds would write over its chart and edits.
    func testASongTheLibraryHoldsIsNeverHandedOver() {
        var panel = ShareImport()
        panel.handle(.read(song, heldIn: [.mine]))
        XCTAssertEqual(panel.handle(.save), [])
        XCTAssertEqual(panel.state, .ready(.init(song: song, heldIn: [.mine])))
    }

    /// The fault: "held" was read for the library open in the app, so a song held by another group the person picked was saved over.
    func testAHeldSongBlocksOnlyTheLibraryThatHoldsIt() {
        let group = UUID()
        var panel = ShareImport()
        panel.handle(.read(song, heldIn: [.group(group)]))
        XCTAssertFalse(panel.alreadyHeld, "their own songs do not hold it")
        panel.handle(.pick(.group(group)))
        XCTAssertTrue(panel.alreadyHeld)
        XCTAssertEqual(panel.handle(.save), [])
        panel.handle(.pick(.mine))
        XCTAssertEqual(panel.handle(.save).count, 3)
    }

    func testAPageThatGaveNoSongSavesNothing() {
        var panel = ShareImport()
        panel.handle(.failed(.noChords))
        XCTAssertEqual(panel.handle(.save), [])
        XCTAssertEqual(panel.state, .unreadable(.noChords))
        XCTAssertEqual(panel.handle(.cancel), [.close])
    }

    func testTheLastPickIsTickedOnlyWhileItIsOnOffer() {
        let group = UUID()
        let snapshot = AddToSnapshot(libraryName: "Mine", groups: [.init(id: group, name: "City Church", isBand: false, icon: "church", color: "green")],
                                     asksWhere: true, held: [])
        XCTAssertEqual(snapshot.valid(.group(group)), .group(group))
        XCTAssertEqual(snapshot.valid(.group(UUID())), .mine, "a group the person no longer leads falls back to their own songs")
        XCTAssertEqual(snapshot.valid(nil), .mine)
    }

    func testHeldIsDecidedByTheImportReviewsRule() {
        var withNumber = song
        withNumber.id = "other-id"
        withNumber.credits = ["CCLI Song #22025"]
        XCTAssertTrue(SongImport.isHeld(song, ids: [song.id], ccli: []))
        XCTAssertTrue(SongImport.isHeld(withNumber, ids: [], ccli: ["22025"]), "the same CCLI number is the same song")
        XCTAssertFalse(SongImport.isHeld(song, ids: ["cho-other"], ccli: ["1"]))
    }

    // MARK: The app's pickup

    private func hand(_ song: Song, to target: ShareTarget, at time: TimeInterval = 1) throws {
        try ShareHandOff.write(SharedSongFile(song: song, target: target, savedAt: Date(timeIntervalSince1970: time)), in: folder)
    }

    func testThePickupAddsTheSongToTheirOwnSongsAndDeletesTheFile() throws {
        let store = store()
        try hand(song, to: .mine)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
        let added = try XCTUnwrap(store.songs.first { $0.id == song.id })
        XCTAssertEqual(added.own, true)
        XCTAssertTrue(ShareHandOff.pending(in: folder).isEmpty)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 0, "nothing is added twice")
    }

    func testAGroupTheyNoLongerLeadTakesNothingAndTheSongGoesToTheirOwn() throws {
        let store = store()
        try hand(song, to: .group(UUID()))
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
        XCTAssertEqual(store.songs.first { $0.id == song.id }?.own, true)
    }

    func testASongTheLibraryAlreadyHoldsKeepsItsEditedChart() throws {
        let store = store()
        var edited = song
        edited.chordPro = "{title: Amazing Grace}\n[A]My own edit"
        store.add(edited)
        try hand(song, to: .mine)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 0)
        XCTAssertEqual(store.songs.first { $0.id == song.id }?.chordPro, edited.chordPro)
        XCTAssertTrue(ShareHandOff.pending(in: folder).isEmpty, "the file goes either way")
    }

    func testTheOldestSavedSongIsAddedFirst() throws {
        let later = Song(id: "cho-later", title: "Later", artist: "", key: "C", time: "4/4", bpm: 80, chordPro: "[C]Later")
        try hand(later, to: .mine, at: 20)
        try hand(song, to: .mine, at: 10)
        XCTAssertEqual(ShareHandOff.pending(in: folder).map(\.file.song.id), [song.id, later.id])
    }
}
