import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.6 rules 20 to 22): a leader's change that names something another leader has just removed still reaches the server, or the app
/// says it was refused, and a publish never goes on over an edit the server refused. The server refuses the whole change over one id it does not have.
/// `sh proofs/cases/R4.sh` plays the orders of two leaders' setlists; these tests hold what the phone sends, and the changes that are no setlist.
@MainActor
final class RemovedMeanwhileTests: SyncTestCase {
    private let grace = "0B8E3D53-5C0B-4F0E-9E0B-0B0C7C3E8A11"
    private let newPlace = "913C3D93-A2A2-43B3-A868-71696569F5FF"
    private let note = "5D0F9B1E-0000-4000-8000-0000000000B1"
    private let notFound = (404, #"{"error":true,"reason":"Not Found"}"#)
    private var date: String { "churches/\(church)/sundays/\(sunday)" }
    private var notes: String { "churches/\(church)/songs/\(song)/notes" }

    private func json(_ body: Data) -> [String: Any] { (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:] }

    /// The date as the server has it now: Holy is out of it, or in it again at a new place.
    private func dateNow(holyIsBack: Bool = false) -> String {
        holyIsBack
            ? sundayJSON().replacingOccurrences(of: lineupSong, with: newPlace)
            : #"{"notes":"https:\/\/x.org","updatedAt":"2026-10-30T10:58:00Z","roles":[],"teamID":"\#(team)","id":"\#(sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"Pray first","publishedAt":"2026-10-30T10:58:00Z","songs":[]}"#
    }

    /// A leader's phone that has read Holy on a published date, before another leader took it out. The server refuses what names its old place.
    private func leader(holyIsBack: Bool = false) async -> (Store, SyncEngine) {
        let two = changesJSON().replacingOccurrences(
            of: #""songs":[\#(songJSON)]"#,
            with: #""songs":[\#(songJSON),\#(songJSON.replacingOccurrences(of: song, with: grace).replacingOccurrences(of: "Holy", with: "Grace"))]"#)
        let (store, _, engine) = await signedIn(changes: two)
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        // These tests look at the phone once its queue went, before the group's date list brings the server's copy.
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (503, "{}") }
        SyncStub.routes["GET \(date)"] = { _ in (200, self.dateNow(holyIsBack: holyIsBack)) }
        for id in [song, grace] { SyncStub.routes["GET churches/\(church)/songs/\(id)"] = { _ in (200, self.songJSON) } }
        SyncStub.routes["PATCH \(date)"] = { _ in (200, self.dateNow()) }
        SyncStub.routes["POST \(date)/publish"] = { _ in (200, self.dateNow()) }
        SyncStub.routes["PUT \(date)/songs"] = { body in
            String(decoding: body, as: UTF8.self).contains(self.lineupSong) ? self.notFound : (200, self.dateNow())
        }
        return (store, engine)
    }

    private func addGrace(to store: Store, publish: Bool) {
        var lineup = store.lineup(for: sunday)
        lineup.entries.append(LineupEntry(songID: grace))
        store.saveLineup(lineup, for: sunday, publish: publish)
    }

    private func changes(_ engine: SyncEngine) async -> [String] { await requests { await engine.syncNow() }.filter { !$0.hasPrefix("GET ") } }

    // MARK: The setlist

    /// The last save wins (rule 21): the leader's setlist goes as they saw it, so the song another leader took out comes back as a new one.
    func testASongAddedBesideARemovedOneGoesAndThenThePublish() async {
        let (store, engine) = await leader()
        addGrace(to: store, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs", "PUT \(date)/songs", "POST \(date)/publish"])
        let taken = SyncStub.log.last { $0.key == "PUT \(date)/songs" }.map { json($0.body)["songs"] as? [[String: Any]] ?? [] } ?? []
        XCTAssertEqual(taken.map { $0["songID"] as? String }, [song, grace])
        XCTAssertEqual(taken.compactMap { $0["id"] as? String }, [], "the place that is gone is not named again")
        XCTAssertNil(store.lastRefusal)
    }

    /// The song was also deleted from the library, which the server allows only once it is out of every setlist.
    func testARemovedSongThatLeftTheLibraryTooDoesNotTakeTheEditWithIt() async {
        let (store, engine) = await leader()
        SyncStub.routes["GET churches/\(church)/songs/\(song)"] = { _ in self.notFound }
        SyncStub.routes["PUT \(date)/songs"] = { body in
            String(decoding: body, as: UTF8.self).contains(self.song) ? self.notFound : (200, self.dateNow())
        }
        addGrace(to: store, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs", "PUT \(date)/songs", "POST \(date)/publish"])
        XCTAssertEqual(store.lineup(for: sunday).songIDs, [grace])
        XCTAssertNil(store.lastRefusal)
    }

    /// A song this leader added is an edit the team was promised: when it is gone, the rest goes and the publish waits for the leader.
    func testAnAddedSongThatLeftTheLibraryHoldsThePublish() async {
        let (store, engine) = await leader(holyIsBack: true)
        SyncStub.routes["GET churches/\(church)/songs/\(grace)"] = { _ in self.notFound }
        SyncStub.routes["PUT \(date)/songs"] = { body in
            let sent = String(decoding: body, as: UTF8.self)
            return sent.contains(self.grace) || sent.contains(self.lineupSong) ? self.notFound : (200, self.dateNow(holyIsBack: true))
        }
        addGrace(to: store, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs", "PUT \(date)/songs"])
        XCTAssertEqual(store.lastRefusal, "Not Found")
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
    }

    /// The same, with the network gone before the rest of the setlist could go: the next round has only that rest to send.
    func testAnAddedSongThatLeftTheLibraryHoldsThePublishAlsoAfterALostConnection() async {
        let (store, engine) = await leader()
        SyncStub.routes["GET churches/\(church)/songs/\(grace)"] = { _ in self.notFound }
        nonisolated(unsafe) var isDown = true
        SyncStub.routes["PUT \(date)/songs"] = { body in
            let sent = String(decoding: body, as: UTF8.self)
            if sent.contains(self.grace) || sent.contains(self.lineupSong) { return self.notFound }
            return isDown ? (503, "{}") : (200, self.dateNow(holyIsBack: true))
        }
        addGrace(to: store, publish: true)
        _ = await changes(engine)
        XCTAssertEqual(store.lastRefusal, "Not Found")
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
        isDown = false
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs"])
    }

    /// A tempo or a key saved for the team and a ready mark are no edit of the setlist, so none puts back a song another leader took out.
    func testWhatIsSavedForOneSongGoesToItsNewPlaceAndNeverPutsARemovedSongBack() async {
        let saves: [(route: String, make: (Store) -> Void)] = [
            ("tempo", { $0.saveTeamTempo(100, for: self.song, from: .date(self.sunday)) }),
            ("key", { $0.setLineupKey("A", for: self.song, on: self.sunday) }),
            ("ready", { $0.setReady(true, for: self.song) }),
        ]
        for (route, make) in saves {
            for back in [true, false] {
                SyncStub.reset()
                dir = dir.appendingPathComponent("\(route)-\(back)")
                let (store, engine) = await leader(holyIsBack: back)
                SyncStub.routes["PUT \(date)/songs/\(lineupSong)/\(route)"] = { _ in self.notFound }
                SyncStub.routes["PUT \(date)/songs/\(newPlace)/\(route)"] = { _ in
                    (
                        200,
                        #"{"notes":"","tempo":100,"songID":"\#(self.song)","id":"\#(self.newPlace)","links":[],"key":"A","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
                    )
                }
                make(store)
                let sent = await changes(engine).filter { $0.contains(sunday) }
                XCTAssertEqual(
                    sent, ["PUT \(date)/songs/\(lineupSong)/\(route)"] + (back ? ["PUT \(date)/songs/\(newPlace)/\(route)"] : []), "back: \(back)")
            }
        }
    }

    // MARK: A publish after an edit the server refused

    func testARefusedSetlistHoldsThePublishAndSaysSo() async {
        let (store, engine) = await leader()
        SyncStub.routes["PUT \(date)/songs"] = { _ in (422, #"{"error":true,"reason":"That note is too long"}"#) }
        addGrace(to: store, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs"])
        XCTAssertEqual(store.nextDate.lineup, .editWaiting, "it stops saying Publishing")
        XCTAssertEqual(store.lastRefusal, "That note is too long")
    }

    /// The server refuses the setlist in the way it refuses a removed song, but the date there is as this phone knows it: sending the same
    /// setlist again would only be refused again.
    func testARefusalThatNoRemovalExplainsIsNotSentAgain() async {
        let (store, engine) = await leader()
        SyncStub.routes["GET \(date)"] = { _ in (200, self.sundayJSON()) }
        SyncStub.routes["PUT \(date)/songs"] = { _ in (400, #"{"error":true,"reason":"That setlist cannot be read"}"#) }
        addGrace(to: store, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs"])
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
        XCTAssertEqual(store.lastRefusal, "That setlist cannot be read")
    }

    func testARefusedScriptNoteHoldsThePublishAndARefusedPlaceDoesNot() async {
        for (place, refused) in [("Nowhere", "Nowhere"), ("Nowhere", "Pray last")] {
            SyncStub.reset()
            dir = dir.appendingPathComponent(refused)
            let (store, engine) = await leader(holyIsBack: true)
            SyncStub.routes["PUT \(date)/songs"] = { _ in (200, self.sundayJSON()) }
            SyncStub.routes["PATCH \(date)"] = { body in
                String(decoding: body, as: UTF8.self).contains(refused) ? (422, #"{"error":true,"reason":"Not like this"}"#) : (200, self.sundayJSON())
            }
            let held = store.nextDate
            store.updateDate(sunday, kind: held.kind, date: held.date, place: place, sets: held.sets)
            var lineup = store.lineup(for: sunday)
            lineup.scriptNote = "Pray last"
            store.saveLineup(lineup, for: sunday, publish: true)
            let sent = await changes(engine)
            XCTAssertEqual(sent.contains("POST \(date)/publish"), refused == "Nowhere", "\(refused) was refused")
            XCTAssertEqual(store.lastRefusal, "Not like this")
        }
    }

    /// The edit made while the refused one was on its way carries the whole setlist, so its publish goes.
    func testAnEditMadeDuringTheRefusedSaveGoesWithItsPublish() async {
        let (store, engine) = await leader()
        nonisolated(unsafe) var edited = false
        SyncStub.routes["PUT \(date)/songs"] = { _ in
            guard !edited else { return (200, self.dateNow()) }
            edited = true
            self.addGrace(to: store, publish: false)
            return (422, #"{"error":true,"reason":"Not like this"}"#)
        }
        var lineup = store.lineup(for: sunday)
        lineup.entries[0].note = "low"
        store.saveLineup(lineup, for: sunday, publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent, ["PUT \(date)/songs", "PUT \(date)/songs", "POST \(date)/publish"])
    }

    /// The same for a script note: its new words go in a request of their own, before the publish.
    func testAScriptNoteEditedDuringItsRefusalGoesWithItsPublish() async {
        let (store, engine) = await leader(holyIsBack: true)
        SyncStub.routes["PUT \(date)/songs"] = { _ in (200, self.sundayJSON()) }
        func write(_ words: String, publish: Bool) {
            var lineup = store.lineup(for: sunday)
            lineup.scriptNote = words
            store.saveLineup(lineup, for: sunday, publish: publish)
        }
        SyncStub.routes["PATCH \(date)"] = { body in
            guard String(decoding: body, as: UTF8.self).contains("Pray last") else { return (200, self.sundayJSON()) }
            write("Pray now", publish: false)
            return (422, #"{"error":true,"reason":"Not like this"}"#)
        }
        write("Pray last", publish: true)
        let sent = await changes(engine)
        XCTAssertEqual(sent.filter { $0.hasPrefix("PATCH") }.count, 2)
        XCTAssertEqual(sent.last, "POST \(date)/publish")
    }

    // MARK: A church event

    /// Another leader deleted the event, and this phone has not read that yet: it says the edit was not saved, and then the event goes.
    /// Deleting it here as well asks for what is already done, so that says nothing.
    func testAnEditOfADeletedEventIsSaidToBeRefusedAndADeleteOfItIsNot() async throws {
        let carols = "AAAAAAAA-1111-4000-8000-000000000001"
        for edits in [true, false] {
            SyncStub.reset()
            dir = dir.appendingPathComponent("\(edits)")
            let server = StoredEvent()
            server.create(Data(#"{"title":"Carols","startsAt":"2036-12-24T19:00:00Z","place":"Main hall","note":""}"#.utf8), id: carols)
            stubChurch(role: "leader")
            SyncStub.routes["GET churches/\(church)/changes"] = { _ in
                (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[],"events":[\#(server.json)]}"#)
            }
            let (store, _, engine) = await device(at: dir)
            await engine.syncNow()
            let event = try XCTUnwrap(store.churchEvents.first)
            server.fields?["deletedAt"] = "2036-11-01T10:00:00Z"
            let route = "\(edits ? "PATCH" : "DELETE") churches/\(church)/events/\(carols)"
            SyncStub.routes[route] = { _ in self.notFound }
            if edits {
                XCTAssertTrue(
                    store.updateGroupEvent(event.id, title: event.title, startsAt: event.startsAt, endsAt: event.endsAt, place: "City park", note: event.note))
            } else {
                store.deleteGroupEvent(event.id)
            }
            let sent = await changes(engine)
            XCTAssertEqual(sent, [route])
            XCTAssertEqual(store.lastRefusal, edits ? "Not Found" : nil)
            XCTAssertEqual(store.churchEvents, [])
            XCTAssertEqual(store.outbox.waiting, [])
        }
    }

    // MARK: Notes and parts

    /// The server keeps a note of a song that left a setlist as a private one with no place, so a new one goes there as well.
    func testANewNoteOnARemovedSongGoesWithNoPlaceAndOneOnASongPutBackWithItsNewPlace() async {
        for back in [false, true] {
            SyncStub.reset()
            dir = dir.appendingPathComponent("\(back)")
            let (store, engine) = await leader(holyIsBack: back)
            SyncStub.routes["GET \(notes)"] = { _ in (200, "[]") }
            nonisolated(unsafe) var taken: [String?] = []
            SyncStub.routes["POST \(notes)"] = { body in
                let place = self.json(body)["lineupSongID"] as? String
                guard place != self.lineupSong else { return self.notFound }
                taken.append(place)
                return (
                    200,
                    #"{"id":"\#(self.note)","songID":"\#(self.song)","authorID":"\#(self.me)","sectionIndex":0,"lineIndex":0,"updatedAt":"2026-11-07T10:00:00Z","body":"softly here","shared":false}"#
                )
            }
            store.setLineNote("softly here", for: song, section: 0, line: 0)
            await engine.syncNow()
            XCTAssertEqual(taken, [back ? newPlace : nil])
            XCTAssertEqual(store.lineNote(song, section: 0, line: 0)?.noteID, note)
            XCTAssertNil(store.lastRefusal)
        }
    }

    /// A shared note shows on the setlist's song, so the server refuses its new words once the song is out of there. They stay as the leader's
    /// own private note, which is what the server made of it.
    func testNewWordsOfASharedNoteOnARemovedSongStayAsAPrivateNote() async {
        let (store, engine) = await leader()
        SyncStub.routes["GET \(notes)"] = { _ in (200, "[]") }
        func answer(_ words: String, shared: Bool) -> String {
            #"{"id":"\#(note)","songID":"\#(song)","lineupSongID":\#(shared ? "\"\(lineupSong)\"" : "null"),"authorID":"\#(me)","sectionIndex":0,"lineIndex":0,"updatedAt":"2026-11-07T10:00:00Z","body":"\#(words)","shared":\#(shared)}"#
        }
        SyncStub.routes["POST \(notes)"] = { _ in (200, answer("softly", shared: true)) }
        store.setLineNote("softly", for: song, section: 0, line: 0)
        store.setLineNoteShared(true, for: song, section: 0, line: 0, lineupSongID: lineupSong)
        await engine.syncNow()
        nonisolated(unsafe) var taken: [Bool] = []
        SyncStub.routes["PATCH churches/\(church)/notes/\(note)"] = { body in
            let shared = self.json(body)["shared"] as? Bool ?? false
            guard !shared else { return (400, #"{"error":true,"reason":"Share a note on a song in a lineup"}"#) }
            taken.append(shared)
            return (200, answer("louder", shared: false))
        }
        store.setLineNote("louder", for: song, section: 0, line: 0)
        await engine.syncNow()
        XCTAssertEqual(taken, [false])
        XCTAssertEqual(store.lineNote(song, section: 0, line: 0)?.text, "louder")
        XCTAssertNil(store.lastRefusal)
    }

    /// Another leader removed Daniel, and Maya, who served without the app, has joined: the server takes neither as this phone knows them.
    func testPartsGoWithoutAMemberAnotherLeaderRemovedAndToAPersonWhoHasJoined() async {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        let mayaNow = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E12"
        SyncStub.routes["GET churches/\(church)/members"] = { _ in
            (
                200,
                #"[{"teamIDs":["\#(self.team)"],"role":"church_admin","displayName":"Anna Probe","userID":"\#(self.me)"},{"teamIDs":[],"role":"member","displayName":"Maya Keys","userID":"\#(mayaNow)"}]"#
            )
        }
        SyncStub.routes["GET churches/\(church)/people"] = { _ in
            (
                200,
                #"[{"id":"\#(self.maya)","displayName":"Maya Keys","userID":"\#(mayaNow)","updatedAt":"2026-10-30T10:56:56Z"},{"id":"\#(self.sam)","displayName":"Sam Drums","updatedAt":"2026-10-30T10:55:56Z"}]"#
            )
        }
        nonisolated(unsafe) var taken: [[String: String]] = []
        SyncStub.routes["PUT \(date)/roles"] = { body in
            let sent = String(decoding: body, as: UTF8.self)
            guard !sent.contains(self.other) else { return self.notFound }
            guard !sent.contains(self.maya) else {
                return (400, #"{"error":true,"reason":"That person is linked to a member; assign the member"}"#)
            }
            taken = self.json(body)["roles"] as? [[String: String]] ?? []
            return (200, "{}")
        }
        store.assign(["Keys": "Maya Keys", "Drums": key(other), "Vocals": key(me), "Bass": "Sam Drums"], to: sunday)
        await engine.syncNow()
        XCTAssertEqual(
            Set(taken.map { $0["roleName"]! + ":" + ($0["personID"] ?? $0["userID"]!) }), ["Keys:\(mayaNow)", "Vocals:\(me)", "Bass:\(sam)"])
        XCTAssertNil(store.lastRefusal)
    }
}
