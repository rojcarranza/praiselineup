import XCTest

@testable import Domain
@testable import PraiseLineup

/// Whose link, script note, time and place the church and the phone hold once a new date's first save has lost its answer. Each test plays an
/// order of `proofs/tla/FirstSave.tla` on the app's own code: LastWordsReach, "What the person typed last is what the phone shows
/// and what the server holds once nothing waits", and OthersKept, "A phone whose person typed nothing after the first save left never takes
/// back what another leader changed", which a date holds for each of its words apart.
@MainActor
final class DateEditAfterTimeoutTests: SyncTestCase {
    private let id = "AAAAAAAA-0000-4000-8000-000000000001"
    private let morning = ISO8601DateFormatter().date(from: "2036-12-28T09:00:00Z")!
    private var post: String { "POST churches/\(church)/sundays" }
    private var patch: String { "PATCH churches/\(church)/sundays/\(id)" }

    /// The one date the server holds, in the live server's shape.
    private final class StoredDate {
        var fields: [String: Any]?
        var json: String { fields.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) } ?? "" }
        subscript(field: String) -> String? { fields?[field] as? String }

        func store(_ json: String) { fields = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] }
    }

    /// A leader's phone against the backend's `createSunday`, which answers a repeated first save with what it holds, and its update.
    private func leader() async -> (Store, SyncEngine, StoredDate) {
        let server = StoredDate()
        let (store, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/changes"] = { [songJSON] _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(server.json)],"readyMarks":[],"songs":[\#(songJSON)]}"#
            )
        }
        SyncStub.routes[post] = { [id] body in
            if server.fields == nil { server.store(storedSunday(from: body, id: id)) }
            return (200, server.json)
        }
        SyncStub.routes[patch] = { body in
            server.store(changedSunday(server.json, by: body))
            return (200, server.json)
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(id)/songs"] = { _ in (200, server.json) }
        await engine.syncNow()
        return (store, engine, server)
    }

    /// The leader plans a date with a link and a script note, the server stores it, and its answer never reaches the phone.
    private func planWithALostAnswer(_ store: Store, _ engine: SyncEngine, _ server: StoredDate) async -> String {
        SyncStub.lostAnswers = [post]
        let date = store.planDate(kind: .service, date: morning, place: "Main hall", sets: [], assignments: [:])
        store.saveLineup(Lineup(scriptNote: "Pray first", link: "https://first.example"), for: date.id)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the answer never came")
        XCTAssertEqual(server["scriptNote"], "Pray first", "and the server has the date")
        return date.id
    }

    private func assertNothingWaits(_ store: Store, line: UInt = #line) {
        XCTAssertEqual(store.outbox, [], line: line)
        XCTAssertEqual(store.state.services?.map(\.id), [id], "the date is there once", line: line)
    }

    /// Makes the church refuse new dates while `refuses` says so, and keeps the key each send carried.
    private final class FirstSaves {
        var keys: [String] = []
        var refuses = false
    }

    private func countFirstSaves() -> FirstSaves {
        let sends = FirstSaves()
        let stored = SyncStub.routes[post]!
        SyncStub.routes[post] = { body in
            sends.keys.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["clientID"] as! String)
            return sends.refuses ? (403, #"{"error":true,"reason":"Only a leader can do this."}"#) : stored(body)
        }
        return sends
    }

    /// R1, "A new song, date or event is made once on the server, however often the phone sends it" (docs/ARCHITECTURE.md), in the order
    /// `proofs/tla/FirstSaves-broken-refusal-forgets-key.cfg` shows: the server knows a repeat only by its key.
    func testADateRefusedWhenItWasSentAgainKeepsItsKeyForTheNextEdit() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        let local = await planWithALostAnswer(store, engine, server)
        sends.refuses = true
        await engine.syncNow()
        sends.refuses = false
        store.updateDate(local, kind: .service, date: morning, place: "Side hall", sets: [])
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 4, "lost, refused for the date and for its setlist, then sent with the edit")
        XCTAssertEqual(Set(sends.keys).count, 1, "all four are one save, so the server makes one date")
        XCTAssertEqual(server["place"], "Side hall")
        assertNothingWaits(store)
    }

    /// The same rule when the phone refuses the repeat itself: a date with no team to go to is not sent.
    func testADateThePhoneRefusedToSendAgainKeepsItsKeyForTheNextEdit() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        let local = await planWithALostAnswer(store, engine, server)
        let teams = SyncStub.routes["GET churches/\(church)/teams"]
        SyncStub.routes["GET churches/\(church)/teams"] = { _ in (200, "[]") }
        store.mutate { $0.account?.teamID = nil }
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 1, "the phone sent nothing")
        XCTAssertNotNil(store.lastRefusal)
        SyncStub.routes["GET churches/\(church)/teams"] = teams
        store.updateDate(local, kind: .service, date: morning, place: "Side hall", sets: [])
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 2, "lost, then sent with the edit")
        XCTAssertEqual(Set(sends.keys).count, 1, "both are one save, so the server makes one date")
        XCTAssertEqual(server["place"], "Side hall")
        assertNothingWaits(store)
    }

    /// Review finding: after a refusal the church's copy stands beside this phone's, and deleting this phone's leaves the church's alone. The
    /// setlist sent the date last, so its refusal has to count as the date's.
    func testDeletingARefusedDateLeavesTheCopyTheServerHolds() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        let local = await planWithALostAnswer(store, engine, server)
        sends.refuses = true
        await engine.syncNow()
        sends.refuses = false
        XCTAssertEqual(Set(store.state.services?.map(\.id) ?? []), [local, id], "the church's copy came beside the refused one")
        store.removeService(local)
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 3, "nothing is sent for the refused date")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("DELETE") })
        XCTAssertNil(store.state.sync?.firstSaves[local])
        assertNothingWaits(store)
    }

    func testADateNobodyEditedHereKeepsTheLinkAndScriptNoteAnotherLeaderChanged() async {
        let (store, engine, server) = await leader()
        _ = await planWithALostAnswer(store, engine, server)
        server.fields?["scriptNote"] = "Welcome the guests first"
        server.fields?["notes"] = "https://second.example"
        await engine.syncNow()
        assertNothingWaits(store)
        XCTAssertEqual(server["scriptNote"], "Welcome the guests first", "the other leader's note stays")
        XCTAssertEqual(server["notes"], "https://second.example", "and their link")
        XCTAssertEqual(store.lineup(for: id).scriptNote, "Welcome the guests first", "and this phone shows them")
        XCTAssertEqual(store.lineup(for: id).link, "https://second.example")
    }

    /// A change to the setlist queues the date's own save too, which must carry neither the link nor the note then.
    func testASongAddedHereTakesBackNeitherTheLinkNorTheScriptNoteOfAnotherLeader() async {
        let (store, engine, server) = await leader()
        let date = await planWithALostAnswer(store, engine, server)
        server.fields?["scriptNote"] = "Welcome the guests first"
        server.fields?["notes"] = "https://second.example"
        var lineup = store.lineup(for: date)
        lineup.entries = [LineupEntry(songID: song)]
        store.saveLineup(lineup, for: date)
        await engine.syncNow()
        assertNothingWaits(store)
        XCTAssertEqual(server["scriptNote"], "Welcome the guests first")
        XCTAssertEqual(server["notes"], "https://second.example")
    }

    /// PRD 6.6 rule 22: sent after the publish, the note would wait on the server for the next one.
    func testAScriptNoteEditedHereReachesTheServerBeforeThePublishTappedAfterIt() async {
        let (store, engine, server) = await leader()
        let date = await planWithALostAnswer(store, engine, server)
        let publish = "POST churches/\(church)/sundays/\(id)/publish"
        nonisolated(unsafe) var published: [String?] = []
        SyncStub.routes[publish] = { _ in
            published.append(server["scriptNote"])
            return (200, server.json)
        }
        var lineup = store.lineup(for: date)
        lineup.entries = [LineupEntry(songID: song)]
        lineup.scriptNote = "Pray last"
        store.saveLineup(lineup, for: date, publish: true)
        await engine.syncNow()
        XCTAssertEqual(published, ["Pray last"])
        assertNothingWaits(store)
    }

    func testAScriptNoteEditedHereReachesTheServerBesideTheLinkAnotherLeaderChanged() async {
        let (closed, engine, server) = await leader()
        let date = await planWithALostAnswer(closed, engine, server)
        server.fields?["notes"] = "https://second.example"
        server.fields?["place"] = "Chapel"
        var lineup = closed.lineup(for: date)
        lineup.scriptNote = "Pray first, then the notices"
        closed.saveLineup(lineup, for: date)
        let (store, _, reopened) = await device(at: dir)
        await reopened.syncNow()
        assertNothingWaits(store)
        XCTAssertEqual(server["scriptNote"], "Pray first, then the notices", "the note typed last reaches the church, after a relaunch too")
        XCTAssertEqual(server["notes"], "https://second.example", "and the other leader's link stays")
        XCTAssertEqual(server["place"], "Chapel", "and their place")
        XCTAssertEqual(store.lineup(for: id).scriptNote, "Pray first, then the notices")
        XCTAssertEqual(store.lineup(for: id).link, "https://second.example")
    }

    func testATimeAndPlaceEditedHereReachTheServerBesideTheScriptNoteAnotherLeaderChanged() async {
        let (store, engine, server) = await leader()
        let date = await planWithALostAnswer(store, engine, server)
        server.fields?["scriptNote"] = "Welcome the guests first"
        store.updateDate(date, kind: .rehearsal, date: morning.addingTimeInterval(3_600), place: "Chapel", sets: [])
        await engine.syncNow()
        assertNothingWaits(store)
        XCTAssertEqual(server["serviceAt"], "2036-12-28T10:00:00Z", "the time picked last reaches the church")
        XCTAssertEqual(server["kind"], "rehearsal")
        XCTAssertEqual(server["place"], "Chapel")
        XCTAssertEqual(server["scriptNote"], "Welcome the guests first", "and the other leader's note stays")
        XCTAssertEqual(store.state.services?.first?.date, morning.addingTimeInterval(3_600), "the phone keeps the time through the pull")
    }

    /// The first save may go again with newer words before it arrives, so going back to the earlier words is an edit like any other.
    func testWordsPutBackAfterALostRepeatStillReachTheServer() async {
        let (store, engine, server) = await leader()
        let date = store.planDate(kind: .service, date: morning, place: "", sets: [], assignments: [:])
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: date.id)
        let stored = SyncStub.routes[post]
        SyncStub.routes[post] = { _ in (503, "") }
        await engine.syncNow()
        store.saveLineup(Lineup(scriptNote: "Notices first"), for: date.id)
        SyncStub.routes[post] = stored
        SyncStub.lostAnswers = [post]
        await engine.syncNow()
        XCTAssertEqual(server["scriptNote"], "Notices first", "the repeat reached the server, and its answer was lost")
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: date.id)
        await engine.syncNow()
        assertNothingWaits(store)
        XCTAssertEqual(server["scriptNote"], "Pray first")
        XCTAssertEqual(store.lineup(for: id).scriptNote, "Pray first")
    }
}
