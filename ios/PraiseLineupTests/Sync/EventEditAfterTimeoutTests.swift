import XCTest

@testable import Domain
@testable import PraiseLineup

/// Whose words the church and the phone hold once a new church event's first save has lost its answer (issue #1359). Each test plays an
/// order of `proofs/tla/FirstSave.tla` on the app's own code.
@MainActor
final class EventEditAfterTimeoutTests: SyncTestCase {
    private let carols = "AAAAAAAA-1111-4000-8000-000000000001"
    private let evening = ISO8601DateFormatter().date(from: "2036-12-24T19:00:00Z")!
    private var post: String { "POST churches/\(church)/events" }
    private var patch: String { "PATCH churches/\(church)/events/\(carols)" }

    /// The one event the server holds, in the live server's shape (`Contract/event-create.json`).
    private final class StoredEvent {
        var fields: [String: Any]?
        var title: String? { fields?["title"] as? String }
        var json: String { fields.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) } ?? "" }

        func store(_ body: Data, id: String) {
            var sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent["clientID"] = nil
            if sent["endsAt"] is NSNull { sent["endsAt"] = nil }
            sent["id"] = id
            sent["updatedAt"] = "2036-11-01T10:00:00Z"
            fields = sent
        }
    }

    /// A leader's phone against the backend's `createEvent`, which answers a repeated first save with what it holds, and `updateEvent`.
    private func leader() async -> (Store, SyncEngine, StoredEvent) {
        let server = StoredEvent()
        let (store, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[],"events":[\#(server.json)]}"#
            )
        }
        SyncStub.routes[post] = { [carols] body in
            if server.fields == nil { server.store(body, id: carols) }
            return (200, server.json)
        }
        SyncStub.routes[patch] = { [carols] body in
            server.store(body, id: carols)
            return (200, server.json)
        }
        await engine.syncNow()
        return (store, engine, server)
    }

    /// FirstSave, LastWordsReach: "What the person typed last is what the phone shows and what the server holds once nothing waits."
    func testAnEventEditedAfterItsFirstSaveWasLostReachesTheServer() async throws {
        let (store, engine, server) = await leader()
        SyncStub.lostAnswers = [post]
        let event = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(server.title, "Carols", "the server has it, and the answer was lost")
        XCTAssertTrue(store.updateGroupEvent(event.id, title: "Carols by candlelight", startsAt: evening, endsAt: nil, place: "", note: ""))
        XCTAssertEqual(Store(directory: dir).state.sync?.firstSaves[event.id]?.phase, .editedHere, "a relaunch still knows it was edited")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(server.title, "Carols by candlelight", "the church gets the last title")
        XCTAssertEqual(store.churchEvents.map(\.title), ["Carols by candlelight"], "and the phone keeps it through the pull")
    }

    /// FirstSave, OthersKept: "A phone whose person typed nothing after the first save left never takes back what another leader changed."
    func testAnEventNobodyEditedHereKeepsWhatAnotherLeaderChanged() async throws {
        let (store, engine, server) = await leader()
        SyncStub.lostAnswers = [post]
        _ = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        server.fields?["title"] = "Carols in the park"
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(server.title, "Carols in the park", "the other leader's title stays")
        XCTAssertEqual(store.churchEvents.map(\.title), ["Carols in the park"], "and this phone shows it")
    }

    /// Issue #1651, PRD 6.6 rule 21: a change sent again after a lost answer is answered with what another leader saved since. The pull that
    /// brought theirs may have skipped it, since this one still waited, so only that answer holds it.
    func testAChangeSentAgainShowsWhatAnotherLeaderSavedSince() async throws {
        let (store, engine, server) = await leader()
        _ = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        SyncStub.lostAnswers = [patch]
        XCTAssertTrue(store.updateGroupEvent(carols, title: "Carols by candlelight", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight", "the server has the change, and the answer was lost")
        server.fields?["title"] = "Carols in the park"
        SyncStub.routes[patch] = { _ in (200, server.json) }
        SyncStub.routes["GET churches/\(church)/changes"] = { [nothingNew] _ in (200, nothingNew) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.churchEvents.map(\.title), ["Carols in the park"])
    }

    /// Review finding: after a refusal the church's copy stands beside this phone's, and deleting this phone's leaves the church's alone.
    func testDeletingARefusedEventLeavesTheCopyTheServerHolds() async throws {
        let (store, engine, server) = await leader()
        let stored = SyncStub.routes[post]!
        SyncStub.lostAnswers = [post]
        let event = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        SyncStub.routes[post] = { _ in (403, #"{"error":true,"reason":"Only a leader can do this."}"#) }
        await engine.syncNow()
        SyncStub.routes[post] = stored
        XCTAssertEqual(Set(store.churchEvents.map(\.id)), [event.id, carols], "the church's copy came beside the refused one")
        store.deleteGroupEvent(event.id)
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == post }.count, 2, "nothing is sent for the refused event")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("DELETE") })
        XCTAssertEqual(server.title, "Carols")
        XCTAssertEqual(store.churchEvents.map(\.id), [carols], "the church's copy stays")
        XCTAssertNil(store.state.sync?.firstSaves[event.id])
        XCTAssertEqual(store.outbox, [])
    }

    /// An event added and edited with no network: its first save already carries the last words, so no change goes after it.
    func testAnEditTheFirstSaveCarriedIsNotSentTwice() async throws {
        let (store, engine, server) = await leader()
        SyncStub.offline = true
        let event = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertTrue(store.updateGroupEvent(event.id, title: "Carols by candlelight", startsAt: evening, endsAt: nil, place: "", note: ""))
        SyncStub.offline = false
        await engine.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight")
        XCTAssertEqual(SyncStub.log.filter { $0.key.hasPrefix("P") && $0.key.contains("/events") }.map(\.key), [post])
    }

    /// The same rule when the leader opens another church before the next round. That round reads this church's event list, the server's copy
    /// of the event in it, before it sends this church's changes.
    func testAnEventEditedBeforeAnotherChurchIsOpenedReachesTheServer() async throws {
        let (store, engine, server) = await leader()
        SyncStub.lostAnswers = [post]
        let event = try XCTUnwrap(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertTrue(store.updateGroupEvent(event.id, title: "Carols by candlelight", startsAt: evening, endsAt: nil, place: "", note: ""))

        let harvest = GroupDTO(
            id: UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!, name: "Harvest Church", country: "NL", ccliLicenceNumber: nil, role: .member,
            kind: .church)
        SyncStub.routes["GET churches"] = { [church] _ in
            (
                200,
                #"[{"name":"Probe Church","id":"\#(church)","role":"leader","country":"NL"},{"name":"Harvest Church","id":"\#(harvest.id)","role":"member","country":"NL"}]"#
            )
        }
        SyncStub.routes["GET churches/\(church)/events"] = { _ in (200, "[\(server.json)]") }
        SyncStub.routes["GET churches/\(harvest.id)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        store.mutate { $0.parked[harvest.id.uuidString] = ParkedGroup(church: harvest) }
        store.open(group: harvest.id)
        await engine.syncNow()
        XCTAssertEqual(server.title, "Carols by candlelight", "the church gets the last title")
        XCTAssertEqual(store.lineupEvents(now: evening).map(\.event.title), ["Carols by candlelight"], "Home lists the event once")
    }

    func testAnEditIsNotedOnlyWhileTheFirstSaveIsNotAnsweredAndADeleteStillFollowsIt() {
        let event = GroupEvent(id: "local-1", title: "Carols", startsAt: evening)
        XCTAssertNil(FirstSave.after(.editedHere, from: nil), "nothing was sent yet, so the first save carries the edit")
        let edited = FirstSave.after(.editedHere, from: FirstSave.after(.start(.event, key: event.id), from: nil))
        XCTAssertEqual(edited?.phase, .editedHere)
        XCTAssertEqual(FirstSave.after(.start(.event, key: event.id), from: edited)?.phase, .editedHere, "sent again, the answer may still be older")
        XCTAssertEqual(FirstSave.after(.deletedHere(.event(event)), from: edited)?.phase, .deletedHere)
    }

    /// A phone updated while a first save waits for its answer: 0.7.0 saved the value without the note.
    func testAFirstSaveSavedByAnEarlierVersionStillReads() throws {
        let saved = Data(#"{"kind":"event","key":"local-7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(FirstSave.self, from: saved).phase, .started)
    }
}
