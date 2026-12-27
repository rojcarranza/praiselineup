import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-750, the captain's words): "I can see the order of the song for example intro -> verse 1 -> chorus -> verse 2 -> chorus ->
/// bridge. I can also modify the ordering based on the agreement with the team. This would consider as a guide, this can be enabled and
/// disabled feature. The ordering by default based on the song written."
@MainActor
final class SongOrderTests: XCTestCase {
    /// A public domain hymn as a band charts it, its sections in the captain's example order.
    static let blessedAssurance = """
        {title: Blessed Assurance}
        {lyricist: Fanny Crosby}
        {key: D}
        {tempo: 76}
        {time: 4/4}
        {start_of_intro}
        [D] [G] [D] [A]
        {end_of_intro}
        {start_of_verse: Verse 1}
        [D]Blessed as[G]surance, [D]Jesus is mine
        [D]Oh, what a [E7]foretaste of [A]glory divine
        {end_of_verse}
        {start_of_chorus}
        [D]This is my story, [G]this is my [D]song
        [D]Praising my [A]Saviour all the day [D]long
        {end_of_chorus}
        {start_of_verse: Verse 2}
        [D]Perfect sub[G]mission, [D]perfect delight
        [D]Visions of [E7]rapture now [A]burst on my sight
        {end_of_verse}
        {chorus}
        {start_of_bridge}
        [G] [D] [A] [D]
        {end_of_bridge}
        """

    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-song-order-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func chart(_ text: String) -> ChordProSong { ChordPro.parse(text) }

    private func withOrder(_ line: String) -> String {
        Self.blessedAssurance.replacingOccurrences(of: "{time: 4/4}\n", with: "{time: 4/4}\n\(line)\n")
    }

    // "The ordering by default based on the song written": a repeat is played where it is written, as many times as its count says.
    func testTheOrderIsTheWrittenOrderUntilTheTeamSetsOne() {
        let song = chart(Self.blessedAssurance)
        XCTAssertEqual(SongOrder.shown(song), ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge"])
        XCTAssertFalse(SongOrder.isTeamOrder(song))

        let twice = chart(Self.blessedAssurance.replacingOccurrences(of: "{chorus}", with: "{chorus: Chorus (2x)}"))
        XCTAssertEqual(SongOrder.shown(twice), ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Chorus", "Bridge"])
    }

    // "I can also modify the ordering based on the agreement with the team": a play order that fits the chart is the one shown; one that names
    // a section the chart no longer has is not, and the written order shows again.
    func testTheTeamsOrderShowsWhileItStillFitsTheChart() {
        let agreed = chart(withOrder("{x_order: Intro; Verse 1; Chorus; Verse 2; Chorus; Bridge; Chorus}"))
        XCTAssertEqual(SongOrder.shown(agreed), ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge", "Chorus"])
        XCTAssertTrue(SongOrder.isTeamOrder(agreed))

        let stale = chart(withOrder("{x_order: Intro; Verse 1; Chorus; Verse 3; Bridge}"))
        XCTAssertEqual(SongOrder.shown(stale), ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge"])
        XCTAssertFalse(SongOrder.isTeamOrder(stale))
    }

    // "I can see the order of the song": a section played twice in a row is one tag with its count, and VoiceOver reads the count in words.
    func testTheStripJoinsASectionPlayedAgainInARow() {
        let order = ["Verse 1", "Chorus", "Chorus", "Bridge", "Chorus"]
        XCTAssertEqual(
            SongOrder.runs(order),
            [.init(name: "Verse 1", times: 1), .init(name: "Chorus", times: 2), .init(name: "Bridge", times: 1), .init(name: "Chorus", times: 1)])
        XCTAssertEqual(SongOrder.spoken(order), "Song order: Verse 1, Chorus 2 times, Bridge, Chorus")
    }

    // "modify the ordering": a drag moves the one place it picked up, a section goes in again at the end, and only a section played more than
    // once can lose a place, so every section of the chart is still played.
    func testTheDraftMovesAddsAndRemovesPlaces() {
        let written = SongOrder.written(chart(Self.blessedAssurance).sections)
        var draft = SongOrderDraft(saved: written, written: written)
        XCTAssertFalse(draft.changed)
        XCTAssertTrue(draft.isWritten)
        XCTAssertEqual(draft.sections, ["Intro", "Verse 1", "Chorus", "Verse 2", "Bridge"], "Add a section offers each section once")

        let secondChorus = draft.items[4].id
        draft.move(secondChorus, before: nil)
        XCTAssertEqual(draft.order, ["Intro", "Verse 1", "Chorus", "Verse 2", "Bridge", "Chorus"])
        XCTAssertEqual(draft.items.last?.id, secondChorus, "the Chorus dragged is the one that moved")
        XCTAssertTrue(draft.changed)
        XCTAssertFalse(draft.isWritten)

        XCTAssertEqual(draft.step(secondChorus, by: -1), 4)
        XCTAssertEqual(draft.order, ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge"])
        XCTAssertNil(draft.step(draft.items[0].id, by: -1), "the first place cannot go up")

        draft.add("Chorus")
        XCTAssertEqual(draft.order, ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge", "Chorus"])
        draft.add("Verse 3")
        XCTAssertEqual(draft.order.count, 7, "a section the chart does not have is not added")

        let bridge = draft.items[5].id
        XCTAssertFalse(draft.canRemove(bridge), "the only Bridge stays")
        draft.remove(bridge)
        XCTAssertEqual(draft.order.count, 7)
        draft.remove(draft.items[2].id)
        draft.remove(draft.items[3].id)
        XCTAssertEqual(draft.order, ["Intro", "Verse 1", "Verse 2", "Bridge", "Chorus"])
        XCTAssertFalse(draft.canRemove(draft.items[4].id), "the last Chorus stays")

        draft.backToWritten()
        XCTAssertEqual(draft.order, written)
        XCTAssertTrue(draft.isWritten)
        XCTAssertFalse(draft.changed)
    }

    // "modify the ordering based on the agreement with the team": the order saves into the song's chart for everyone, as a version of the song;
    // the written order takes the line out again; an order that leaves a section out, or a chart whose parts share a name, is refused.
    func testSavingWritesThePlayOrderIntoTheChart() throws {
        let store = Store(directory: dir)
        let id = "cho-blessedassurance"
        XCTAssertTrue(
            store.add(Song(id: id, title: "Blessed Assurance", artist: "Fanny Crosby", key: "D", time: "4/4", bpm: 76, chordPro: Self.blessedAssurance)))

        func opened() -> ChordProSong { store.song(id)!.chart }
        let agreed = ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge", "Chorus"]
        XCTAssertTrue(store.saveSongOrder(agreed, for: id, openedOn: opened()))
        let saved = try XCTUnwrap(store.song(id))
        XCTAssertEqual(saved.chart.order, agreed)
        XCTAssertEqual(SongOrder.shown(saved.chart), agreed)
        XCTAssertEqual(store.revisions(of: id).count, 1, "the save is kept as a version of the song")
        XCTAssertEqual(Store(directory: dir).song(id)?.chart.order, agreed, "and after a relaunch")

        XCTAssertFalse(
            store.saveSongOrder(["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus"], for: id, openedOn: opened()), "an order without the Bridge is refused")
        XCTAssertEqual(store.song(id)?.chart.order, agreed)

        XCTAssertTrue(store.saveSongOrder(["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge"], for: id, openedOn: opened()))
        XCTAssertNil(store.song(id)?.chart.order, "the written order needs no line")
        XCTAssertFalse(try XCTUnwrap(store.song(id)).chordPro.contains("{x_order"))

        XCTAssertTrue(store.saveSongOrder(agreed, for: id, openedOn: opened()))
        let writtenOrder = ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge"]
        XCTAssertTrue(store.saveSongOrder(writtenOrder, for: id, openedOn: opened(), overRecording: true))
        XCTAssertEqual(store.song(id)?.chart.order, writtenOrder, "over a recording's order the written order keeps its line")

        let twoChoruses = "cho-twochoruses"
        let text = Self.blessedAssurance.replacingOccurrences(of: "{chorus}", with: "{start_of_chorus}\n[D]This is my story\n{end_of_chorus}")
        XCTAssertTrue(store.add(Song(id: twoChoruses, title: "Two Choruses", artist: "Me", key: "D", time: "4/4", bpm: 76, chordPro: text)))
        XCTAssertFalse(
            store.saveSongOrder(
                ["Intro", "Verse 1", "Chorus", "Verse 2", "Bridge", "Chorus"], for: twoChoruses, openedOn: store.song(twoChoruses)!.chart),
            "two parts named Chorus cannot be told apart in an order")
        XCTAssertEqual(store.song(twoChoruses)?.chordPro, text)
    }

    /// Intent (PRD 6.6 rule 21): "A save never replaces a teammate's version of a song that the person who saved was not shown." The sheet
    /// stays open while a sync brings what a teammate saved, and its Save sends the song whole.
    func testAnOrderATeammateSavedUnderTheOpenSheetIsNotReplaced() throws {
        let store = Store(directory: dir)
        let id = "cho-blessedassurance"
        XCTAssertTrue(
            store.add(Song(id: id, title: "Blessed Assurance", artist: "Fanny Crosby", key: "D", time: "4/4", bpm: 76, chordPro: Self.blessedAssurance)))
        let opened = try XCTUnwrap(store.song(id)).chart
        let mine = ["Intro", "Verse 1", "Chorus", "Verse 2", "Chorus", "Bridge", "Chorus"]

        var theirs = try XCTUnwrap(store.song(id))
        theirs.bpm = 90
        store.saveEdited(theirs)
        XCTAssertTrue(store.saveSongOrder(mine, for: id, openedOn: opened), "a new tempo is no other order")
        XCTAssertEqual(store.song(id)?.bpm, 90, "and the save keeps it")

        theirs = try XCTUnwrap(store.song(id))
        let teamOrder = ["Intro", "Verse 1", "Verse 2", "Chorus", "Bridge"]
        theirs.chordPro = SongOrder.setting(teamOrder, in: theirs.chordPro)
        store.saveEdited(theirs)
        XCTAssertFalse(store.saveSongOrder(mine + ["Chorus"], for: id, openedOn: opened), "a teammate set another order meanwhile")
        XCTAssertEqual(store.song(id)?.chart.order, teamOrder)

        // The sections written in another order are another order too, though every name still fits.
        theirs.chordPro = Self.blessedAssurance.replacingOccurrences(of: "{chorus}\n", with: "") + "\n{chorus}"
        store.saveEdited(theirs)
        XCTAssertNil(store.song(id)?.chart.order, "the chart has no play order, as when the sheet opened")
        XCTAssertFalse(store.saveSongOrder(mine, for: id, openedOn: opened))
        XCTAssertEqual(store.song(id)?.chordPro, theirs.chordPro)
    }

    // "this can be enabled and disabled feature": the song order shows until the person turns it off, on this device, and Start over shows it again.
    func testTheGuideIsOnUntilTurnedOff() {
        let suite = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let first = DisplaySettings(defaults: suite)
        XCTAssertTrue(first.showSongOrder)
        first.showSongOrder = false
        XCTAssertFalse(DisplaySettings(defaults: suite).showSongOrder)
        first.forget()
        XCTAssertTrue(first.showSongOrder)
        XCTAssertTrue(DisplaySettings(defaults: suite).showSongOrder)
    }
}
