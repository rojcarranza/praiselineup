import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 change 11, the captain's answer `blocked` = `kept-may-leave`): a group the owner blocked stays on the phone with its rows and
/// its unsent changes, says it is blocked, sends nothing, and may be left. The app tells a block from another 403 by the refusal's `code`
/// (backend PR 152), and reads the group's `blocked` flag from the list (backend PR 156), never the status number or the words.
@MainActor
final class BlockedGroupTests: SyncTestCase {
    private let readyRoute = { (t: BlockedGroupTests) in "PUT churches/\(t.church)/sundays/\(t.sunday)/songs/\(t.lineupSong)/ready" }
    private let blockedAnswer: (Data) -> (Int, String) = { _ in (403, #"{"error":true,"reason":"church blocked","code":"groupBlocked"}"#) }

    private func listed(blocked: Bool, role: String = "member") -> (Data) -> (Int, String) {
        { [church] _ in (200, #"[{"name":"Probe Church","id":"\#(church)","role":"\#(role)","country":"NL","blocked":\#(blocked)}]"#) }
    }

    func testTheBlockedMarkMovesOnlyOnTheListOrARefusal() {
        XCTAssertTrue(GroupBlock.after(false, .refused))
        XCTAssertTrue(GroupBlock.after(true, .refused))
        XCTAssertTrue(GroupBlock.after(false, .listed(blocked: true)))
        XCTAssertFalse(GroupBlock.after(true, .listed(blocked: false)), "only the server's list lifts a block")
    }

    func testAGroupFromAnOlderServerIsNotBlocked() throws {
        let old = #"{"name":"A","id":"\#(church)","role":"member","country":"NL"}"#
        XCTAssertFalse(try JSONDecoder().decode(GroupDTO.self, from: Data(old.utf8)).blocked)
        let new = #"{"name":"A","id":"\#(church)","role":"member","country":"NL","blocked":true}"#
        XCTAssertTrue(try JSONDecoder().decode(GroupDTO.self, from: Data(new.utf8)).blocked)
    }

    func testARefusalIsToldByItsCodeNotItsWords() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        SyncStub.routes[readyRoute(self)] = { _ in (403, #"{"error":true,"reason":"church blocked","code":"notAllowed"}"#) }
        store.setReady(true, for: song)
        await engine.syncNow()
        XCTAssertFalse(store.openGroupBlocked, "blocked words under another code are an ordinary refusal")
        XCTAssertEqual(store.outbox, [], "an ordinary refusal drops the change, as before")
        XCTAssertNotNil(store.lastRefusal)
    }

    func testABlockedGroupHoldsItsUnsentChangesAndSendsNothingUntilTheListSaysItIsOpen() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        SyncStub.routes[readyRoute(self)] = blockedAnswer
        store.setReady(true, for: song)
        await engine.syncNow()
        XCTAssertTrue(store.openGroupBlocked)
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "the unsent change is held, not dropped")
        XCTAssertNil(store.lastRefusal)
        XCTAssertEqual(engine.status.outcome, .idle)

        SyncStub.routes["GET churches"] = listed(blocked: true)
        let held = await requests { await engine.syncNow() }
        XCTAssertEqual(held, ["GET churches", "GET me/away"], "while the list still says blocked, a round asks for nothing of the group")
        XCTAssertEqual(store.outbox, [.ready(sunday, song)])

        SyncStub.routes["GET churches"] = listed(blocked: false)
        SyncStub.routes[readyRoute(self)] = { _ in (204, "") }
        await engine.syncNow()
        XCTAssertFalse(store.openGroupBlocked)
        XCTAssertEqual(store.outbox, [], "once the owner unblocks it, the held change goes up")
    }

    /// Intent: a round that meets the block and then loses the connection ends as any other does, so Settings never calls the person's own
    /// change synced while it still waits.
    func testARoundThatMeetsTheBlockStillSaysThatItLostTheConnection() async {
        let (store, _, engine) = await signedIn(role: "member")
        SyncStub.routes["GET me/away"] = { _ in (200, "[]") }
        await engine.syncNow()
        SyncStub.routes[readyRoute(self)] = blockedAnswer
        SyncStub.lostAnswers = ["GET me/away"]
        store.setReady(true, for: song)
        store.addAway(AwayRange(startsOn: "2036-12-20", endsOn: "2036-12-27"))
        await engine.syncLight()
        XCTAssertTrue(store.openGroupBlocked)
        XCTAssertTrue(store.awayUnsent)
        XCTAssertEqual(engine.status.outcome, .offline)
    }

    /// Intent: "the owner blocks the group while a can't-make-it notice waits: the phone keeps the mark, and the leaders get the notice
    /// once the block ends"; the same for one taken back, and for a group that is not open.
    func testACantMakeItNoticeWaitsForTheEndOfABlock() async throws {
        let path = "churches/\(church)/sundays/\(sunday)/unavailable"
        for (says, isOpen) in [(true, true), (true, false), (false, true), (false, false)] {
            let order = "\(says ? "can't make it" : "can make it after all"), the group \(isOpen ? "open" : "closed")"
            stubChurch(role: "member")
            for method in ["PUT", "DELETE"] { SyncStub.routes["\(method) \(path)"] = { _ in (204, "") } }
            let (store, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
            await engine.syncNow()
            let date = try XCTUnwrap(store.services.first { $0.id == sunday })
            if !says {
                store.setCantMake(true, for: date)
                await engine.syncNow()
            }
            for method in ["PUT", "DELETE"] { SyncStub.routes["\(method) \(path)"] = blockedAnswer }
            store.setCantMake(says, for: date)
            if !isOpen { try await openABand(store, account) }
            await engine.syncNow()
            let group = try XCTUnwrap(UUID(uuidString: church))
            XCTAssertEqual(store.inGroup(group) { $0.state.cantMake(self.sunday) }, says, "\(order): the mark stays")
            XCTAssertEqual(store.inGroup(group) { $0.outbox }, [.cantMake(sunday)], "\(order): and the notice waits")

            nonisolated(unsafe) var taken: [String] = []
            for method in ["PUT", "DELETE"] {
                SyncStub.routes["\(method) \(path)"] = { _ in
                    taken.append(method)
                    return (204, "")
                }
            }
            await engine.syncNow()
            await engine.syncNow()
            XCTAssertEqual(taken, [says ? "PUT" : "DELETE"], "\(order): the leaders get it once the block ends")
            XCTAssertEqual(store.inGroup(group) { $0.state.cantMake(self.sunday) }, says, "\(order): and the mark still stands")
        }
    }

    /// Intent: a leader who leaves stage mode while the owner blocks the group still ends the set for the team, once the block ends.
    func testTheEndOfALiveSetWaitsForTheEndOfABlock() async {
        let route = "DELETE churches/\(church)/sundays/\(sunday)/live"
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes[route] = blockedAnswer
        store.enqueue(.liveEnd(sunday, run: "evening"))
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.liveEnd(sunday, run: "evening")], "the end waits")

        SyncStub.routes[route] = { _ in (204, "") }
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(sent.filter { $0 == route }.count, 1, "the set ends once the block does")
        XCTAssertEqual(store.outbox, [])
    }

    func testAGroupTheListSaysIsBlockedKeepsItsRowsAtLaunch() async {
        stubChurch(role: "member")
        SyncStub.routes["GET churches"] = listed(blocked: true)
        for path in ["members", "teams", "changes", "invites"] { SyncStub.routes["GET churches/\(church)/\(path)"] = blockedAnswer }
        let (store, _, _) = await device(at: dir)
        XCTAssertTrue(store.openGroupBlocked)
        XCTAssertEqual(store.account?.church?.id.uuidString, church, "the group is kept, not dropped")
    }

    func testAMemberMayLeaveABlockedGroup() async {
        stubChurch(role: "member")
        SyncStub.routes["GET churches"] = listed(blocked: true)
        for path in ["members", "teams", "changes", "invites"] { SyncStub.routes["GET churches/\(church)/\(path)"] = blockedAnswer }
        SyncStub.routes["POST churches/\(church)/leave"] = { _ in (204, "") }
        let (store, account, _) = await device(at: dir)
        let left = await account.leaveChurch()
        XCTAssertTrue(left)
        XCTAssertNil(store.account?.church)
    }

    func testWhileBlockedTheListStillTellsASignedOutSessionAndAnUpdateRequired() async {
        let (store, account, engine) = await signedIn(role: "member")
        await engine.syncNow()
        SyncStub.routes[readyRoute(self)] = blockedAnswer
        store.setReady(true, for: song)
        await engine.syncNow()
        XCTAssertTrue(store.openGroupBlocked)

        SyncStub.routes["GET churches"] = { _ in (426, #"{"reason":"Update the app.","minimumAppVersion":"9.0"}"#) }
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .updateRequired("9.0"), "a blocked phone still asks for an update")

        SyncStub.routes["GET churches"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn, "a session ended elsewhere still signs a blocked phone out")
    }

    func testAnAdminOnAPhoneThatNeverHeldTheBlockedGroupsMembersMayLeave() async {
        stubChurch(role: "church_admin")
        SyncStub.routes["GET churches"] = listed(blocked: true, role: "church_admin")
        for path in ["members", "teams", "changes", "invites"] { SyncStub.routes["GET churches/\(church)/\(path)"] = blockedAnswer }
        let (store, _, _) = await device(at: dir)
        XCTAssertEqual(store.account?.members, [])
        XCTAssertEqual(LeaveRule.of(store.account), .leave, "with no member list to read, the server's leave answer decides")
    }
}
