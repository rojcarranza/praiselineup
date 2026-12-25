import XCTest

@testable import Domain
@testable import PraiseLineup

/// A date's identity across sync (PLS-400): a page opened before a date's first save was answered keeps the local id the server then
/// replaced. Intent: a Save from such a page must reach the date, and a date that is gone must read as gone, not as This Sunday.
@MainActor
final class DateIdentityTests: SyncTestCase {
    private let empty = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#

    /// A signed-in phone that has pulled an empty group, with one date planned here and then renamed to the server's id.
    private func renamedDate() async -> (store: Store, local: String) {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        SyncStub.offline = true
        let local = store.planDate(kind: .gig, date: Date.now.addingTimeInterval(86_400 * 3), place: "Hall", sets: [], assignments: [:]).id
        XCTAssertFalse(SavedState.isServerID(local))
        store.renameService(local, to: sunday)
        return (store, local)
    }

    func testAssignFromASheetOpenedBeforeTheServerIDKeepsEveryPick() async {
        let (store, local) = await renamedDate()
        let picks: [String: PersonKey] = ["Keys": key(other), "Leader": key(me)]
        store.assign(picks, to: local)
        XCTAssertEqual(store.service(sunday)?.assignments, picks, "the old id finds the date the server renamed")
        XCTAssertTrue(store.outbox.contains(.roles(sunday)), "the roles are queued under the id the date goes by now")
        XCTAssertFalse(store.outbox.contains(.roles(local)))
    }

    func testUpdateDateFromAPageOpenedBeforeTheServerIDSavesTheDate() async {
        let (store, local) = await renamedDate()
        store.updateDate(local, kind: .rehearsal, date: store.service(sunday)!.date, place: "Studio", sets: [])
        XCTAssertEqual(store.service(sunday)?.place, "Studio")
        XCTAssertEqual(store.service(sunday)?.kind, .rehearsal)
        XCTAssertTrue(store.outbox.contains(.sunday(sunday)))
    }

    func testChangeDateOnADateThatIsGoneChangesNothing() async {
        let (store, local) = await renamedDate()
        store.removeService(local)
        XCTAssertFalse(store.changeDate(local) { $0.place = "Nowhere" })
        store.assign(["Keys": key(other)], to: local)
        XCTAssertNil(store.service(sunday))
        XCTAssertFalse(store.outbox.contains(.roles(sunday)), "nothing is queued for a removed date")
    }

    func testARemovedDateReadsAsGoneAndADateNotPulledYetAsArriving() async {
        let (store, local) = await renamedDate()
        if case .here = store.lookup(local) {} else { XCTFail("the date is here under its old id") }
        store.removeService(local)
        XCTAssertEqual(store.lookup(local), .gone, "the old id follows the date to its removal")
        XCTAssertEqual(store.lookup(sunday), .gone)
        XCTAssertEqual(store.lookup("s-no-such-date"), .gone, "a local date that is not on the schedule is gone")
        XCTAssertEqual(store.lookup(other), .arriving, "a push can name a date another leader added before this phone pulls it")
    }

    func testADateTheServerDeletedReadsAsGone() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertNotNil(store.service(sunday))
        let deleted = changesJSON().replacingOccurrences(of: #""id":"\#(sunday)","#, with: #""id":"\#(sunday)","deletedAt":"2026-10-30T11:00:00Z","#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, deleted) }
        await engine.syncNow()
        XCTAssertEqual(store.lookup(sunday), .gone)
    }

    func testAPassedDateReadsAsEnded() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        var state = store.state
        let past = GroupDate(id: sunday, date: Date.now.addingTimeInterval(-86_400 * 9))
        state.services = [past]
        XCTAssertEqual(state.lookup(sunday), .ended(past))
    }

    func testChangingADateKeepsAPassedDateAndItStillReadsEnded() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let past = GroupDate(id: other, date: Date.now.addingTimeInterval(-86_400 * 9))
        store.mutate { $0.services = ($0.services ?? []) + [past] }
        store.assign(["Keys": key(other)], to: sunday)
        XCTAssertEqual(store.lookup(other), .ended(past), "editing another date must not prune a date that has passed")
    }

    func testSavingASetlistKeepsAPassedDate() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let past = GroupDate(id: other, date: Date.now.addingTimeInterval(-86_400 * 9))
        store.mutate { $0.services = ($0.services ?? []) + [past] }
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: sunday)
        XCTAssertEqual(store.lookup(other), .ended(past), "a setlist save must not prune a date that has passed")
    }

    func testAssigningTheEmptyDateAGroupWithNoDateShowsStillSaves() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        let shown = store.nextDate
        store.assign(["Keys": key(other)], to: shown.id)
        XCTAssertEqual(store.service(shown.id)?.assignments, ["Keys": key(other)], "the empty date is created by its first save")
        XCTAssertTrue(store.outbox.contains(.roles(shown.id)))
    }

    // MARK: Dates fixes (change 20)

    private final class CountingCalendar: CalendarWriting {
        var hasAccess = true
        var events: [String: CalendarEntry] = [:]
        var saves = 0, removes = 0
        func requestAccess() async -> Bool { true }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
            saves += 1
            let key = id ?? "ek-\(events.count)"
            events[key] = entry
            return key
        }
        func remove(_ id: String) {
            removes += 1
            events[id] = nil
        }
    }

    /// Intent (PLS-535 Dates fixes): a Calendar event written under a date's local id is the same event under the server's id, so the alerts and
    /// notes the person added in Calendar stay. Today the next refresh removes it and writes a new one.
    func testACalendarEventKeepsItsEventWhenTheServerGivesTheDateItsID() async {
        let now = GroupDate.sunday(year: 2026, month: 10, day: 30)
        let date = now.addingTimeInterval(86_400 * 3)
        let writer = CountingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: UserDefaults(suiteName: "pl-dates-fixes-\(UUID().uuidString)")!)
        await calendar.turnOn()
        let local = "s-1"
        calendar.refresh(
            groups: [CalendarGroup(services: [GroupDate(id: local, date: date, assignments: ["Keys": "Anna"])], team: "Band")], me: "Anna", now: now)
        XCTAssertEqual(writer.events.count, 1)
        let kept = Set(writer.events.keys)

        let renamed = CalendarGroup(services: [GroupDate(id: sunday, date: date, assignments: ["Keys": "Anna"])], team: "Band", renamedKeys: [local: sunday])
        calendar.refresh(groups: [renamed], me: "Anna", now: now)
        XCTAssertEqual(Set(writer.events.keys), kept, "the same Calendar event")
        XCTAssertEqual(writer.removes, 0)
        XCTAssertEqual(writer.saves, 1, "nothing is written again")
    }

    func testACalendarEventForAGroupEventKeepsItsEventWhenTheServerGivesItsID() async {
        let now = GroupDate.sunday(year: 2026, month: 10, day: 30)
        let writer = CountingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: UserDefaults(suiteName: "pl-dates-fixes-\(UUID().uuidString)")!)
        await calendar.turnOn()
        let start = now.addingTimeInterval(86_400)
        calendar.refresh(
            groups: [CalendarGroup(services: [], team: "Band", events: [GroupEvent(id: "local-1", title: "Lunch", startsAt: start)], church: "Church")],
            me: "Anna", now: now)
        let kept = Set(writer.events.keys)
        let keys = CalendarGroup.keys(services: nil, events: ["local-1": other])
        calendar.refresh(
            groups: [
                CalendarGroup(
                    services: [], team: "Band", events: [GroupEvent(id: other, title: "Lunch", startsAt: start)], church: "Church", renamedKeys: keys)
            ], me: "Anna", now: now)
        XCTAssertEqual(Set(writer.events.keys), kept)
        XCTAssertEqual(writer.removes, 0)
        XCTAssertEqual(writer.saves, 1)
    }

    /// The store hands Calendar the renames of the open group, in the keys Calendar writes under.
    func testTheStoresCalendarGroupsCarryTheRenames() async {
        let (store, local) = await renamedDate()
        XCTAssertEqual(store.calendarGroups.first?.renamedKeys[local], sunday)
    }

    /// A stage set started on a date planned offline keeps its lineup and set labels when the server answers the date's first save.
    func testAStageSetStartedOnADatePlannedOfflineFollowsTheDatesNewID() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        SyncStub.offline = true
        let sets = [GigSet(name: "One", minutes: 20), GigSet(name: "Two", minutes: 20)]
        let local = store.planDate(kind: .gig, date: Date.now.addingTimeInterval(86_400 * 3), place: "Hall", sets: sets, assignments: [:]).id
        let song = "g-1"
        XCTAssertTrue(
            store.add(
                Song(id: song, title: "Grace", artist: "Us", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La [C]la\n{end_of_verse}")
            ))
        store.saveLineup(Lineup(entries: [LineupEntry(songID: song), LineupEntry(songID: song, set: 1)]), for: local)
        XCTAssertEqual(store.stageSets(on: local).count, 2)
        store.renameService(local, to: sunday)
        XCTAssertEqual(store.stageSongs(on: local).map(\.id), [song, song], "the old id still finds the setlist")
        XCTAssertEqual(store.stageSets(on: local).count, 2, "and its set labels")
    }

    /// A date opened before its first save was answered keeps its Schedule card open under the server's id.
    func testAnOpenScheduleCardFollowsTheDateToTheServersID() async {
        let (store, local) = await renamedDate()
        XCTAssertEqual(store.currentServiceIDs([local, "s-other"]), [sunday, "s-other"])
    }

    func testALoadingPageGivesTheSyncLinesReason() {
        XCTAssertNil(PendingPageCard.reason(for: .idle))
        XCTAssertNotNil(PendingPageCard.reason(for: .offline))
        XCTAssertTrue(PendingPageCard.reason(for: .failed("The server is busy."))?.contains("The server is busy.") == true)
        XCTAssertNotNil(PendingPageCard.reason(for: .updateRequired(nil)))
    }

    // MARK: Church event lookup

    func testAnEventPageKnowsHereArrivingRenamedAndGone() async {
        let (store, _, engine) = await signedIn(role: "leader", changes: empty)
        await engine.syncNow()
        XCTAssertEqual(store.eventLookup(other), .arriving, "a New event notice can name an event this phone has not pulled")
        let event = store.addGroupEvent(title: "Lunch", startsAt: .now.addingTimeInterval(3600), endsAt: nil, place: "", note: "")!
        if case .here = store.eventLookup(event.id) {} else { XCTFail("a local event is here") }
        XCTAssertEqual(store.eventLookup("local-nothing"), .gone, "a local event this phone does not hold is gone")
        store.applyEventSaved(
            GroupEventDTO(
                id: UUID(uuidString: other)!, title: "Lunch", startsAt: event.startsAt, endsAt: nil, place: "", note: "", updatedAt: nil, deletedAt: nil),
            replacing: event.id)
        if case .here(let found) = store.eventLookup(event.id) { XCTAssertEqual(found.id, other) } else { XCTFail("the old id follows the event") }
        store.deleteGroupEvent(other)
        XCTAssertEqual(store.eventLookup(other), .gone)
        XCTAssertEqual(store.eventLookup(event.id), .gone)
    }
}
