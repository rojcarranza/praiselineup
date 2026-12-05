import XCTest
@testable import PraiseLineup

/// Intent (PLS-923, the captain's words): "kinda confusing that there already existing 5 songs below. the user should be the one selecting
/// the songs he wants. we just help the user navigate the app", answered "Start empty; pick from the Songbook or add your own" for everyone
/// new. With the first-songs switch on, a new Just me start lists no songs; Songbook picks are kept as ids in the order picked and fill
/// every list; Getting started's first step ticks on a pick or an own song; Start over erases the picks; a player whose Songbook switch is
/// already on keeps every song; a leader's picks become the group's own songs.
@MainActor
final class FirstSongsTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-first-songs-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func store(on: Bool = true) -> ChurchStore {
        let store = ChurchStore(directory: dir)
        store.firstSongsSwitch = { on }
        return store
    }

    private func own(_ id: String, _ title: String) -> Song {
        Song(id: id, title: title, artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")
    }

    func testANewJustMeStartListsNoSongsAndBrowsesTheSongbook() {
        let store = store()
        store.startJustMe()
        XCTAssertFalse(store.showStarterSongs, "the Songbook switch stays off")
        XCTAssertTrue(store.songs.isEmpty, "Practice, the Library's All list and the setlist picker list nothing")
        XCTAssertTrue(store.practisingSongs.isEmpty)
        XCTAssertEqual(store.guideSteps, [.chooseSongs, .openSong, .buildSetlist, .playStage])
        XCTAssertEqual(store.guideDoneCount, 0)
        XCTAssertEqual(store.library.count(in: "All"), 0)
        XCTAssertEqual(store.library.count(in: "Starter"), SampleChurch.allStarters.count, "the Songbook tab lists every Songbook song")
        XCTAssertEqual(store.libraryEntries.map(\.kind), [.mine, .songbook], "the Songbook is listed beside Mine")
        XCTAssertFalse(ChurchStore(directory: dir).showStarterSongs, "and after a relaunch")
    }

    func testPicksFillEveryListInTheOrderPickedAndUntickingTakesThemOut() {
        let store = store()
        store.startJustMe()
        store.setSongbookPicks(ticked: ["praise-to-the-lord", "mighty-fortress"])
        XCTAssertEqual(store.songbookPicks, ["mighty-fortress", "praise-to-the-lord"], "ticked together, they keep the Songbook's A to Z order")
        store.togglePick("all-hail")
        XCTAssertEqual(store.songbookPicks, ["mighty-fortress", "praise-to-the-lord", "all-hail"], "a later pick goes last")
        XCTAssertEqual(Set(store.songs.map(\.id)), ["mighty-fortress", "praise-to-the-lord", "all-hail"], "the lists hold the picks and nothing else")
        XCTAssertEqual(store.library.count(in: "All"), 3)
        XCTAssertEqual(ChurchStore(directory: dir).state.songbookPicks, ["mighty-fortress", "praise-to-the-lord", "all-hail"], "kept on the device as ids")

        store.setSongbookPicks(ticked: ["mighty-fortress", "all-hail", "abide"])
        XCTAssertEqual(store.songbookPicks, ["mighty-fortress", "all-hail", "abide"], "unticked goes, earlier picks keep their place, new ones follow")
        XCTAssertFalse(store.songs.contains { $0.id == "praise-to-the-lord" })
        store.togglePick("all-hail")
        XCTAssertFalse(store.songs.contains { $0.id == "all-hail" }, "In my songs takes it out again")
        XCTAssertEqual(store.state.song("all-hail")?.own, nil, "a pick is never a song of the person's own")
        XCTAssertEqual(store.ownSongCount, 0)
    }

    func testKeepPractisingListsOwnSongsThenPicksInPickOrderUpToFive() {
        let store = store()
        store.startJustMe()
        store.togglePick("praise-to-the-lord")
        store.togglePick("mighty-fortress")
        store.add(own("own-1", "Zion Morning"))
        XCTAssertEqual(store.practisingSongs.map(\.id), ["own-1", "praise-to-the-lord", "mighty-fortress"])
        for id in ["all-hail", "abide", "grace-greater"] { store.togglePick(id) }
        XCTAssertEqual(store.practisingSongs.map(\.id), ["own-1", "praise-to-the-lord", "mighty-fortress", "all-hail", "abide"])
    }

    func testStepOneTicksOnOnePickOrOneOwnSong() {
        let picking = store()
        picking.startJustMe()
        XCTAssertFalse(picking.isDone(.chooseSongs))
        picking.togglePick("mighty-fortress")
        XCTAssertTrue(picking.isDone(.chooseSongs))
        XCTAssertEqual(picking.guideDoneCount, 1)
        XCTAssertFalse(picking.isDone(.openSong), "picking opens no song")

        try? FileManager.default.removeItem(at: dir)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-first-songs-\(UUID().uuidString)", isDirectory: true)
        let adding = store()
        adding.startJustMe()
        adding.add(own("own-1", "Zion Morning"))
        XCTAssertTrue(adding.isDone(.chooseSongs))
    }

    func testStartOverErasesThePicks() {
        let store = store()
        store.startJustMe()
        store.togglePick("mighty-fortress")
        store.wipe()
        XCTAssertTrue(store.songbookPicks.isEmpty)
        store.startJustMe()
        XCTAssertTrue(store.songs.isEmpty, "a new start is empty again")
        XCTAssertNil(ChurchStore(directory: dir).state.songbookPicks)
    }

    func testAPlayerWhoseSongbookIsAlreadyOnKeepsEverySong() {
        let before = ChurchStore(directory: dir)
        before.startJustMe(starterSongs: true)
        XCTAssertEqual(before.songs.count, SampleChurch.allStarters.count)
        let after = store()
        after.startJustMe()
        XCTAssertTrue(after.showStarterSongs)
        XCTAssertEqual(after.songs.count, SampleChurch.allStarters.count, "every Songbook song is still listed")
        XCTAssertEqual(after.library.count(in: "All"), SampleChurch.allStarters.count)
        XCTAssertTrue(after.isDone(.chooseSongs), "with every Songbook song in their lists, step one is done")
    }

    func testWithTheSwitchOffJustMeStillStartsWithTheSongbookOn() {
        let store = store(on: false)
        store.startJustMe()
        XCTAssertTrue(store.showStarterSongs)
        XCTAssertEqual(store.guideSteps.first, .openSong)
        XCTAssertFalse(store.guideSteps.contains(.chooseSongs))
    }

    /// The captain's answer who = everyone_new: a leader's Songbook picks become the group's own songs, sent to the server.
    func testALeadersPicksBecomeTheGroupsOwnSongs() throws {
        let store = store()
        let group = UUID()
        let user = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
        let band = ChurchDTO(id: group, name: "Hillside Band", country: "NL", ccliLicenceNumber: nil, role: .churchAdmin, kind: .band)
        store.setAccount(AccountSnapshot(user: user, church: band))
        let fortress = try XCTUnwrap(store.state.song("mighty-fortress"))
        XCTAssertFalse(store.groupHeld(group: group).contains(ChurchStore.heldKey(fortress)))

        XCTAssertEqual(store.copySongbookSongs(["mighty-fortress", "all-hail"], toGroup: group), 2)
        let copies = store.state.customSongs.filter { $0.title == "A Mighty Fortress Is Our God" || $0.title == "All Hail the Power of Jesus' Name" }
        XCTAssertEqual(copies.count, 2)
        for copy in copies {
            XCTAssertFalse(copy.starter, "the group's own song, not the Songbook's")
            XCTAssertNil(copy.own)
            XCTAssertNotEqual(copy.id, "mighty-fortress")
            XCTAssertTrue(store.outbox.contains(.song(copy.id)), "queued for the server, so every member gets it")
            XCTAssertEqual(store.librarySongs.first { $0.song.id == copy.id }?.owner, .group("Hillside Band"))
        }
        XCTAssertTrue(store.groupHeld(group: group).contains(ChurchStore.heldKey(fortress)), "the picker then reads In the library")
        XCTAssertTrue(store.songbookPicks.isEmpty, "a group's songs are not the person's picks")
        XCTAssertEqual(store.addTarget, .mine, "Add song's target is left as it was")

        // A leader of one group opening Add song from the Library's plus (Add to Mine) adds to the group, so its Pick from the Songbook
        // copies into the group too.
        XCTAssertEqual(store.newSongGroup, group)
    }
}
