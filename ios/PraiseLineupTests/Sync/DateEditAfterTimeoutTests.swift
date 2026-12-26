import XCTest

@testable import Domain
@testable import PraiseLineup

/// Whose link, script note, time and place the church and the phone hold once a new date's first save has lost its answer. Each test plays an
/// order of `docs/state-machines/FirstSave.tla` on the app's own code: LastWordsReach, "What the person typed last is what the phone shows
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
        SyncStub.routes[patch] = { [id, team] body in
            server.store(storedSunday(from: body, id: id, teamID: team))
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

    /// A change to the setlist queues the date's own save too, which carries the link and the note with it.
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

    /// The date's change goes whole, so the words nobody edited here must be the server's by then.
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
