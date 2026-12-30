import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.6 rule 22): an edit made while a setlist says Publishing goes to the team with that publish, and a change to the sets on a
/// published setlist reaches the team at once. `sh proofs/cases/R4.sh` plays the orders of two leaders' changes on a server that keeps the
/// rule's two copies; these tests hold what the phone sends for it.
@MainActor
final class EditWhilePublishingTests: SyncTestCase {
    private var date: String { "churches/\(church)/sundays/\(sunday)" }
    private var publish: String { "POST \(date)/publish" }
    private let twoSets = [GigSet(name: "Set 1", minutes: 45), GigSet(name: "Set 2", minutes: 40)]

    /// A leader's phone that has read a published setlist, with a server that takes every change.
    private func leader() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        for route in ["PATCH \(date)", "PUT \(date)/songs", publish] { SyncStub.routes[route] = { _ in (200, self.sundayJSON()) } }
        return (store, engine)
    }

    private func changeNote(_ note: String, in store: Store, publish: Bool = false) {
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = note
        store.saveLineup(lineup, for: sunday, publish: publish)
    }

    private func refusePlaces() {
        SyncStub.routes["PATCH \(date)"] = { body in
            let place = String(decoding: body, as: UTF8.self).contains("Nowhere")
            return place ? (422, #"{"error":true,"reason":"No such place"}"#) : (200, self.sundayJSON())
        }
    }

    /// The changes sent since the last look, each with its body.
    private func sent(_ engine: SyncEngine) async throws -> [(key: String, body: [String: Any])] {
        SyncStub.log.removeAll()
        await engine.syncNow()
        return try SyncStub.log.filter { !$0.key.hasPrefix("GET ") }.map { call in
            (call.key, call.body.isEmpty ? [:] : try XCTUnwrap(JSONSerialization.jsonObject(with: call.body) as? [String: Any]))
        }
    }

    func testANoteChangedWhileThePublishIsOnItsWayIsFollowedByAnotherPublish() async throws {
        let (store, engine) = await leader()
        changeNote("Pray later", in: store, publish: true)
        nonisolated(unsafe) var edited = false
        nonisolated(unsafe) var badges: [SetlistPhase] = []
        SyncStub.routes[publish] = { _ in
            if !edited { self.changeNote("Pray last", in: store) }
            edited = true
            return (200, self.sundayJSON())
        }
        SyncStub.routes["PATCH \(date)"] = { _ in
            badges.append(store.nextDate.lineup)
            return (200, self.sundayJSON())
        }
        let changes = try await sent(engine)
        XCTAssertEqual(
            changes.map(\.key), ["PATCH \(date)", "PUT \(date)/songs", publish, "PATCH \(date)", "PUT \(date)/songs", publish],
            "the server had taken the first publish, so the later note needs one of its own")
        XCTAssertEqual(changes.compactMap { $0.body["scriptNote"] as? String }, ["Pray later", "Pray last"])
        XCTAssertEqual(badges, [.publishingEdit, .publishingEdit], "it says Publishing until the note is with the team")
        XCTAssertEqual(store.nextDate.lineup, .published)
        XCTAssertEqual(store.outbox, [])
    }

    /// The link and the note this phone holds may be older than another leader's, so they stay home.
    func testChangedSetsGoWithoutTheNoteThisPhoneHolds() async throws {
        let (store, engine) = await leader()
        let held = store.nextDate
        store.updateDate(sunday, kind: held.kind, date: held.date, place: held.place, sets: twoSets)
        XCTAssertEqual(store.nextDate.lineup, .published)
        let changes = try await sent(engine)
        XCTAssertEqual(changes.map(\.key), ["PATCH \(date)"])
        XCTAssertNotNil(changes.first?.body["sets"])
        XCTAssertNil(changes.first?.body["scriptNote"])
        XCTAssertNil(changes.first?.body["notes"])
    }

    /// Sent in one request with a new note, the sets would wait with it for the next publish.
    func testSetsAndANoteChangedOfflineGoApartTheSetsFirst() async throws {
        let (store, engine) = await leader()
        let held = store.nextDate
        store.updateDate(sunday, kind: held.kind, date: held.date, place: held.place, sets: twoSets)
        changeNote("Pray later", in: store)
        let changes = try await sent(engine)
        XCTAssertEqual(changes.map(\.key), ["PATCH \(date)", "PATCH \(date)", "PUT \(date)/songs"])
        XCTAssertNotNil(changes[0].body["sets"])
        XCTAssertNil(changes[0].body["scriptNote"])
        XCTAssertEqual(changes[1].body["scriptNote"] as? String, "Pray later")
        XCTAssertNil(changes[1].body["sets"])
    }

    /// The server moves a removed set's songs into the last set left only when it hears that the set went. Told of the new set alone, it would
    /// leave them where the removed one stood, and the next pull would put them there on this phone too.
    func testASetRemovedAndAddedAgainGoesAsTwoChanges() async throws {
        let (store, engine) = await leader()
        let held = store.nextDate
        func change(to sets: [GigSet]) { store.updateDate(sunday, kind: held.kind, date: held.date, place: held.place, sets: sets) }
        change(to: twoSets)
        nonisolated(unsafe) var edited = false
        SyncStub.routes["PATCH \(date)"] = { _ in
            if !edited {
                change(to: Array(self.twoSets.prefix(1)))
                change(to: self.twoSets)
            }
            edited = true
            return (200, self.sundayJSON())
        }
        let changes = try await sent(engine)
        XCTAssertEqual(changes.map { ($0.body["sets"] as? [Any])?.count }, [2, 1, 2], "the same sets again, but the second is a new one")
        XCTAssertEqual(store.outbox, [])
    }

    func testANoteChangedAgainDuringItsSaveGoesOnceMore() async throws {
        let (store, engine) = await leader()
        changeNote("Pray later", in: store)
        nonisolated(unsafe) var edited = false
        SyncStub.routes["PATCH \(date)"] = { _ in
            if !edited { self.changeNote("Pray last", in: store) }
            edited = true
            return (200, self.sundayJSON())
        }
        let changes = try await sent(engine)
        XCTAssertEqual(changes.compactMap { $0.body["scriptNote"] as? String }, ["Pray later", "Pray last"])
    }

    /// PRD 6.6 rule 20: the server refused the place, and nobody heard that it also lost the note.
    func testANoteStillGoesWhenThePlaceSentBeforeItIsRefused() async throws {
        let (store, engine) = await leader()
        let held = store.nextDate
        store.updateDate(sunday, kind: held.kind, date: held.date, place: "Nowhere", sets: held.sets)
        changeNote("Pray later", in: store)
        refusePlaces()
        let changes = try await sent(engine)
        XCTAssertEqual(changes.compactMap { $0.body["scriptNote"] as? String }, ["Pray later"])
        XCTAssertEqual(store.lastRefusal, "No such place")
    }

    /// PRD 6.6 rule 20: the app says what the server refused, also when the note's own save then finds no server.
    func testARefusedPlaceIsSaidWhenTheNoteBehindItHasToWait() async throws {
        let (store, engine) = await leader()
        let held = store.nextDate
        store.updateDate(sunday, kind: held.kind, date: held.date, place: "Nowhere", sets: held.sets)
        changeNote("Pray later", in: store)
        SyncStub.routes["PATCH \(date)"] = { body in
            String(decoding: body, as: UTF8.self).contains("Nowhere") ? (422, #"{"error":true,"reason":"No such place"}"#) : (503, "")
        }
        _ = try await sent(engine)
        XCTAssertEqual(store.lastRefusal, "No such place")
        XCTAssertEqual(store.outbox.waiting.first, .sunday(sunday), "the note still waits")
    }

    /// PRD 6.6 rule 20 again: the setlist was on its way when the date was changed, so it goes before the date's own change, behind the sets alone.
    /// Changed again since, it goes as a new save.
    func testASongStillGoesWhenThePlaceChangedAfterItIsRefused() async throws {
        let (store, engine) = await leader()
        let songs = store.lineup(for: sunday).entries
        try await loseTheSetlist(from: store, engine)
        changeSongs(to: songs, in: store)
        let changes = try await sentWithARefusedPlace(from: store, engine)
        XCTAssertEqual(changes.map(\.key), ["PATCH \(date)", "PUT \(date)/songs", "PATCH \(date)"])
        XCTAssertNotNil(changes[0].body["sets"])
        XCTAssertNil(changes[0].body["place"], "refused with the place, the sets would not be there for the song's save")
        XCTAssertEqual(store.lastRefusal, "No such place")
    }

    /// Issue #1651: the setlist may have reached the server, so it goes again before anything changed since, and the refused place still costs
    /// neither it nor the sets.
    func testASetlistSentAgainGoesBeforeTheSetsAndTheRefusedPlace() async throws {
        let (store, engine) = await leader()
        try await loseTheSetlist(from: store, engine)
        let changes = try await sentWithARefusedPlace(from: store, engine)
        XCTAssertEqual(changes.map(\.key), ["PUT \(date)/songs", "PATCH \(date)", "PATCH \(date)"])
        XCTAssertNotNil(changes[1].body["sets"])
        XCTAssertNil(changes[1].body["place"], "refused with the place, the sets would be lost with it")
        XCTAssertEqual(store.lastRefusal, "No such place")
    }

    private func changeSongs(to songs: [LineupEntry], in store: Store) {
        var lineup = store.lineup(for: sunday)
        lineup.entries = songs
        store.saveLineup(lineup, for: sunday)
    }

    /// The leader empties the setlist, and no answer comes to its save.
    private func loseTheSetlist(from store: Store, _ engine: SyncEngine) async throws {
        SyncStub.routes["PUT \(date)/songs"] = { _ in (503, "") }
        changeSongs(to: [], in: store)
        _ = try await sent(engine)
        SyncStub.routes["PUT \(date)/songs"] = { _ in (200, self.sundayJSON()) }
    }

    /// What goes when the leader, with a setlist waiting, gives the date two sets and a place the server refuses.
    private func sentWithARefusedPlace(from store: Store, _ engine: SyncEngine) async throws -> [(key: String, body: [String: Any])] {
        let held = store.nextDate
        store.updateDate(sunday, kind: held.kind, date: held.date, place: "Nowhere", sets: twoSets)
        XCTAssertEqual(store.outbox.waiting, [.lineup(sunday), .sunday(sunday)])
        refusePlaces()
        return try await sent(engine)
    }

    /// A change the server refused is dropped (TECH-SPEC section 6), so the next setlist save does not bring it back.
    func testARefusedNoteIsNotSentAgainWithTheNextSetlistSave() async throws {
        let (store, engine) = await leader()
        changeNote("Pray later", in: store)
        SyncStub.routes["PATCH \(date)"] = { _ in (422, #"{"error":true,"reason":"That note is too long"}"#) }
        _ = try await sent(engine)
        var lineup = store.lineup(for: sunday)
        lineup.entries = []
        store.saveLineup(lineup, for: sunday)
        let changes = try await sent(engine)
        XCTAssertEqual(changes.map(\.key), ["PUT \(date)/songs"])
    }
}
