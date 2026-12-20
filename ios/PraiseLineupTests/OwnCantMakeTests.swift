import XCTest

@testable import PraiseLineup

/// Intent (PLS-492 change 23, server field `cantMake` from PLS-545): a person's own can't make it answer comes with each date, so a
/// second phone or a reinstall shows it; and a leader reads the answers on a date whose edit waits, not only a published one.
final class OwnCantMakeTests: SyncTestCase {
    private func changes(cantMake: Bool?, published: Bool = true) -> String {
        let field = cantMake.map { #""cantMake":\#($0),"# } ?? ""
        let extra = published ? "" : #""firstPublishedAt":"2026-10-30T10:56:00Z","#
        let date = sundayJSON(published: published).replacingOccurrences(
            of: #""scriptNote":"Pray first","#, with: #""scriptNote":"Pray first",\#(field)\#(extra)"#)
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(date)],"readyMarks":[],"songs":[\#(songJSON)]}"#
    }

    func testAFreshInstallShowsTheAnswerTheServerHolds() async {
        let (store, _, engine) = await signedIn(role: "member", changes: changes(cantMake: true))
        await engine.syncNow()
        XCTAssertTrue(store.cantMake(store.services.first { $0.id == sunday }!), "the answer given on another phone shows here")

        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(cantMake: false)) }
        await engine.syncNow()
        XCTAssertFalse(store.cantMake(store.services.first { $0.id == sunday }!), "taken back or cleared when the date moved")
    }

    func testAnAnswerWaitingToBeSentWinsAndAServerWithNoFieldChangesNothing() async throws {
        let (store, _, engine) = await signedIn(role: "member", changes: changes(cantMake: nil))
        await engine.syncNow()
        let service = store.services.first { $0.id == sunday }!
        XCTAssertFalse(store.cantMake(service), "a server that sends no field leaves the mark as it was")
        store.setCantMake(true, for: service)
        XCTAssertEqual(store.outbox, [.cantMake(sunday)])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let older = try decoder.decode(ChangesDTO.self, from: Data(changes(cantMake: false).utf8))
        store.mutate { $0.applyChanges(older) }
        XCTAssertTrue(store.cantMake(service), "the unsent answer is not undone by the server's older word")
        let none = try decoder.decode(ChangesDTO.self, from: Data(changes(cantMake: nil).utf8))
        store.mutate { $0.applyChanges(none) }
        XCTAssertTrue(store.cantMake(service))
    }

    func testALeaderReadsAnswersOnADateWhoseEditWaits() async {
        let (leader, _, engine) = await signedIn(role: "leader", changes: changes(cantMake: nil, published: false))
        SyncStub.routes["GET churches/\(church)/sundays/\(sunday)/unavailable"] = { _ in
            (200, #"[{"createdAt":"2026-10-30T11:00:00Z","userID":"\#(self.other)"}]"#)
        }
        await engine.syncNow()
        let service = leader.services.first { $0.id == sunday }!
        XCTAssertEqual(service.lineup, .editWaiting)
        XCTAssertEqual(leader.unavailable(service), [key(other)], "Daniel, by his account")
        XCTAssertEqual(leader.rota(for: service).cantMakeWithPart, [key(other)], "he holds Keys, so the badge counts him")
    }
}
