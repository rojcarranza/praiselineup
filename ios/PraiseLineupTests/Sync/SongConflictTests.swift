import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492, change Conflict choice, answer conflict_deleted = bring-back): "Use mine never silently replaces a teammate's newer
/// edit, and a song a leader deleted while the question is up comes back as a new song of mine, with the alert saying a leader deleted it."
@MainActor
final class SongConflictTests: SyncTestCase {
    private let mineSong = Song(id: "s", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[D]mine")
    private var question: SongConflict { SongConflict(mine: mineSong, theirs: mineSong, theirsVersion: 2) }

    // MARK: The moves

    func testUseMineIsSentOnTheVersionThePersonWasShown() {
        XCTAssertEqual(question.after(.chose(.mine)), .sendMine(onVersion: 2))
        XCTAssertEqual(question.after(.chose(.theirs)), .keepTheirs)
    }

    func testADeletedSongAsksToBringMineBack() {
        guard case .stillAsking(let gone) = question.after(.songDeleted) else { return XCTFail("the question stays up") }
        XCTAssertEqual(gone.state, .songGone)
        XCTAssertEqual(gone.after(.chose(.mine)), .bringBack)
        XCTAssertEqual(gone.after(.chose(.theirs)), .keepTheirs)
    }

    func testAStoreSavedBeforeTheStateExistedStillReads() throws {
        let saved = try JSONEncoder().encode(question)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        json["standing"] = nil
        json["myChords"] = nil
        let read = try JSONDecoder().decode(SongConflict.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.state, .open)
        XCTAssertEqual(read.myChords, MyChords(), "a question saved before the person's chords were kept beside it")
    }

    // MARK: Through the app

    /// The phone's edit meets a teammate's version 2: the question is up.
    private func openQuestion(firstPull: String? = nil) async -> (Store, SyncEngine, SongConflict) {
        let (store, _, engine) = await signedIn(changes: firstPull)
        await engine.syncNow()
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n[D]Holy mine"
        store.saveEdited(mine)
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: theirs)) }
        await engine.syncNow()
        return (store, engine, store.conflicts.first!)
    }

    private func changes(songs: String) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs)]}"#
    }

    func testANewerServerCopyPulledWhileTheAlertIsUpMakesUseMineAskAgain() async {
        let (store, engine, conflict) = await openQuestion()
        let newer = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":3"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy newer")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: newer)) }
        await engine.syncNow()
        XCTAssertEqual(store.state.sync?.songVersions[song], 3, "the pull brought a teammate's newer edit")

        nonisolated(unsafe) var baseVersions: [Int] = []
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            baseVersions.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["baseVersion"] as! Int)
            return (409, #"{"message":"The song changed on the server","server":\#(newer)}"#)
        }
        store.resolve(conflict, choosing: .mine)
        await engine.syncNow()
        XCTAssertEqual(baseVersions, [2], "mine goes on the version the person saw, not on the newer one they did not")
        XCTAssertEqual(store.conflicts.count, 1, "the newer edit answers 409 and the person is asked again")
        XCTAssertTrue(store.conflicts[0].theirs.chordPro.contains("Holy newer"))
    }

    func testASongADeletedWhileTheAlertIsUpComesBackAsANewSong() async throws {
        let (store, engine, conflict) = await openQuestion()
        let deleted = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":false,"deletedAt":"2026-10-30T10:57:00Z""#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: deleted)) }
        await engine.syncNow()
        XCTAssertNil(store.song(song), "the leader's delete took the song out of the library")
        XCTAssertEqual(store.conflicts.first?.state, .songGone, "and the question says so")

        let created = "BBBBBBBB-0000-4000-8000-000000000001"
        nonisolated(unsafe) var posted: [String: Any] = [:]
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            posted = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            return (200, self.songJSON.replacingOccurrences(of: self.song, with: created).replacingOccurrences(of: "[D]Holy", with: "[D]Holy mine"))
        }
        store.resolve(try XCTUnwrap(store.conflicts.first), choosing: .mine)
        XCTAssertEqual(store.conflicts, [])
        XCTAssertEqual(store.outbox.count, 1, "the new song waits to be sent")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertTrue((posted["chordpro"] as? String)?.contains("Holy mine") == true, "my version is what the server was sent")
        XCTAssertNil(posted["baseVersion"] ?? nil, "as a new song")
        XCTAssertTrue(store.song(created)?.chordPro.contains("Holy mine") == true)
        _ = conflict
    }

    /// One read brings the archived song and the date that let it go: the question is up already, and no later read brings the song again.
    func testASongArchivedAndLetGoByItsDateInOneReadAsksToBringMineBack() async {
        let (store, engine, _) = await openQuestion(firstPull: changesJSON())
        XCTAssertTrue(store.isUsed(song), "a date plays the song")
        XCTAssertEqual(store.conflicts.first?.state, .open)
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: archived, date: self.dateWithoutTheSong)) }
        await engine.syncNow()
        XCTAssertFalse(store.isUsed(song))
        XCTAssertEqual(store.conflicts.first?.state, .songGone)
    }

    func testASongArchivedWhileTheAlertIsUpAsksToBringMineBack() async {
        let (store, engine, _) = await openQuestion(firstPull: changes(songs: songJSON))
        XCTAssertFalse(store.isUsed(song), "no date uses the song")
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: archived)) }
        await engine.syncNow()
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "an archived song leaves the library")
        XCTAssertEqual(store.conflicts.first?.state, .songGone, "and the question says it was removed, not changed")
    }

    // MARK: The first question after a refused save

    /// What the group's dates do with the song: none plays it, one the phone has read plays it, one it has not read yet does, or the one it
    /// read has let the song go since.
    private enum Played: CaseIterable {
        case never, read, unread, letGo
        var atRefusal: Bool { self == .read || self == .unread }
    }

    private var dateWithoutTheSong: String {
        sundayJSON().replacingOccurrences(of: #""songs":\[.*\]"#, with: #""songs":[]"#, options: .regularExpression)
    }

    private func changes(songs: String, date: String?) -> String {
        changes(songs: songs).replacingOccurrences(of: #""sundays":[]"#, with: #""sundays":[\#(date ?? "")]"#)
    }

    /// A leader's phone with an unsent edit of the song, whose save the server will refuse over a teammate's copy, archived or not.
    private func refusedEdit(archived: Bool, _ played: Played) async -> (Store, AccountModel, SyncEngine) {
        let held = played == .read || played == .letGo ? sundayJSON() : nil
        let (store, account, engine) = await signedIn(changes: changes(songs: songJSON, date: held))
        await engine.syncNow()
        XCTAssertEqual(store.isUsed(song), held != nil, "whether the phone knows a date that plays the song, \(played)")
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n[D]Holy mine"
        store.saveEdited(mine)
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
            .replacingOccurrences(of: #""archived":false"#, with: #""archived":\#(archived)"#)
        let now: String? =
            switch played {
            case .never, .read: nil
            case .unread: sundayJSON()
            case .letGo: dateWithoutTheSong
            }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: theirs, date: now)) }
        return (store, account, engine)
    }

    /// Intent: "When the server refuses a leader's save because a teammate archived the song and no date uses it, the first question the
    /// leader sees says the song was removed and offers Bring mine back." Every mix of a copy archived or not and of what the dates do.
    func testTheFirstQuestionSaysRemovedExactlyWhenTheSongIsArchivedAndNoDatePlaysIt() async throws {
        let all = dir!
        defer { dir = all }
        for archived in [false, true] {
            for played in Played.allCases {
                let mix = "archived \(archived), played \(played)"
                // A phone and a server of its own: the pretend server lists every date it ever gave, also the last mix's.
                dir = all.appendingPathComponent(mix, isDirectory: true)
                SyncStub.reset()
                let (store, _, engine) = await refusedEdit(archived: archived, played)
                // The round asks for the members once its changes are sent, before it reads the group.
                let members = "GET churches/\(church)/members"
                let answer = SyncStub.routes[members]!
                nonisolated(unsafe) var first: SongConflict.State?
                SyncStub.routes[members] = { body in
                    first = MainActor.assumeIsolated { store.conflicts.first?.state }
                    return answer(body)
                }
                await engine.syncNow()
                XCTAssertEqual(first, archived && !played.atRefusal ? .songGone : .open, mix)
                XCTAssertEqual(store.conflicts.map(\.state), [first], "the read after it changes nothing, \(mix)")
                XCTAssertEqual(store.outbox, [], "nothing is sent before the pick, \(mix)")
            }
        }
    }

    /// The same save, refused while the leader has another group open: nothing reads its group again before they come back to it.
    func testTheQuestionOfAClosedGroupSaysRemovedOnceItsGroupOpens() async throws {
        let (store, account, engine) = await refusedEdit(archived: true, .never)
        try await openABand(store, account)
        await engine.syncNow()
        XCTAssertEqual(store.conflicts, [], "the band has no question")
        store.open(group: UUID(uuidString: church)!)
        XCTAssertEqual(store.conflicts.map(\.state), [.songGone])
    }

    func testLetItGoDropsMineWithoutSendingAnything() async throws {
        let (store, engine, _) = await openQuestion()
        let deleted = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":false,"deletedAt":"2026-10-30T10:57:00Z""#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: deleted)) }
        await engine.syncNow()
        store.resolve(try XCTUnwrap(store.conflicts.first), choosing: .theirs)
        XCTAssertEqual(store.conflicts, [])
        XCTAssertEqual(store.outbox, [])
        XCTAssertTrue(store.state.customSongs.isEmpty)
    }
}
