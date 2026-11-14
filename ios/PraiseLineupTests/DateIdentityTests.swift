import XCTest
@testable import PraiseLineup

/// A date's identity across sync (PLS-400): a page opened before a date's first save was answered keeps the local id the server then
/// replaced. Intent: a Save from such a page must reach the date, and a date that is gone must read as gone, not as This Sunday.
@MainActor
final class DateIdentityTests: SyncTestCase {
    private let empty = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#

    /// A signed-in phone that has pulled an empty group, with one date planned here and then renamed to the server's id.
    private func renamedDate() async -> (store: ChurchStore, local: String) {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        SyncStub.offline = true
        let local = store.planDate(kind: .gig, date: Date.now.addingTimeInterval(86_400 * 3), place: "Hall", loadIn: nil, sets: [], assignments: [:]).id
        XCTAssertFalse(ChurchState.isServerID(local))
        store.renameService(local, to: sunday)
        return (store, local)
    }

    func testAssignFromASheetOpenedBeforeTheServerIDKeepsEveryPick() async {
        let (store, local) = await renamedDate()
        let picks = ["Keys": "Daniel Bakker", "Leader": "Anna Probe"]
        store.assign(picks, to: local)
        XCTAssertEqual(store.service(sunday)?.assignments, picks, "the old id finds the date the server renamed")
        XCTAssertTrue(store.outbox.contains(.roles(sunday)), "the roles are queued under the id the date goes by now")
        XCTAssertFalse(store.outbox.contains(.roles(local)))
    }

    func testUpdateDateFromAPageOpenedBeforeTheServerIDSavesTheDate() async {
        let (store, local) = await renamedDate()
        store.updateDate(local, kind: .rehearsal, date: store.service(sunday)!.date, place: "Studio", loadIn: nil, sets: [])
        XCTAssertEqual(store.service(sunday)?.place, "Studio")
        XCTAssertEqual(store.service(sunday)?.kind, .rehearsal)
        XCTAssertTrue(store.outbox.contains(.sunday(sunday)))
    }

    func testChangeDateOnADateThatIsGoneChangesNothing() async {
        let (store, local) = await renamedDate()
        store.removeService(local)
        XCTAssertFalse(store.changeDate(local) { $0.place = "Nowhere" })
        store.assign(["Keys": "Daniel Bakker"], to: local)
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
        let past = Service(id: sunday, date: Date.now.addingTimeInterval(-86_400 * 9))
        state.services = [past]
        XCTAssertEqual(state.lookup(sunday), .ended(past))
    }

    func testChangingADateKeepsAPassedDateAndItStillReadsEnded() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let past = Service(id: other, date: Date.now.addingTimeInterval(-86_400 * 9))
        store.mutate { $0.services = ($0.services ?? []) + [past] }
        store.assign(["Keys": "Daniel Bakker"], to: sunday)
        XCTAssertEqual(store.lookup(other), .ended(past), "editing another date must not prune a date that has passed")
    }

    func testSavingASetlistKeepsAPassedDate() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let past = Service(id: other, date: Date.now.addingTimeInterval(-86_400 * 9))
        store.mutate { $0.services = ($0.services ?? []) + [past] }
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: sunday)
        XCTAssertEqual(store.lookup(other), .ended(past), "a setlist save must not prune a date that has passed")
    }

    func testAssigningTheEmptyDateAGroupWithNoDateShowsStillSaves() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        let shown = store.thisSunday
        store.assign(["Keys": "Daniel Bakker"], to: shown.id)
        XCTAssertEqual(store.service(shown.id)?.assignments, ["Keys": "Daniel Bakker"], "the empty date is created by its first save")
        XCTAssertTrue(store.outbox.contains(.roles(shown.id)))
    }
}
