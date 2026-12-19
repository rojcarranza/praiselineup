// two members of a group who share a name told apart by account in a date's parts and what is sent for them, You on
// the schedule and Members, a post's author and Block, a store an earlier build saved by names moved to accounts,
// reading its dates again where a name was shared, and an erased store never moved (`SameNameTests`)

import XCTest

@testable import PraiseLineup

/// Intent (PLS-587): two members of one group who share a name, such as two people the server named "Member" because their sign-in
/// carried none, stay two people on this phone: a leader's save sends each one's own account for their part, the person is marked on
/// their own parts only, blocking one hides only that one's posts and blocks only that account, and each sees only their own posts as theirs.
/// A phone updated from a build that held people by name moves each name to the member it names, and reads again what a shared name hid.
/// The server is replaced by canned answers in the shapes of the live one (`SyncTestCase`).
@MainActor
final class SameNameTests: SyncTestCase {
    /// Me and Daniel, both named Member by the server; Daniel plays keys on the date and I play drums; each has a post on the feed.
    private func twoMembers() async -> (ChurchStore, AccountModel, SyncEngine) {
        stubChurch(changes: changes())
        let user = #"{"ageConfirmed16":true,"displayName":"Member","id":"\#(me)"}"#
        SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(user),"token":"tok"}"#) }
        SyncStub.routes["GET me"] = { _ in (200, user) }
        SyncStub.routes["GET churches/\(church)/members"] = { _ in
            (
                200,
                #"[{"teamIDs":["\#(self.team)"],"role":"church_admin","displayName":"Member","userID":"\#(self.me)"},{"teamIDs":["\#(self.team)"],"role":"member","displayName":"Member","userID":"\#(self.other)"}]"#
            )
        }
        SyncStub.routes["GET churches/\(church)/teams/\(team)/posts"] = { _ in
            (
                200,
                "[\(self.post("DDDDDDDD-0000-4000-8000-000000000001", by: self.me, "Thank you all")),\(self.post("DDDDDDDD-0000-4000-8000-000000000002", by: self.other, "See you Sunday"))]"
            )
        }
        let (store, account, engine) = await device(at: dir)
        await engine.syncNow()
        return (store, account, engine)
    }

    private func post(_ id: String, by author: String, _ body: String) -> String {
        #"{"id":"\#(id)","teamID":"\#(team)","kind":"post","authorID":"\#(author)","authorName":"Member","body":"\#(body)","pinned":false,"createdAt":"2026-10-30T17:24:54Z"}"#
    }

    private func changes() -> String {
        let sunday =
            #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[{"userID":"\#(other)","roleName":"Keys"},{"userID":"\#(me)","roleName":"Drums"}],"teamID":"\#(team)","id":"\#(self.sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"","publishedAt":"2026-10-30T10:56:00Z","songs":[]}"#
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sunday)],"readyMarks":[],"songs":[]}"#
    }

    func testALeadersSaveSendsEachOfTwoMembersNamedMemberByTheirOwnAccount() async throws {
        let (store, _, engine) = await twoMembers()
        var sent: [[String: String]] = []
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent = json["roles"] as! [[String: String]]
            return (200, "{}")
        }
        var parts = store.thisSunday.assignments
        parts["Vocals"] = parts["Drums"]
        store.assign(parts, to: sunday)
        await engine.syncNow()

        XCTAssertEqual(
            Set(sent.map { $0["roleName"]! + ":" + ($0["userID"] ?? "-") }), ["Keys:\(other)", "Drums:\(me)", "Vocals:\(me)"],
            "Daniel keeps keys under his own account, and I sing as well as drum")
    }

    func testIAmOnMyOwnPartsAndListedOnceAsYou() async throws {
        let (store, _, _) = await twoMembers()

        XCTAssertEqual(store.myRoles(in: store.thisSunday), ["Drums"], "Daniel's keys are not mine")
        XCTAssertEqual(store.people.count, 2, "Members lists both")
        XCTAssertEqual(store.people.filter { $0.id == store.me.id }.count, 1, "and only one of them is me")
    }

    func testBlockingOneOfTwoMembersNamedMemberHidesOnlyTheirPostsAndBlocksOnlyTheirAccount() async throws {
        let (store, _, engine) = await twoMembers()
        var blocked: [String] = []
        SyncStub.routes["PUT blocks/\(other)"] = { _ in
            blocked.append(self.other)
            return (204, "")
        }
        SyncStub.routes["PUT blocks/\(me)"] = { _ in
            blocked.append(self.me)
            return (204, "")
        }
        // The server's list of this person's blocks, which the next read of the feed takes as it is.
        SyncStub.routes["GET blocks"] = { _ in (200, "[" + blocked.map { #"{"userID":"\#($0)","displayName":"Member"}"# }.joined(separator: ",") + "]") }
        let daniel = try XCTUnwrap(store.people.last)

        store.setBlocked(true, daniel.id)
        await engine.syncNow()

        XCTAssertEqual(blocked, [other], "the server hears of Daniel's block, not of one of me")
        XCTAssertEqual(store.feed().map(\.body), ["Thank you all"], "my own post stays in my feed; Daniel's leaves it")
    }

    func testOnlyMyOwnPostIsMineToDelete() async throws {
        let (store, _, _) = await twoMembers()

        XCTAssertEqual(store.feed().filter(store.isMine).map(\.body), ["Thank you all"], "Daniel's post offers Report and Block, not Delete")
    }

    // MARK: A phone updated from a build that held people by name

    /// Puts back what a build before PLS-587 saved for this group: names on the date, in the blocks, in a waiting block and as post authors.
    private func saveAsAnEarlierBuild(_ store: ChurchStore, parts: [String: PersonKey], blocked: Set<PersonKey>, posts: [Post]? = nil) {
        store.mutate { state in
            state.membersByAccount = nil
            let i = state.services!.firstIndex { $0.id == self.sunday }!
            state.services![i].assignments = parts
            state.team?.blocked = blocked
            if let posts { state.team?.posts = posts }
        }
        for person in blocked { store.enqueue(.block(person)) }
    }

    func testAStoreAnEarlierBuildSavedByNamesHoldsEachMemberByTheirAccount() async throws {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        saveAsAnEarlierBuild(
            store, parts: ["Keys": "Maya Keys", "Drums": "Daniel Bakker", "Leader": "Anna Probe"], blocked: ["Daniel Bakker"],
            posts: [
                Post(id: "DDDDDDDD-0000-4000-8000-000000000003", kind: .post, author: "Daniel Bakker", body: "See you Sunday", createdAt: .now),
                Post(id: "post-unsent", kind: .post, author: "Anna Probe", body: "Thank you all", createdAt: .now),
            ])
        let saved = try String(contentsOf: dir.appendingPathComponent("church.json"), encoding: .utf8)
        XCTAssertTrue(
            saved.contains(#""Drums":"Daniel Bakker""#) && saved.contains(#"{"block":{"_0":"Daniel Bakker"}}"#), "saved in the shape earlier builds saved")

        let updated = ChurchStore(directory: dir)

        XCTAssertEqual(
            updated.service(sunday)?.assignments, ["Keys": "Maya Keys", "Drums": key(other), "Leader": key(me)],
            "each member by account; Maya, who has no app, keeps her name")
        XCTAssertEqual(updated.team.blocked, [key(other)])
        XCTAssertEqual(updated.outbox, [.block(key(other))], "the waiting block goes to Daniel's account")
        XCTAssertEqual(updated.team.posts.map(\.authorKey), [key(other), key(me)], "Daniel's post is his; the post not yet sent is mine")
        XCTAssertNotNil(updated.since, "every name said who it was, so nothing needs reading again")
    }

    // The move ran again after Delete my account with erase, giving a person without the app a member's account.
    func testAfterErasingThisPhoneAPartHeldByANameIsNotMovedToAMemberAgain() async throws {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        let account = try XCTUnwrap(store.account)
        var services: [Service]?
        store.mutate { services = $0.services }
        store.wipe()
        store.mutate { state in
            state.account = account
            state.services = services
            let i = state.services!.firstIndex { $0.id == self.sunday }!
            state.services![i].assignments = ["Drums": .name("Daniel Bakker")]
        }

        let reopened = ChurchStore(directory: dir)

        XCTAssertEqual(
            reopened.service(sunday)?.assignments, ["Drums": .name("Daniel Bakker")],
            "the person without the app who shares Daniel's name keeps the part")
    }

    /// A post not yet sent in a group parked when the server ended the session stays its writer's own, though no one is signed in.
    func testAnUnsentPostInAGroupParkedWhenTheSessionEndedIsMine() async throws {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        let name = try XCTUnwrap(store.account?.user.displayName)
        store.endSession()
        store.mutate { state in
            state.membersByAccount = nil
            let id = state.parked!.keys.first!
            state.parked![id]!.team?.posts = [Post(id: "post-unsent", kind: .post, author: name, body: "Thank you all", createdAt: .now)]
        }

        let updated = ChurchStore(directory: dir)

        var posts: [Post] = []
        updated.mutate { posts = $0.parked?.values.first?.team?.posts ?? [] }
        XCTAssertEqual(posts.map(\.authorKey), [key(me)], "the group's owner wrote it")
    }

    func testAStoreAnEarlierBuildSavedWithTwoMembersNamedMemberReadsItsDatesAgain() async throws {
        let (store, _, _) = await twoMembers()
        saveAsAnEarlierBuild(store, parts: ["Keys": "Member", "Drums": "Member"], blocked: ["Member"])

        let updated = ChurchStore(directory: dir)
        XCTAssertEqual(updated.team.blocked, [], "a block by a name two members share says nothing about whom")
        XCTAssertEqual(updated.outbox, [], "so it is not sent either")
        XCTAssertNil(updated.since, "the dates are read again from the start")

        SyncStub.routes["GET blocks"] = { _ in (200, #"[{"userID":"\#(self.other)","displayName":"Member"}]"#) }
        let (reread, _, engine) = await device(at: dir)
        await engine.syncNow()

        XCTAssertEqual(reread.service(sunday)?.assignments, ["Keys": key(other), "Drums": key(me)], "the server names each by account")
        XCTAssertEqual(reread.myRoles(in: try XCTUnwrap(reread.service(sunday))), ["Drums"])
        XCTAssertEqual(reread.team.blocked, [key(other)], "and its list of blocks says whom this person blocked")
    }
}
