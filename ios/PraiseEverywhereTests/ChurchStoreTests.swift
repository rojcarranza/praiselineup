import XCTest
@testable import PraiseEverywhere

/// Intent (PRE-9 piece 2, done when): "a practice tempo leaves the team tempo unchanged"; Mark ready and song settings are kept
/// on the device (PRD 6.1 C); Combine songs keeps credits from both songs (design MergeScreen).
@MainActor
final class ChurchStoreTests: XCTestCase {
    private func makeStore() -> (ChurchStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-store-\(UUID().uuidString)")
        return (ChurchStore(directory: dir), dir)
    }

    func testPracticeTempoLeavesTheTeamTempoUnchanged() {
        let (store, dir) = makeStore()
        store.update("grace") { $0.practiceBpm = 60 }
        XCTAssertEqual(store.song("grace")?.bpm, 72, "the team tempo is still 72")
        XCTAssertEqual(store.prefs("grace").practiceBpm, 60)
        XCTAssertEqual(ChurchStore(directory: dir).prefs("grace").practiceBpm, 60, "the practice tempo survives a relaunch")
        store.setTeamBpm(70, for: "grace")
        XCTAssertEqual(store.song("grace")?.bpm, 70, "Save for team changes the team tempo")
        XCTAssertNil(store.prefs("grace").practiceBpm, "and clears the personal one")
    }

    func testReadyAndSongSettingsPersist() {
        let (store, dir) = makeStore()
        XCTAssertFalse(store.isReady("holy"))
        store.setReady(true, for: "holy")
        store.update("holy") { $0.key = "E"; $0.capo = 2; $0.lyricsOnly = true; $0.showNotes = false; $0.fit = false; $0.size = 20; $0.columns = 2 }
        let again = ChurchStore(directory: dir)
        XCTAssertTrue(again.isReady("holy"))
        let p = again.prefs("holy")
        XCTAssertEqual(p.key, "E"); XCTAssertEqual(p.capo, 2); XCTAssertEqual(p.lyricsOnly, true); XCTAssertFalse(p.showNotes)
        XCTAssertFalse(p.fit); XCTAssertEqual(p.size, 20); XCTAssertEqual(p.columns, 2)
        XCTAssertEqual(ChurchStore(directory: dir, reset: true).prefs("holy"), SongPrefs(), "-peResetStore starts clean")
    }

    func testCombinedSongKeepsCreditsAndMovesSectionsIntoOneKey() {
        let (store, _) = makeStore()
        let grace = store.song("grace")!, well = store.song("well")!
        let mix = ChurchStore.combined(name: "Amazing Grace with It Is Well chorus", first: grace, second: well,
                                       picks: [.init(songID: "grace", sectionIndex: 0), .init(songID: "well", sectionIndex: 1),
                                               .init(songID: "grace", sectionIndex: 1), .init(songID: "well", sectionIndex: 1)], key: "G")
        XCTAssertTrue(mix.combined)
        XCTAssertEqual(mix.key, "G")
        XCTAssertEqual(mix.artist, "John Newton / Horatio Spafford")
        XCTAssertEqual(mix.credits.first, "Combined from Amazing Grace and It Is Well with My Soul")
        for credit in grace.credits + well.credits { XCTAssertTrue(mix.credits.contains(credit), "keeps \(credit)") }
        let sections = mix.chart.sections
        XCTAssertEqual(sections.map(\.label), ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        XCTAssertEqual(sections[1].lines[0].chordPro, "It is [G]well [D]with my [G]soul,", "the chorus moved from C to G")
        XCTAssertEqual(sections[1].note, "build", "notes travel with their section")
        store.add(mix)
        XCTAssertEqual(store.songs.count, SampleChurch.songs.count + 1)
        XCTAssertEqual(store.song(mix.id)?.title, mix.title)
    }
}
