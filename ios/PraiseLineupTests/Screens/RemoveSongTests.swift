// `RemoveSongTests` (a leader deletes a group song nobody uses, anyone deletes their own song and frees a slot under
// 30, a song a setlist uses is archived instead of deleted and plays on every date a phone reads before or after it, also
// when an older app had dropped the song, an own song deleted here does not come back from another device with Plus, the
// server refusing a delete with a 409 because a lineup uses the song archives it instead)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-277; PRD 6.1 B: "Archive instead of delete when a setlist uses the song"): a leader can delete a group song, and anyone can
/// delete their own song, from Library or the song page; a song a setlist uses is archived instead (hidden from Library, still playing in
/// that setlist). A deleted own song is deleted on the person's other devices too, and frees a slot under the 30-song limit where the payment
/// switch is on.
@MainActor
final class RemoveSongTests: SyncTestCase {
    private var unusedChanges: String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songJSON)]}"#
    }
    private var songPath: String { "churches/\(church)/songs/\(song)" }
    private func calls(_ key: String) -> Int { SyncStub.log.filter { $0.key == key }.count }

    func testALeaderDeletesAGroupSongNobodyUses() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        XCTAssertNotNil(store.song(song))
        SyncStub.routes["DELETE \(songPath)"] = { _ in (204, "") }
        XCTAssertEqual(store.removeSong(song), false, "deleted, not archived")
        XCTAssertFalse(store.songs.contains { $0.id == song }, "gone from the Library at once")
        XCTAssertEqual(store.outbox, [.removeSong(song)])
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.unusedChanges.replacingOccurrences(of: #""archived":false"#, with: #""archived":true,"deletedAt":"2026-10-30T11:00:00Z""#))
        }
        await engine.syncNow()
        XCTAssertEqual(calls("DELETE \(songPath)"), 1)
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.song(song), "a later pull does not bring it back")
    }

    func testAGroupSongASetlistUsesIsArchivedNotDeleted() async {
        let (store, _, engine) = await signedIn()  // the published Sunday plays this song
        await engine.syncNow()
        nonisolated(unsafe) var put: [String: Any] = [:]
        SyncStub.routes["PUT \(songPath)"] = { body in
            put = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            return (
                200,
                self.songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#).replacingOccurrences(
                    of: #""version":1"#, with: #""version":2"#)
            )
        }
        XCTAssertEqual(store.removeSong(song), true)
        XCTAssertFalse(store.songs.contains { $0.id == song }, "hidden from the Library")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song })
        XCTAssertNotNil(store.song(song), "the setlist still finds it")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changesJSON().replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#))
        }
        await engine.syncNow()
        XCTAssertEqual(put["archived"] as? Bool, true)
        XCTAssertEqual(calls("DELETE \(songPath)"), 0)
        XCTAssertNotNil(store.song(song), "the server's archived copy does not drop it from the setlist")
        XCTAssertFalse(store.songs.contains { $0.id == song })
    }

    /// Intent (docs/TECH-SPEC.md, "Delete or archive a song"; issues #1394 and #1404): "a song a setlist uses is archived instead (hidden from
    /// Library, still playing in that setlist)", whichever of the song and the date a phone reads first, as a member's phone reads a date its
    /// leader publishes after removing the song. Every order of three answers, each with the song listed, archived or left out and the date
    /// published, deleted or left out.
    func testASongAPhoneReadPlaysOnEveryDateItHoldsWhicheverCameFirst() async throws {
        enum SongRow: CaseIterable { case none, listed, archived }
        enum DateRow: CaseIterable { case none, published, deleted }
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        let deleted = sundayJSON().replacingOccurrences(of: #""title":"""#, with: #""title":"","deletedAt":"2026-10-30T11:00:00Z""#)
        let answers = try SongRow.allCases.flatMap { row in
            try DateRow.allCases.map { date in
                let songs = row == .none ? "" : row == .listed ? songJSON : archived
                let dates = date == .none ? "" : date == .published ? sundayJSON() : deleted
                let json = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(dates)],"readyMarks":[],"songs":[\#(songs)]}"#
                return (song: row, date: date, changes: try XCTUnwrap(APIClient.decode(ChangesDTO.self, from: Data(json.utf8))))
            }
        }
        stubChurch(changes: unusedChanges)
        let (store, _, _) = await device(at: dir)
        var orders = 0
        for first in answers {
            for second in answers {
                for third in answers {
                    let read = [first, second, third]
                    let phone = "a phone that read \(read.map { "song \($0.song), date \($0.date)" })"
                    var state = store.state
                    for answer in read { state.applyChanges(answer.changes) }
                    let song = read.last { $0.song != .none }?.song
                    let plays = read.last { $0.date != .none }?.date == .published
                    XCTAssertEqual(state.lineups?[sunday]?.entries.map(\.songID) ?? [], plays ? [self.song] : [], phone)
                    let chart = song == nil ? nil : "{title: Holy}\n{copyright: Public domain}\n[D]Holy"
                    XCTAssertEqual(state.song(self.song)?.chordPro, chart, "\(phone): it has the chart")
                    XCTAssertEqual(state.listedSongs.contains { $0.id == self.song }, song == .listed, "\(phone): Library lists only a song not removed")
                    orders += 1
                }
            }
        }
        XCTAssertEqual(orders, 729)
    }

    /// Intent (docs/TECH-SPEC.md, "Delete or archive a song"): no list shows an archived song, also once the date that played it is deleted. The
    /// phone keeps the song, since another date that plays it may still come (issue #1404).
    func testAnArchivedSongStaysOutOfLibraryWithTheDateThatPlayedItDeleted() async throws {
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        let deleted = sundayJSON().replacingOccurrences(of: #""title":"""#, with: #""title":"","deletedAt":"2026-10-30T11:00:00Z""#)
        let changes = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(deleted)],"readyMarks":[],"songs":[\#(archived)]}"#
        let (store, _, engine) = await signedIn(changes: changes)
        await engine.syncNow()
        XCTAssertNil(store.state.services?.first { $0.id == sunday })
        XCTAssertFalse(store.librarySongs.contains { $0.id == song })
        XCTAssertEqual(store.song(song)?.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy")
    }

    /// Intent (issue #1404): the same on a member's phone that asks the server only for what changed: the answer with the date, published
    /// after its song was removed, does not bring the song again.
    func testADatePublishedAfterItsSongWasRemovedHasItsChartOnAMembersPhone() async {
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        let (store, _, engine) = await signedIn(role: "member", changes: unusedChanges.replacingOccurrences(of: songJSON, with: archived))
        await engine.syncNow()
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "Library does not list it")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changesJSON().replacingOccurrences(of: self.songJSON, with: ""))
        }
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song], "the date came")
        XCTAssertEqual(store.song(song)?.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy", "and its song has its chart")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "and Library still does not list it")
    }

    /// Intent (docs/TECH-SPEC.md, "Delete or archive a song"): a phone whose older app dropped a removed song shows its chart on every date
    /// that plays it once the app is updated. Every case of when the date came and how the updated app's first round went, for a leader and a
    /// member, against a server that sends only what changed after the `since` it is asked with.
    func testASongAnOlderAppDroppedPlaysOnItsDatesOnceTheAppIsUpdated() async throws {
        enum DateCame: CaseIterable { case beforeTheUpdate, afterTheUpdate }
        enum FirstRound: CaseIterable { case ended, answerLost, stoppedAfterTheAnswer }
        let changes = "GET churches/\(church)/changes"
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        let removedAt = "2026-10-30T11:00:00Z"
        for role in ["leader", "member"] {
            for came in DateCame.allCases {
                for round in FirstRound.allCases {
                    let phone = "a \(role)'s phone, date \(came), first round \(round)"
                    let home = dir.appendingPathComponent("\(role)-\(came)-\(round)", isDirectory: true)
                    nonisolated(unsafe) var now = "2026-10-30T12:00:00Z"
                    nonisolated(unsafe) var publishedAt = came == .beforeTheUpdate ? "2026-10-30T11:30:00Z" : nil
                    stubChurch(role: role)
                    // Times in one ISO 8601 form sort as text.
                    SyncStub.routes[changes] = { _ in
                        let since = SyncStub.log.last?.query?.replacingOccurrences(of: "since=", with: "") ?? ""
                        let songs = since < removedAt ? archived : ""
                        let dates = publishedAt.map { since < $0 } == true ? self.sundayJSON() : ""
                        return (200, #"{"notes":[],"serverTime":"\#(now)","prefs":[],"sundays":[\#(dates)],"readyMarks":[],"songs":[\#(songs)]}"#)
                    }
                    let (_, _, before) = await device(at: home)
                    await before.syncNow()
                    try saveAsAnOlderAppThatDroppedTheSong(at: home)

                    let (store, _, engine) = await device(at: home)
                    XCTAssertNil(store.song(song), "\(phone): the older app dropped it")
                    XCTAssertNotNil(store.since, "\(phone): and had read the group")
                    now = "2026-10-30T13:00:00Z"
                    if came == .afterTheUpdate { publishedAt = "2026-10-30T12:30:00Z" }
                    switch round {
                    case .ended: break
                    case .answerLost: SyncStub.lostAnswers.insert(changes)
                    case .stoppedAfterTheAnswer: SyncStub.routes["GET starter-songs"] = { _ in (500, #"{"error":true,"reason":"Down"}"#) }
                    }
                    await engine.syncNow()
                    if round != .ended {
                        XCTAssertNotEqual(engine.status.outcome, .idle, "\(phone): the first round failed")
                        SyncStub.routes["GET starter-songs"] = { _ in (200, "[]") }
                        await engine.syncNow()
                    }

                    XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song], phone)
                    XCTAssertEqual(store.song(song)?.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy", "\(phone): the date has its chart")
                    XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "\(phone): Library does not list it")
                    SyncStub.log.removeAll()
                    await engine.syncNow()
                    XCTAssertEqual(
                        SyncStub.log.filter { $0.key == changes }.map(\.query), ["since=\(now)"], "\(phone): the whole group is read only once")
                }
            }
        }
    }

    /// Takes out of the saved file what an app from before issue #1404's fix did not hold: the removed song, its version, and the note that
    /// the whole group was read since.
    private func saveAsAnOlderAppThatDroppedTheSong(at home: URL) throws {
        let file = home.appendingPathComponent("church.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let songs = try XCTUnwrap(json["customSongs"] as? [[String: Any]])
        XCTAssertTrue(songs.contains { $0["id"] as? String == song }, "the file holds the song this takes out")
        json["customSongs"] = songs.filter { $0["id"] as? String != song }
        var sync = try XCTUnwrap(json["sync"] as? [String: Any])
        sync["songVersions"] = (sync["songVersions"] as? [String: Any])?.filter { $0.key != song }
        sync["removedSongsRead"] = nil
        json["sync"] = sync
        try JSONSerialization.data(withJSONObject: json).write(to: file)
    }

    func testTheServerRefusingTheDeleteBecauseADateUsesItArchivesTheSong() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        SyncStub.routes["DELETE \(songPath)"] = { _ in (409, #"{"error":true,"reason":"In a lineup"}"#) }
        nonisolated(unsafe) var put: [String: Any] = [:]
        SyncStub.routes["PUT \(songPath)"] = { body in
            put = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            return (200, self.songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#))
        }
        store.removeSong(song)
        await engine.syncNow()
        XCTAssertEqual(put["archived"] as? Bool, true)
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
    }

    func testAMemberCannotDeleteAGroupSong() async {
        let (store, _, engine) = await signedIn(role: "member", changes: unusedChanges)
        await engine.syncNow()
        XCTAssertFalse(store.canRemove(song))
        XCTAssertNil(store.removeSong(song))
        XCTAssertNotNil(store.song(song))
    }

    /// Intent (PLS-1166): Library asks which songs may be deleted once for all the rows it draws, and gets the answer `canRemove` gives each song.
    func testTheRemovableSongsAreTheOnesCanRemoveAllows() async {
        for role in ["leader", "member"] {
            let (store, _, engine) = await signedIn(role: role, changes: unusedChanges)
            await engine.syncNow()
            let ids = Set(store.state.customSongs.map(\.id))
            XCTAssertTrue(ids.contains(song), "a group song to ask about")
            XCTAssertEqual(store.removableSongIDs, ids.filter { store.canRemove($0) }, role)
            XCTAssertEqual(store.removableSongIDs.contains(song), role == "leader", "only a leader may delete the group's song")
        }
        let alone = makeStore()
        alone.startJustMe()
        alone.add(own(1))
        XCTAssertEqual(alone.removableSongIDs, ["mine-1"], "anyone may delete their own song")
    }

    // MARK: Own songs

    private func own(_ n: Int) -> Song {
        Song(
            id: "mine-\(n)", title: "Song \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90,
            chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }
    private func makeStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-remove-\(UUID().uuidString)"))
    }

    func testDeletingAnOwnSongFreesASlotAtThirtyOfThirty() {
        Payments.enabled = true
        defer { Payments.enabled = false }
        let store = makeStore()
        store.startJustMe()
        for n in 1...30 { store.add(own(n)) }
        XCTAssertFalse(store.add(own(31)))
        XCTAssertEqual(store.removeSong("mine-5"), false)
        XCTAssertEqual(store.ownSongCount, 29)
        XCTAssertTrue(store.add(own(31)), "the freed slot takes a new song")
    }

    func testAnOwnSongInTheSetlistIsArchivedKeepsPlayingAndFreesItsSlot() {
        let store = makeStore()
        store.startJustMe()
        for n in 1...30 { store.add(own(n)) }
        store.saveSetlist(PersonalSetlist(name: "Set", songIDs: ["mine-1", "mine-2"]))
        XCTAssertEqual(store.removeSong("mine-1"), true)
        XCTAssertEqual(store.setlistSongs.map(\.id), ["mine-1", "mine-2"], "the setlist still plays it")
        XCTAssertFalse(store.songs.contains { $0.id == "mine-1" }, "hidden from the Library")
        XCTAssertEqual(store.ownSongCount, 29)
    }

    func testAnOwnSongDeletedHereIsDeletedOnTheOtherDeviceAndDoesNotComeBack() {
        let store = makeStore()
        store.startJustMe()
        store.grantPlus()
        store.add(own(1))
        store.add(own(2))
        let before = store.ownSongsForSync().first { $0.id == "mine-1" }!
        store.removeSong("mine-1")
        let sent = store.ownSongsForSync()
        XCTAssertEqual(sent.first { $0.id == "mine-1" }?.deleted, true, "the deletion goes to the server")
        XCTAssertEqual(sent.first { $0.id == "mine-2" }?.deleted, false)
        // The server still holds the older copy of the song: it must not return.
        store.mergeOwnSongs([before])
        XCTAssertNil(store.song("mine-1"))
        // The other device deletes a song that this one still has.
        store.mergeOwnSongs([OwnSongDTO(id: "mine-2", body: "{}", updatedAt: Date().addingTimeInterval(60), deleted: true)])
        XCTAssertNil(store.song("mine-2"))
    }

    /// Intent (PLS-492, group-song-removal): "A song the group still has never vanishes from one phone's Library." A removal the server refuses,
    /// as a 403 after a leader lost the role, shows the song again.
    func testARefusedDeleteShowsTheGroupSongAgain() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        SyncStub.routes["DELETE \(songPath)"] = { _ in (403, #"{"error":true,"reason":"Not allowed"}"#) }
        XCTAssertEqual(store.removeSong(song), false)
        XCTAssertFalse(store.songs.contains { $0.id == song })
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.lastRefusal, "Not allowed")
        XCTAssertTrue(store.songs.contains { $0.id == song }, "the group still has it, so it shows here again")
    }

    /// Intent (PLS-492, group-song-removal): the same for a used song, whose removal is an archiving save: the refused round reads the whole group, so
    /// the server's copy, which is not archived, is the one shown.
    func testARefusedArchiveOfAUsedSongLeavesTheServersCopy() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes["PUT \(songPath)"] = { _ in (403, #"{"error":true,"reason":"Not allowed"}"#) }
        XCTAssertEqual(store.removeSong(song), true)
        XCTAssertFalse(store.songs.contains { $0.id == song })
        await engine.syncNow()
        XCTAssertEqual(store.lastRefusal, "Not allowed")
        XCTAssertTrue(store.songs.contains { $0.id == song }, "the server's copy of the song is not archived, and the whole group is read again")
        XCTAssertNotNil(store.song(song))
    }

    /// Intent (PLS-529 change E, the captain's answer `forget`): removing an own song for good also removes its saved versions, drawings,
    /// line notes and ready mark, so a new song with the same title starts clean.
    func testRemovingAnOwnSongForgetsEverythingItOwnedSoANewSongWithTheSameTitleStartsClean() {
        let store = makeStore()
        store.startJustMe()
        store.add(own(1))
        store.add(own(2))
        store.mutate { state in
            for id in ["mine-1", "mine-2"] {
                state.revisions = (state.revisions ?? [:]).merging([
                    id: [SongRevision(date: .now, song: Song(id: id, title: "Old", artist: "", key: "G", time: "4/4", bpm: 90, chordPro: ""))]
                ]) { _, n in n }
                state.ink = state.ink.merging([id: [InkLayer(key: "k", capo: 0, lyricsOnly: false)]]) { _, n in n }
                state.sharedInk = state.sharedInk.merging([id: [InkLayer(key: "k", capo: 0, lyricsOnly: false)]]) { _, n in n }
                state.lineNotes = state.lineNotes.merging([id: [LineNote(section: 0, line: 0, text: "slow")]]) { _, n in n }
                state.sharedLineNotes = state.sharedLineNotes.merging([id: [LineNote(section: 0, line: 0, text: "slow")]]) { _, n in n }
                state.readyEvent(.marked(date: "d-1", song: id))
                state.teamBpm[id] = 70
            }
        }
        XCTAssertEqual(store.removeSong("mine-1"), false)
        let s = store.state
        XCTAssertNil(s.revisions?["mine-1"])
        XCTAssertNil(s.ink["mine-1"])
        XCTAssertNil(s.sharedInk["mine-1"])
        XCTAssertNil(s.lineNotes["mine-1"])
        XCTAssertNil(s.sharedLineNotes["mine-1"])
        XCTAssertFalse(s.readyMarks.isReady("mine-1", on: "d-1"))
        XCTAssertNil(s.teamBpm["mine-1"])
        XCTAssertNotNil(s.revisions?["mine-2"], "another song keeps its versions")
        XCTAssertNotNil(s.ink["mine-2"])
        XCTAssertTrue(s.readyMarks.isReady("mine-2", on: "d-1"))
    }

    func testAnArchivedOwnSongKeepsItsDrawingsAndNotesBecauseASetlistStillPlaysIt() {
        let store = makeStore()
        store.startJustMe()
        store.add(own(1))
        store.saveSetlist(PersonalSetlist(name: "Set", songIDs: ["mine-1"]))
        store.mutate { $0.lineNotes = ["mine-1": [LineNote(section: 0, line: 0, text: "slow")]] }
        XCTAssertEqual(store.removeSong("mine-1"), true)
        XCTAssertNotNil(store.state.lineNotes["mine-1"])
    }

    /// Intent (PLS-529 change E): a removal that arrives from the other device through Plus sync forgets the song's marks as a removal here does.
    func testAnOwnSongDeletedOnTheOtherDeviceForgetsItsVersionsDrawingsAndNotes() {
        let store = makeStore()
        store.startJustMe()
        store.grantPlus()
        store.add(own(1))
        store.mutate { state in
            state.revisions = [
                "mine-1": [SongRevision(date: .now, song: Song(id: "mine-1", title: "Old", artist: "", key: "G", time: "4/4", bpm: 90, chordPro: ""))]
            ]
            state.ink = ["mine-1": [InkLayer(key: "k", capo: 0, lyricsOnly: false)]]
            state.lineNotes = ["mine-1": [LineNote(section: 0, line: 0, text: "slow")]]
            state.readyEvent(.marked(date: "d-1", song: "mine-1"))
        }
        store.mergeOwnSongs([OwnSongDTO(id: "mine-1", body: "{}", updatedAt: Date().addingTimeInterval(60), deleted: true)])
        let s = store.state
        XCTAssertNil(store.song("mine-1"))
        XCTAssertNil(s.revisions?["mine-1"])
        XCTAssertNil(s.ink["mine-1"])
        XCTAssertNil(s.lineNotes["mine-1"])
        XCTAssertFalse(s.readyMarks.isReady("mine-1", on: "d-1"))
    }

    /// A tombstone for an id a group song of this device uses must not remove that song or its marks: only an own song here is forgotten.
    func testATombstoneDoesNotForgetAGroupSongThatUsesTheSameId() {
        let store = makeStore()
        store.startJustMe()
        store.grantPlus()
        var group = own(1)
        group.own = nil
        store.mutate {
            $0.customSongs.append(group)
            $0.lineNotes = ["mine-1": [LineNote(section: 0, line: 0, text: "slow")]]
        }
        store.mergeOwnSongs([OwnSongDTO(id: "mine-1", body: "{}", updatedAt: Date().addingTimeInterval(60), deleted: true)])
        XCTAssertNotNil(store.song("mine-1"))
        XCTAssertNotNil(store.state.lineNotes["mine-1"])
    }
}
