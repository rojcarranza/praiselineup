import XCTest

@testable import Domain
@testable import PraiseLineup

extension SyncLiveTests {
    /// Intent (docs/TECH-SPEC.md, "Away dates" and the parts list): a list a phone saves whole leaves what another phone changed in it since,
    /// and a person without the app is made once also when a phone adds them again. That rests on what the real server answers to the reads right
    /// before those saves. (`AwayDatesTests`, `OpenGroupRecordTests` and proofs/cases/app/random-orders.txt own the orders of the phones.)
    func testListsChangedOnTwoPhonesKeepBothChangesOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "shared-lists-\(run)", name: "Lea Leader")
        let created = await phone.account.createGroup(name: "Shared lists check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, phone.account.failure ?? "")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        let days = ["2036-12-01", "2036-12-02", "2036-12-03"].map { AwayRange(startsOn: $0, endsOn: $0) }
        // Reads the list first: a day added before that waits for the read, and goes in the round after it.
        await phone.engine.syncNow()
        phone.store.addAway(days[0])
        await phone.engine.syncNow()
        await ipad.account.signInForTest(id: "shared-lists-\(run)", name: "Lea Leader")
        await ipad.engine.syncNow()
        XCTAssertEqual(ipad.store.myAway, [days[0]])

        phone.store.addAway(days[1])
        phone.store.removeAway(days[0])
        XCTAssertTrue(phone.store.addRole("Cello"))
        await phone.engine.syncLight()
        let added = await phone.account.addPerson(named: "Noor Bakker")
        XCTAssertTrue(added, phone.account.failure ?? "")

        // The iPad has read none of that.
        ipad.store.addAway(days[2])
        XCTAssertTrue(ipad.store.addRole("Violin"))
        await ipad.engine.syncLight()
        let again = await ipad.account.addPerson(named: "Noor Bakker")
        XCTAssertTrue(again, ipad.account.failure ?? "")

        for device in [phone, ipad] { await device.engine.syncNow() }
        for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
            XCTAssertNil(store.lastRefusal, name)
            XCTAssertEqual(store.outbox, [], name)
            XCTAssertEqual(store.myAway, [days[1], days[2]], name)
            XCTAssertEqual(Set(store.parts).intersection(["Cello", "Violin"]), ["Cello", "Violin"], name)
            XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Noor Bakker"], name)
        }
    }

    /// Intent (docs/TECH-SPEC.md, "joins a group still on the phone"): a post somebody reported while they were out of the group shows again
    /// once they are back, since the server never took the report. That rests on what the real server answers somebody who is not in the group.
    func testAPostReportedWhileOutOfTheGroupShowsAgainAfterJoiningAgain() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let member = person("member")
        await leader.account.signInForTest(id: "rejoin-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Rejoin check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        addTeardownBlock { _ = await leader.account.deleteAccount() }
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "rejoin-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        addTeardownBlock { _ = await member.account.deleteAccount() }
        leader.store.post(.post, body: "Welcome")
        for device in [leader, member] { await device.engine.syncNow() }
        let dan = try XCTUnwrap(leader.account.snapshot?.members.first { $0.displayName == "Dan Member" })

        member.store.report(try XCTUnwrap(member.store.feed().first).id)
        let removed = await leader.account.remove(dan)
        XCTAssertTrue(removed, leader.account.failure ?? "")
        await member.engine.syncLight()
        XCTAssertEqual(member.store.outbox, [], "the server answered the report")
        // Removing somebody ends the code they joined with.
        await leader.account.refresh()
        let newCode = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        let back = await member.account.join(code: newCode)
        XCTAssertTrue(back, member.account.failure ?? "")
        for device in [member, leader] { await device.engine.syncNow() }
        XCTAssertEqual(member.store.feed().map(\.body), ["Welcome"])
        XCTAssertEqual(leader.store.reportedPosts, [], "no report reached the server")
    }
}
