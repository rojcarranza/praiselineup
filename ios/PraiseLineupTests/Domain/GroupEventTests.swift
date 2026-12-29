// `GroupEventTests` covers arrival and tombstones, outbox sends and retries, validation, Home across churches and
// the calendar plan;

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Church events (PLS-309, direction 1): what a leader or church admin adds for the whole church, which every member of a church group sees
/// on the Schedule and Home and in their own calendar. Intent: the server's events arrive with `/changes` and a deleted one leaves; an
/// event added, edited or deleted here goes through the outbox with the server's own rules (a local id as the key, a missing end sent as
/// null) and a pull never undoes what waits to be sent; a band never has events; a tapped event push opens the event and is muted with
/// announcements; the Add my services to Calendar switch also writes church events.
@MainActor
final class GroupEventTests: SyncTestCase {
    private let christmas = "AAAAAAAA-1111-4000-8000-000000000001"
    private let lunch = "AAAAAAAA-1111-4000-8000-000000000002"
    private let start = "2036-12-24T19:00:00Z"

    private func eventJSON(
        _ id: String, title: String = "Christmas Eve service", at: String = "2036-12-24T19:00:00Z", end: String? = "2036-12-24T20:30:00Z",
        place: String = "Main hall", note: String = "Doors open at 18:15", deleted: Bool = false
    ) -> String {
        let endsAt = end.map { #""endsAt":"\#($0)","# } ?? ""
        let gone = deleted ? #""deletedAt":"2036-11-01T10:00:00Z","# : ""
        return
            #"{"id":"\#(id)","title":"\#(title)",\#(endsAt)\#(gone)"startsAt":"\#(at)","place":"\#(place)","note":"\#(note)","updatedAt":"2036-11-01T10:00:00Z"}"#
    }

    /// The server's answer to a save it takes: the event under its own id, in the words that were sent.
    private func savedJSON(_ id: String, _ sent: Data) -> String {
        let words = try! JSONSerialization.jsonObject(with: sent) as! [String: Any]
        return eventJSON(
            id, title: words["title"] as! String, at: words["startsAt"] as! String, end: words["endsAt"] as? String, place: words["place"] as! String,
            note: words["note"] as! String)
    }

    private func changes(events: [String]) -> String {
        changesJSON().replacingOccurrences(of: #""notes":[],"#, with: #""notes":[],"events":[\#(events.joined(separator: ","))],"#)
    }

    private var eventsPath: String { "churches/\(church)/events" }

    private func body(_ call: SyncStub.Call?) -> [String: Any] {
        (call.flatMap { try? JSONSerialization.jsonObject(with: $0.body) } as? [String: Any]) ?? [:]
    }

    // MARK: Arriving

    func testTheChurchsEventsArriveWithChangesAndADeletedOneLeaves() async {
        let (store, _, engine) = await signedIn(
            changes: changes(events: [eventJSON(christmas), eventJSON(lunch, title: "Lunch", at: "2036-12-20T12:30:00Z", end: nil)]))
        await engine.syncNow()
        XCTAssertEqual(store.churchEvents.map(\.title), ["Lunch", "Christmas Eve service"], "soonest first")
        let first = try? XCTUnwrap(store.churchEvents.last)
        XCTAssertEqual(first?.place, "Main hall")
        XCTAssertEqual(first?.endsAt, ISO8601DateFormatter().date(from: "2036-12-24T20:30:00Z"))
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(events: [self.eventJSON(self.lunch, title: "", deleted: true)])) }
        await engine.syncNow()
        XCTAssertEqual(store.churchEvents.map(\.title), ["Christmas Eve service"], "a deleted event is dropped from the phone")
    }

    func testEventsAddedBeforeThePhonesCursorAreReadOnceFromTheList() async {
        let (store, _, engine) = await signedIn(changes: changes(events: []))
        SyncStub.routes["GET \(eventsPath)"] = { _ in (200, "[\(self.eventJSON(self.christmas)),\(self.eventJSON(self.lunch, title: "Lunch", deleted: true))]")
        }
        await engine.syncNow()
        XCTAssertEqual(
            store.churchEvents.map(\.title), ["Christmas Eve service"], "an event /changes will not send again still arrives; a deleted one does not")
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "GET \(eventsPath)" }.count, 1, "the list is read once, then /changes keeps it")
    }

    func testABandHasNoEventsEvenIfTheServerSendsSome() async {
        stubChurch(role: "leader", changes: changes(events: [eventJSON(christmas)]))
        SyncStub.routes["GET churches"] = { _ in (200, #"[{"name":"The Wanderers","id":"\#(self.church)","role":"leader","country":"","kind":"band"}]"#) }
        let (store, _, engine) = await device(at: dir)
        await engine.syncNow()
        XCTAssertEqual(store.kind, .band)
        XCTAssertTrue(store.churchEvents.isEmpty)
        XCTAssertFalse(store.canEditEvents)
        XCTAssertNil(store.addGroupEvent(title: "Gig party", startsAt: .now, endsAt: nil, place: "", note: ""))
    }

    func testAMemberSeesEventsButCannotAddOrChangeThem() async {
        let (store, _, engine) = await signedIn(role: "member", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        XCTAssertEqual(store.churchEvents.count, 1)
        XCTAssertFalse(store.canEditEvents)
        XCTAssertNil(store.addGroupEvent(title: "Mine", startsAt: .now, endsAt: nil, place: "", note: ""))
        XCTAssertFalse(store.updateGroupEvent(christmas, title: "Changed", startsAt: .now, endsAt: nil, place: "", note: ""))
        store.deleteGroupEvent(christmas)
        XCTAssertEqual(store.churchEvents.map(\.title), ["Christmas Eve service"])
        XCTAssertTrue(store.outbox.isEmpty)
    }

    // MARK: Sending

    func testANewEventIsSentOnceWithItsLocalIDAsTheKeyAndTakesTheServersID() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.routes["POST \(eventsPath)"] = { _ in (200, self.eventJSON(self.christmas, note: "")) }
        SyncStub.offline = true
        let start = ISO8601DateFormatter().date(from: start)!
        let event = try XCTUnwrap(store.addGroupEvent(title: "  Christmas Eve service ", startsAt: start, endsAt: nil, place: "Main hall", note: ""))
        XCTAssertTrue(event.id.hasPrefix("local-"))
        XCTAssertLessThanOrEqual(event.id.count, 64, "the server's limit for a client id")
        XCTAssertEqual(store.churchEvents.map(\.title), ["Christmas Eve service"], "it shows at once, trimmed")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.event(event.id)], "offline, it waits")
        SyncStub.offline = false
        await engine.syncNow()
        let posts = SyncStub.log.filter { $0.key == "POST \(eventsPath)" }
        XCTAssertEqual(posts.count, 1)
        let sent = body(posts.first)
        XCTAssertEqual(sent["clientID"] as? String, event.id)
        XCTAssertEqual(sent["title"] as? String, "Christmas Eve service")
        XCTAssertNil(sent["endsAt"], "no end is left out of a new event")
        XCTAssertTrue(store.outbox.isEmpty)
        XCTAssertEqual(store.churchEvents.map(\.id), [christmas], "the server's id replaces the local one")
        XCTAssertEqual(store.churchEvent(event.id)?.id, christmas, "a page opened with the local id finds it")
    }

    func testAFirstSaveTheServerAnsweredButThePhoneNeverHeardIsSentAgainWithTheSameKey() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.routes["POST \(eventsPath)"] = { _ in (200, self.eventJSON(self.christmas)) }
        SyncStub.lostAnswers = ["POST \(eventsPath)"]
        let event = try XCTUnwrap(
            store.addGroupEvent(title: "Christmas Eve service", startsAt: .now.addingTimeInterval(86_400), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.event(event.id)], "the answer was lost, so the event is still queued")
        await engine.syncNow()
        let keys = SyncStub.log.filter { $0.key == "POST \(eventsPath)" }.map { body($0)["clientID"] as? String }
        XCTAssertEqual(keys, [event.id, event.id], "both sends carry the same key, so the server makes one event")
        XCTAssertEqual(store.churchEvents.map(\.id), [christmas])
    }

    // MARK: Refused (PLS-529 change C, the captain's answer event_refused = marked)

    func testEventDeliveryMovesOnlyThroughItsOneFunction() {
        XCTAssertEqual(EventDelivery.queued.after(.sendStarted), .sending)
        XCTAssertEqual(EventDelivery.sending.after(.accepted), .sent)
        XCTAssertEqual(EventDelivery.sending.after(.refused("No")), .refused("No"))
        XCTAssertEqual(EventDelivery.refused("No").after(.retried), .queued)
        XCTAssertEqual(EventDelivery.refused("No").after(.sendStarted), .sending, "an edit queued behind a refused save starts")
        XCTAssertEqual(EventDelivery.refused("No").after(.accepted), .sent)
        XCTAssertEqual(EventDelivery.refused("No").after(.refused("Later")), .refused("Later"))
        XCTAssertEqual(EventDelivery.sent.after(.refused("No")), .sent, "an event the church has is never marked not sent")
        XCTAssertEqual(GroupEvent(id: GroupEvent.newLocalID(), title: "A", startsAt: .now).deliveryState, .queued, "an event saved before this existed")
        XCTAssertEqual(GroupEvent(id: christmas, title: "A", startsAt: .now).deliveryState, .sent)
    }

    func testARefusedNewEventStaysMarkedAndAnEditSendsItAgain() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.routes["POST \(eventsPath)"] = { _ in (422, #"{"error":true,"reason":"Not allowed"}"#) }
        let event = try XCTUnwrap(store.addGroupEvent(title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(store.churchEvent(event.id)?.deliveryState, .refused("Not allowed"), "it stays on the Schedule, marked")
        XCTAssertEqual(store.comingGroupEvents().map(\.id), [event.id])
        XCTAssertEqual(Store(directory: dir).churchEvent(event.id)?.deliveryState, .refused("Not allowed"), "and after a relaunch")
        XCTAssertTrue(store.outbox.isEmpty)
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "POST \(eventsPath)" }.count, 1, "a refused event is not sent again by itself")

        SyncStub.routes["POST \(eventsPath)"] = { (200, self.savedJSON(self.christmas, $0)) }
        XCTAssertTrue(store.updateGroupEvent(event.id, title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "Hall", note: ""))
        XCTAssertEqual(store.churchEvent(event.id)?.deliveryState, .queued)
        await engine.syncNow()
        XCTAssertEqual(store.churchEvents.map(\.id), [christmas])
        XCTAssertEqual(store.churchEvent(christmas)?.deliveryState, .sent)
    }

    /// Regression: an edit made while a new event's first save was on its way is queued behind it. When the server refuses that first save and
    /// then takes the edit, the event is sent, not still marked Not sent; a second refusal shows the server's new words.
    func testAnEditQueuedBehindARefusedFirstSaveEndsSentOrShowsTheNewRefusal() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        let event = try XCTUnwrap(store.addGroupEvent(title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        XCTAssertEqual(store.beginSending(), .event(event.id))
        XCTAssertTrue(store.updateGroupEvent(event.id, title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "Hall", note: ""))
        store.refuseSending(because: "Not allowed")
        XCTAssertEqual(store.outbox.waiting, [.event(event.id)], "the edit still waits")
        SyncStub.routes["POST \(eventsPath)"] = { (200, self.savedJSON(self.christmas, $0)) }
        await engine.syncNow()
        XCTAssertEqual(store.churchEvents.map(\.id), [christmas])
        XCTAssertEqual(store.churchEvent(christmas)?.deliveryState, .sent, "the server took the edit: no Not sent mark")

        let second = try XCTUnwrap(store.addGroupEvent(title: "Supper", startsAt: .now.addingTimeInterval(7200), endsAt: nil, place: "", note: ""))
        XCTAssertEqual(store.beginSending(), .event(second.id))
        XCTAssertTrue(store.updateGroupEvent(second.id, title: "Supper", startsAt: .now.addingTimeInterval(7200), endsAt: nil, place: "Hall", note: ""))
        store.refuseSending(because: "Not allowed")
        SyncStub.routes["POST \(eventsPath)"] = { _ in (422, #"{"error":true,"reason":"Too many events"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.churchEvent(second.id)?.deliveryState, .refused("Too many events"), "the mark shows the latest refusal")
    }

    /// Regression: a refused event of a church that is not open stays on Home and on its Schedule when the server's list for that church
    /// is read, though no change of it waits to be sent.
    func testARefusedEventOfAParkedChurchStaysAfterItsListIsRead() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let soon = Date.now.addingTimeInterval(2 * 86_400)
        let second = GroupDTO(id: UUID(), name: "Harvest Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
        store.mutate {
            var refused = GroupEvent(id: "local-tea", title: "Tea", startsAt: soon)
            refused.move(.sendStarted)
            refused.move(.refused("Not allowed"))
            var sync = SyncState(churchID: second.id)
            sync.events = [refused]
            var group = ParkedGroup(church: second)
            group.sync = sync
            $0.parked[second.id.uuidString] = group
        }
        store.applyParkedEvents(
            [GroupEventDTO(id: UUID(), title: "Harvest supper", startsAt: soon, endsAt: nil, place: "", note: "", updatedAt: nil, deletedAt: nil)],
            to: second.id)
        XCTAssertEqual(Set(store.lineupEvents().filter { $0.group.id == second.id }.map(\.event.title)), ["Harvest supper", "Tea"])
        store.open(group: second.id)
        XCTAssertEqual(store.churchEvent("local-tea")?.deliveryState, .refused("Not allowed"), "it is still marked Not sent when the church opens")
    }

    func testDeletingARefusedEventOnlyDropsIt() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.routes["POST \(eventsPath)"] = { _ in (422, #"{"error":true,"reason":"Not allowed"}"#) }
        let event = try XCTUnwrap(store.addGroupEvent(title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        store.deleteGroupEvent(event.id)
        XCTAssertTrue(store.churchEvents.isEmpty)
        XCTAssertTrue(store.outbox.isEmpty, "the server never had it, so no delete is sent")
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.filter { $0.key.hasPrefix("DELETE") }.isEmpty)
    }

    /// The server says from now on that this person is a member of the church, and refuses what only a leader may send. The phone takes the new
    /// role when it next loads the group, so a test sets it there itself.
    private func loseTheLead() {
        SyncStub.routes["GET churches"] = { [church] _ in (200, #"[{"name":"Probe Church","id":"\#(church)","role":"member","country":"NL"}]"#) }
        SyncStub.routes["POST \(eventsPath)"] = { _ in (403, #"{"error":true,"reason":"Your role cannot do this"}"#) }
    }

    /// Intent (issue #1572): "Someone who no longer leads a group can delete a church event of theirs that the server refused and that only
    /// their phone holds."
    func testAPersonWhoNoLongerLeadsDeletesTheirRefusedEvent() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        loseTheLead()
        let event = try XCTUnwrap(store.addGroupEvent(title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(store.churchEvent(event.id)?.deliveryState, .refused("Your role cannot do this"))
        store.mutate { $0.account?.church?.role = .member }

        store.deleteGroupEvent(christmas)
        XCTAssertEqual(store.churchEvents.map(\.title), ["Tea", "Christmas Eve service"], "the church's own event is a leader's to delete")
        store.deleteGroupEvent(event.id)
        XCTAssertEqual(store.churchEvents.map(\.title), ["Christmas Eve service"])
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(sent.filter { !$0.hasPrefix("GET") }, [], "the server never had it")
        XCTAssertEqual(Store(directory: dir).churchEvents.map(\.title), ["Christmas Eve service"], "and after a relaunch")
    }

    /// The same person deletes it before the refusal comes, while the answer to its first send is lost: the save goes once more, is refused,
    /// and nothing of the event is left on the phone.
    func testAPersonWhoNoLongerLeadsDeletesAnEventWhoseAnswerWasLost() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.lostAnswers = ["POST \(eventsPath)"]
        let event = try XCTUnwrap(store.addGroupEvent(title: "Tea", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        store.mutate { $0.account?.church?.role = .member }
        loseTheLead()
        store.deleteGroupEvent(event.id)
        XCTAssertEqual(store.churchEvents.map(\.title), [])
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(sent.filter { $0.contains("/events") && !$0.hasPrefix("GET") }, ["POST \(eventsPath)"])
        XCTAssertTrue(store.outbox.isEmpty)
        XCTAssertEqual(Store(directory: dir).churchEvents.map(\.title), [])
        XCTAssertEqual(store.state.sync?.firstSaves, [:], "no copy is kept for a delete that will never go")
    }

    /// The rule for every case: a leader or church admin deletes any event of their church, and anyone deletes one the server never took,
    /// which only this phone holds. A band has no events. Adding and changing stay a leader's.
    func testWhoMayDeleteAnEventForEveryRoleGroupAndWayToTheChurch() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        let soon = Date.now.addingTimeInterval(3600)
        let ways: [(name: String, onServer: Bool, moves: [EventDelivery.Event])] = [
            ("the church has it", true, []), ("the church took it while its page was open", true, []), ("waiting", false, []),
            ("on its way", false, [.sendStarted]), ("refused", false, [.sendStarted, .refused("No")]),
            ("refused, then waiting again", false, [.sendStarted, .refused("No"), .retried]),
        ]
        var tried = 0
        for role in [ServerRole.churchAdmin, .leader, .member] {
            for kind in [GroupKind.church, .band] {
                for way in ways {
                    for answerLost in way.onServer ? [false] : [false, true] {
                        let name = "\(role), \(kind), \(way.name)\(answerLost ? ", an answer lost" : "")"
                        var event = GroupEvent(id: way.onServer ? christmas : "local-tea", title: "Tea", startsAt: soon)
                        for move in way.moves { event.move(move) }
                        store.mutate { state in
                            state.account?.church?.role = role
                            state.account?.church?.kind = kind
                            var sync = SyncState(churchID: UUID(uuidString: church)!)
                            sync.events = [event]
                            sync.renamedEvents = way.onServer ? ["local-tea": christmas] : [:]
                            if answerLost { sync.firstSave(.start(.event, key: event.id), for: event.id) }
                            state.sync = sync
                        }
                        let leads = role != .member
                        XCTAssertEqual(
                            store.updateGroupEvent(event.id, title: "Tea", startsAt: soon, endsAt: nil, place: "", note: ""), kind == .church && leads, name)
                        store.mutate { $0.sync?.events = [event] }
                        store.deleteGroupEvent(way.name.hasSuffix("open") ? "local-tea" : event.id)
                        let deleted = kind == .church && (leads || !way.onServer)
                        XCTAssertEqual(store.state.sync?.events.map(\.title), deleted ? [] : ["Tea"], name)
                        XCTAssertEqual(store.outbox.contains(.removeEvent(christmas)), way.onServer && deleted, "\(name): what the church is asked to delete")
                        tried += 1
                    }
                }
            }
        }
        XCTAssertEqual(tried, 60)
    }

    func testAnEditGoesAsAPatchAndAnEndTakenAwayGoesAsNull() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        SyncStub.routes["PATCH \(eventsPath)/\(christmas)"] = { _ in (200, self.eventJSON(self.christmas, end: nil)) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changes(events: [self.eventJSON(self.christmas, title: "Christmas Eve", at: "2036-12-24T18:00:00Z", end: nil, note: "")]))
        }
        let at = ISO8601DateFormatter().date(from: "2036-12-24T18:00:00Z")!
        XCTAssertTrue(store.updateGroupEvent(christmas, title: "Christmas Eve", startsAt: at, endsAt: nil, place: "Main hall", note: ""))
        await engine.syncNow()
        let patch = try XCTUnwrap(SyncStub.log.first { $0.key == "PATCH \(eventsPath)/\(christmas)" })
        let sent = body(patch)
        XCTAssertEqual(sent["title"] as? String, "Christmas Eve")
        XCTAssertTrue(sent.keys.contains("endsAt") && sent["endsAt"] is NSNull, "a removed end is sent as null, which the server takes as clearing it")
        XCTAssertNil(store.churchEvent(christmas)?.endsAt)
    }

    func testADeleteIsSentAndAPullBeforeItCannotBringTheEventBack() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        SyncStub.offline = true
        store.deleteGroupEvent(christmas)
        XCTAssertTrue(store.churchEvents.isEmpty)
        XCTAssertEqual(store.outbox, [.removeEvent(christmas)])
        store.applyChanges(try JSONDecoder.sync.decode(ChangesDTO.self, from: Data(changes(events: [eventJSON(christmas)]).utf8)))
        XCTAssertTrue(store.churchEvents.isEmpty, "the server's copy does not come back while the delete waits")
        SyncStub.offline = false
        SyncStub.routes["DELETE \(eventsPath)/\(christmas)"] = { _ in (204, "") }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(events: [self.eventJSON(self.christmas, title: "", deleted: true)])) }
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.contains { $0.key == "DELETE \(eventsPath)/\(christmas)" })
        XCTAssertTrue(store.outbox.isEmpty)
        XCTAssertTrue(store.churchEvents.isEmpty)
    }

    func testAnEventDeletedBeforeTheServerHeardOfItIsOnlyDropped() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        let event = try XCTUnwrap(store.addGroupEvent(title: "Oops", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        store.deleteGroupEvent(event.id)
        XCTAssertTrue(store.churchEvents.isEmpty)
        XCTAssertTrue(store.outbox.isEmpty, "nothing was ever sent, so nothing needs deleting")
    }

    /// PLS-529: a new event deleted after its first save reached the server, but before the answer came, is deleted on the server too.
    func testAnEventDeletedAfterALostFirstSaveAnswerIsDeletedOnTheServer() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        SyncStub.routes["POST \(eventsPath)"] = { _ in (200, self.eventJSON(self.christmas)) }
        SyncStub.routes["DELETE \(eventsPath)/\(christmas)"] = { _ in (204, "") }
        SyncStub.lostAnswers = ["POST \(eventsPath)"]
        let event = try XCTUnwrap(store.addGroupEvent(title: "Oops", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.event(event.id)], "the answer was lost")
        store.deleteGroupEvent(event.id)
        XCTAssertTrue(store.churchEvents.isEmpty)
        XCTAssertEqual(store.outbox, [.event(event.id), .removeEvent(event.id)], "the first save goes on so the delete can follow it")
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE \(eventsPath)/\(christmas)" }.count, 1)
        XCTAssertTrue(store.outbox.isEmpty)
        XCTAssertTrue(store.churchEvents.isEmpty)
    }

    /// The rule that keeps the change on its way and queues the delete behind it holds for events too: the answer finishes the save, not the delete.
    func testAnEventDeletedWhileItsFirstSaveIsOnItsWayKeepsBothChanges() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: []))
        await engine.syncNow()
        let event = try XCTUnwrap(store.addGroupEvent(title: "Oops", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: ""))
        XCTAssertEqual(store.beginSending(), .event(event.id))
        store.deleteGroupEvent(event.id)
        XCTAssertEqual(store.outbox.sending, .event(event.id))
        XCTAssertEqual(store.outbox.waiting, [.removeEvent(event.id)])
    }

    func testAPullDoesNotPutTheServersOlderCopyOverAnEditWaitingToBeSent() async throws {
        let (store, _, engine) = await signedIn(role: "leader", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        SyncStub.offline = true
        XCTAssertTrue(
            store.updateGroupEvent(
                christmas, title: "Christmas Eve, new time", startsAt: .now.addingTimeInterval(86_400), endsAt: nil, place: "Chapel", note: ""))
        store.applyChanges(try JSONDecoder.sync.decode(ChangesDTO.self, from: Data(changes(events: [eventJSON(christmas)]).utf8)))
        XCTAssertEqual(store.churchEvent(christmas)?.title, "Christmas Eve, new time")
        XCTAssertEqual(store.churchEvent(christmas)?.place, "Chapel")
    }

    func testEventWordsAreTrimmedAndHeldToTheServersLimits() {
        let now = Date.now
        XCTAssertFalse(Store.eventIsValid(title: "   ", startsAt: now, endsAt: nil, place: "", note: ""), "a title is 1 to 80 characters")
        XCTAssertFalse(Store.eventIsValid(title: String(repeating: "a", count: 81), startsAt: now, endsAt: nil, place: "", note: ""))
        XCTAssertTrue(
            Store.eventIsValid(
                title: String(repeating: "a", count: 80), startsAt: now, endsAt: nil, place: String(repeating: "p", count: 120),
                note: String(repeating: "n", count: 1000)))
        XCTAssertFalse(Store.eventIsValid(title: "a", startsAt: now, endsAt: nil, place: String(repeating: "p", count: 121), note: ""))
        XCTAssertFalse(Store.eventIsValid(title: "a", startsAt: now, endsAt: nil, place: "", note: String(repeating: "n", count: 1001)))
        XCTAssertFalse(
            Store.eventIsValid(title: "a", startsAt: now, endsAt: now.addingTimeInterval(-60), place: "", note: ""),
            "an event cannot end before it starts")
    }

    // MARK: Home

    func testLineupListsEveryChurchsComingEventsSoonestFirstAndLeavesOutABand() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let churchID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
        let bandID = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
        let soon = Date.now.addingTimeInterval(2 * 86_400)
        let later = Date.now.addingTimeInterval(9 * 86_400)
        XCTAssertTrue(store.lineupEvents().isEmpty)
        store.mutate {
            $0.sync?.events = [
                GroupEvent(id: "e-later", title: "Lunch", startsAt: later),
                GroupEvent(id: "e-past", title: "Old", startsAt: .now.addingTimeInterval(-86_400 * 3)),
            ]
            var bandSync = SyncState(churchID: bandID)
            bandSync.events = [GroupEvent(id: "e-band", title: "Never shown", startsAt: soon)]
            $0.parked[bandID.uuidString]?.sync = bandSync
        }
        XCTAssertEqual(store.lineupEvents().map(\.event.title), ["Lunch"], "a past event and a band's are not listed")
        XCTAssertEqual(store.lineupEvents().first?.group.id, churchID)
        // A second church, parked: its events come from sync's read of that church.
        let second = GroupDTO(id: UUID(), name: "Harvest Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
        store.mutate { $0.parked[second.id.uuidString] = ParkedGroup(church: second) }
        store.applyParkedEvents(
            [GroupEventDTO(id: UUID(), title: "Harvest supper", startsAt: soon, endsAt: nil, place: "", note: "", updatedAt: nil, deletedAt: nil)],
            to: second.id)
        XCTAssertEqual(store.lineupEvents().map(\.event.title), ["Harvest supper", "Lunch"])
        XCTAssertEqual(LineupItem.merged(dates: [], events: store.lineupEvents()).count, 2)
    }

    /// Regression: a parked church's event that Home lists is the one its page finds once the church opens, and a pull for the parked
    /// church keeps what its leader added, changed or deleted there and has not sent yet.
    func testAParkedChurchsEventsAreTheOnesItsEventPageFindsAndKeepItsUnsentChanges() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let soon = Date.now.addingTimeInterval(2 * 86_400)
        let second = GroupDTO(id: UUID(), name: "Harvest Church", country: "NL", ccliLicenceNumber: nil, role: .leader, kind: .church)
        let edited = UUID()
        let removed = UUID()
        let supper = UUID()
        store.mutate {
            var sync = SyncState(churchID: second.id)
            sync.events = [
                GroupEvent(id: "local-picnic", title: "Picnic", startsAt: soon),
                GroupEvent(id: edited.uuidString, title: "Prayer night (new time)", startsAt: soon),
            ]
            for op in [OutboxOp.event("local-picnic"), .event(edited.uuidString), .removeEvent(removed.uuidString)] { sync.move(.enqueue(op)) }
            var group = ParkedGroup(church: second)
            group.sync = sync
            $0.parked[second.id.uuidString] = group
        }
        func dto(_ id: UUID, _ title: String, deleted: Bool = false) -> GroupEventDTO {
            GroupEventDTO(id: id, title: title, startsAt: soon, endsAt: nil, place: "", note: "", updatedAt: nil, deletedAt: deleted ? .now : nil)
        }
        store.applyParkedEvents(
            [dto(supper, "Harvest supper"), dto(edited, "Prayer night"), dto(removed, "Choir practice"), dto(UUID(), "Cancelled", deleted: true)], to: second.id
        )
        let parked = Set(store.lineupEvents().filter { $0.group.id == second.id }.map(\.event.title))
        XCTAssertEqual(
            parked, ["Harvest supper", "Prayer night (new time)", "Picnic"], "unsent changes stay; a delete waiting to be sent and a deleted event stay out")
        XCTAssertEqual(Set(store.calendarGroups.first { $0.church == "Harvest Church" }?.events.map(\.title) ?? []), parked)
        store.open(group: second.id)
        XCTAssertEqual(store.churchEvent(supper.uuidString)?.title, "Harvest supper", "the event Home listed opens, not \"This event was removed\"")
        XCTAssertEqual(store.churchEvent("local-picnic")?.title, "Picnic")
        XCTAssertEqual(store.outbox, [.event("local-picnic"), .event(edited.uuidString), .removeEvent(removed.uuidString)])
    }

    // MARK: Calendar

    private final class RecordingCalendar: CalendarWriting {
        var hasAccess = true
        var events: [String: CalendarEntry] = [:]
        func requestAccess() async -> Bool { true }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
            let key = id ?? "ek-\(events.count)"
            events[key] = entry
            return key
        }
        func remove(_ id: String) { events[id] = nil }
    }

    func testGroupEventsGoToTheCalendarWith90MinutesWhenNoEndIsSetAndLeaveWhenDeleted() async {
        let now = GroupDate.sunday(year: 2026, month: 10, day: 30)
        let plan = CalendarPlan.entries(
            events: [
                GroupEvent(
                    id: "a", title: "Christmas Eve service", startsAt: now.addingTimeInterval(86_400), endsAt: now.addingTimeInterval(86_400 + 3600),
                    place: "Main hall"),
                GroupEvent(id: "b", title: "Lunch", startsAt: now.addingTimeInterval(2 * 86_400)),
                GroupEvent(id: "c", title: "Over", startsAt: now.addingTimeInterval(-7200), endsAt: now.addingTimeInterval(-3600)),
            ], church: "New Life Church", now: now)
        XCTAssertEqual(Set(plan.keys), ["event-a", "event-b"], "an event that has ended is not written")
        XCTAssertEqual(plan["event-a"]?.title, "Christmas Eve service · New Life Church")
        XCTAssertEqual(plan["event-a"]?.place, "Main hall")
        XCTAssertEqual(plan["event-b"]?.end, now.addingTimeInterval(2 * 86_400 + 90 * 60))
        XCTAssertNil(plan["event-b"]?.place)

        let writer = RecordingCalendar()
        let defaults = UserDefaults(suiteName: "pl-church-events-\(UUID().uuidString)")!
        let calendar = CalendarSync(writer: writer, defaults: defaults)
        await calendar.turnOn()
        let event = GroupEvent(id: "a", title: "Christmas Eve service", startsAt: now.addingTimeInterval(86_400))
        calendar.refresh(groups: [CalendarGroup(services: [], team: "Sunday band", events: [event], church: "New Life Church")], me: "Anna", now: now)
        XCTAssertEqual(writer.events.values.map(\.title), ["Christmas Eve service · New Life Church"])
        calendar.refresh(groups: [CalendarGroup(services: [], team: "Sunday band", events: [], church: "New Life Church")], me: "Anna", now: now)
        XCTAssertTrue(writer.events.isEmpty, "a deleted event leaves the calendar")
    }

    func testTheStoresCalendarGroupsCarryTheChurchsEventsAndNeverABands() async {
        let (store, _, engine) = await signedIn(role: "member", changes: changes(events: [eventJSON(christmas)]))
        await engine.syncNow()
        XCTAssertEqual(store.calendarGroups.first?.events.map(\.title), ["Christmas Eve service"])
        XCTAssertEqual(store.calendarGroups.first?.church, "Probe Church")
    }

    // MARK: Push

    func testATappedEventPushOpensTheEventInItsChurchAndIsMutedWithAnnouncements() {
        let payload: [AnyHashable: Any] = [
            "kind": "event", "churchID": church.lowercased(), "eventID": christmas.lowercased(), "aps": ["alert": "New event in Probe Church"],
        ]
        let destination = PushDestination(userInfo: payload)
        XCTAssertEqual(destination, .event(christmas, church: UUID(uuidString: church)))
        XCTAssertEqual(destination.page, .event(christmas))
        XCTAssertEqual(destination.section, .lineup)
        XCTAssertEqual(destination.church, UUID(uuidString: church))
        XCTAssertEqual(NotificationKind.of(userInfo: payload), .announcement)
        let settings = NotificationSettings(defaults: UserDefaults(suiteName: "pl-event-push-\(UUID().uuidString)")!)
        XCTAssertTrue(settings.allows(userInfo: payload))
        settings.setMuted(.announcement, true)
        XCTAssertFalse(settings.allows(userInfo: payload), "the Announcements switch silences it, as the server does")
        XCTAssertEqual(PushDestination(userInfo: ["kind": "event"]), .section(.lineup), "an event push with no event opens Home")
    }

    // MARK: Calendar link

    func testTheCalendarLinkIsReadMadeAndTurnedOffThroughTheChurchsRoutes() async {
        let (_, account, _) = await signedIn(role: "church_admin", changes: changes(events: []))
        let path = "churches/\(church)/calendar-link"
        SyncStub.routes["GET \(path)"] = { _ in (404, #"{"error":true,"reason":"Not found"}"#) }
        var answer = await account.readCalendarLink()
        XCTAssertEqual(answer, .absent)
        SyncStub.routes["POST \(path)"] = { _ in (200, #"{"path":"\/calendar\/abc123.ics","token":"abc123","createdAt":"2026-11-17T10:00:00Z"}"#) }
        answer = await account.makeCalendarLink()
        XCTAssertEqual(answer, .link(URL(string: "https://pe.test/calendar/abc123.ics")!), "from the server's own root")
        SyncStub.routes["DELETE \(path)"] = { _ in (204, "") }
        let off = await account.turnOffCalendarLink()
        XCTAssertTrue(off)
        SyncStub.offline = true
        answer = await account.readCalendarLink()
        XCTAssertEqual(answer, .unreachable)
    }
}

extension JSONDecoder {
    fileprivate static var sync: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
