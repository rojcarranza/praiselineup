import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-327, the captain's words): "Away dates. Members mark dates they can't serve ahead of time; the leader sees them while
/// filling the rota. Needs the server." The answers below are in the shape the backend's saved answers `me-away` and `church-away` have.
@MainActor
final class AwayDatesTests: SyncTestCase {
    private let christmas = AwayRange(startsOn: "2036-12-20", endsOn: "2036-12-27")
    private let weekend = AwayRange(startsOn: "2036-06-06", endsOn: "2036-06-08")

    private func json(_ ranges: [AwayRange]) -> String {
        "[" + ranges.map { #"{"startsOn":"\#($0.startsOn)","endsOn":"\#($0.endsOn)"}"# }.joined(separator: ",") + "]"
    }

    /// The server keeps the list it was sent, as the backend does.
    private func stubAwayServer(keeping initial: [AwayRange] = []) -> () -> [AwayRange] {
        nonisolated(unsafe) var kept = initial
        SyncStub.routes["GET me/away"] = { _ in (200, self.json(kept)) }
        SyncStub.routes["PUT me/away"] = { body in
            let sent = try! JSONDecoder().decode([String: [AwayRange]].self, from: body)["dates"] ?? []
            kept = Array(Set(sent)).sorted()
            return (200, self.json(kept))
        }
        return { kept }
    }

    func testAMembersAwayDatesReachTheServerWholeAndOfflineTheyWait() async {
        let (store, _, engine) = await signedIn(role: "member")
        let kept = stubAwayServer()
        await engine.syncNow()

        SyncStub.offline = true
        store.addAway(christmas)
        store.addAway(weekend)
        XCTAssertEqual(store.myAway, [weekend, christmas], "soonest first, on the Schedule at once")
        await engine.syncNow()
        XCTAssertTrue(store.awayUnsent, "offline keeps the list to send")
        XCTAssertEqual(Store(directory: dir).myAway, [weekend, christmas], "and a relaunch keeps it")

        SyncStub.offline = false
        let calls = await requests { await engine.syncLight() }
        XCTAssertEqual(calls.filter { $0.hasSuffix("away") }, ["GET me/away", "PUT me/away"], "a light round sends it, joined with what the server has")
        XCTAssertEqual(kept(), [weekend, christmas])
        XCTAssertFalse(store.awayUnsent)

        store.removeAway(weekend)
        await engine.syncLight()
        XCTAssertEqual(kept(), [christmas], "a range taken off here is taken off the server")
    }

    func testAnotherPhonesChangeArrivesOnAFullRoundButNeverOverAnUnsentOne() async {
        let (store, _, engine) = await signedIn(role: "member")
        _ = stubAwayServer(keeping: [christmas])
        await engine.syncNow()
        XCTAssertEqual(store.myAway, [christmas], "the list marked on another phone")

        SyncStub.routes["GET me/away"] = { _ in (200, self.json([self.weekend])) }
        let light = await requests { await engine.syncLight() }
        XCTAssertFalse(light.contains("GET me/away"), "only a full round reads it")
        await engine.syncNow()
        XCTAssertEqual(store.myAway, [weekend], "changed on the other phone, it changes here")

        SyncStub.offline = true
        store.addAway(christmas)
        store.adoptMyAway([], for: UUID(uuidString: me)!)
        XCTAssertEqual(store.myAway, [weekend, christmas], "an answer read before the edit does not undo it")
    }

    /// Intent (issue #1592): away days added on a phone that has not read the person's list yet join the days the server holds, and never
    /// replace them. Each move is made on a new phone after sign-in, in one of the states its first full round can be in, with a group open and
    /// with none; the server holds the Christmas week, marked on another phone.
    func testAwayDaysAddedBeforeTheListIsReadJoinTheServersOnes() async {
        let newYear = AwayRange(startsOn: "2036-12-31", endsOn: "2037-01-01")
        let moves: [(name: String, make: (Store) -> Void, left: [AwayRange])] = [
            ("add", { $0.addAway(self.weekend) }, [weekend, christmas]),
            (
                "add two and take one off",
                {
                    $0.addAway(newYear)
                    $0.addAway(self.weekend)
                    $0.removeAway(newYear)
                }, [weekend, christmas]
            ),
            (
                "add and take it off",
                {
                    $0.addAway(self.weekend)
                    $0.removeAway(self.weekend)
                }, [christmas]
            ),
            ("add the days the server has", { $0.addAway(self.christmas) }, [christmas]),
            (
                "add the days the server has and take them off",
                {
                    $0.addAway(self.christmas)
                    $0.removeAway(self.christmas)
                }, []
            ),
        ]
        for read in FirstRead.allCases {
            for move in moves {
                let order = "\(read.rawValue), \(move.name)"
                stubChurch(role: "member")
                let listed = SyncStub.routes["GET churches"]
                let kept = stubAwayServer(keeping: [christmas])
                if read == .noGroup { SyncStub.routes["GET churches"] = { _ in (200, "[]") } }
                let (store, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                let answered = SyncStub.routes["GET me/away"]
                switch read {
                case .notStarted, .noGroup: move.make(store)
                case .failed, .missing:
                    SyncStub.routes["GET me/away"] = { _ in (read == .missing ? 404 : 503, #"{"error":true,"reason":"No answer"}"#) }
                    await engine.syncNow()
                    move.make(store)
                    await engine.syncLight()
                    SyncStub.routes["GET me/away"] = answered
                case .onItsWay:
                    SyncStub.routes["GET me/away"] = { body in
                        SyncStub.routes["GET me/away"] = answered
                        move.make(store)
                        return answered!(body)
                    }
                }
                XCTAssertEqual(kept(), [christmas], "\(order): nothing replaces the list before it is read")
                let isLeftWaiting = move.name.hasPrefix("add two") || !move.name.contains("off")
                if read != .onItsWay { XCTAssertEqual(store.changesToSend, isLeftWaiting ? 1 : 0, "\(order): counted as not sent") }

                SyncStub.routes["GET churches"] = listed
                if read == .noGroup { await account.restore() }
                await engine.syncNow()
                let wanted = move.left.sorted()
                XCTAssertEqual(store.myAway, wanted, "\(order): shown once the list is read")
                await engine.syncLight()
                XCTAssertEqual(kept(), wanted, "\(order): on the server, for the leaders and their other phones")
                XCTAssertEqual(store.changesToSend, 0, "\(order): waits no longer")
            }
        }
    }

    /// Where a new phone's first read of the list stands when the person changes it.
    private enum FirstRead: String, CaseIterable {
        case notStarted = "before the first round"
        case failed = "after a round that could not read it"
        case missing = "after a round on a server from before away dates"
        case onItsWay = "while the answer is on its way"
        case noGroup = "with no group open"
    }

    /// Intent: "Away days marked on two phones between refreshes are all kept; a day goes only when the person takes it off on one of
    /// them." Each change is made here after the other phone changed the list and before this one read it, and goes with a light round. The
    /// server holds the Christmas week and a summer one, as this phone last read them.
    func testAChangeOnEachOfTwoPhonesStays() async {
        let summer = AwayRange(startsOn: "2036-07-12", endsOn: "2036-08-02")
        let newYear = AwayRange(startsOn: "2036-12-31", endsOn: "2037-01-01")
        let here: [(name: String, make: (Store) -> Void, adds: [AwayRange], takesOff: [AwayRange])] = [
            ("add", { $0.addAway(self.weekend) }, [weekend], []),
            (
                "edit",
                {
                    $0.removeAway(self.christmas)
                    $0.addAway(newYear)
                }, [newYear], [christmas]
            ),
            ("remove", { $0.removeAway(self.christmas) }, [], [christmas]),
        ]
        let march = AwayRange(startsOn: "2036-03-02", endsOn: "2036-03-09")
        let there: [(name: String, list: [AwayRange])] = [
            ("adds March", [march, summer, christmas]), ("takes off the summer", [christmas]), ("takes off both", []),
            ("adds the same", [weekend, summer, christmas]),
        ]
        for mine in here {
            for theirs in there {
                let order = "\(mine.name) here, the other phone \(theirs.name)"
                stubChurch(role: "member")
                _ = stubAwayServer(keeping: [summer, christmas])
                let (store, _, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                await engine.syncNow()
                XCTAssertEqual(store.myAway, [summer, christmas], order)

                let kept = stubAwayServer(keeping: theirs.list)
                mine.make(store)
                await engine.syncLight()
                let wanted = Set(theirs.list).subtracting(mine.takesOff).union(mine.adds).sorted()
                XCTAssertEqual(kept(), wanted, "\(order): on the server")
                XCTAssertEqual(store.myAway, wanted, "\(order): on this phone")
                XCTAssertFalse(store.awayUnsent, "\(order): waits no longer")
            }
        }
    }

    /// Intent (docs/TECH-SPEC.md, "Away dates"): "a day goes only when the person took it off on one of their phones". The server ends Anna's
    /// sign-in while a change of hers waits, and Daniel, who has days of his own, some the same as hers, signs in on her phone.
    func testTheNextPersonOnThePhoneKeepsTheirOwnDays() async {
        let newYear = AwayRange(startsOn: "2036-12-31", endsOn: "2037-01-01")
        let changes: [(name: String, make: (Store) -> Void)] = [
            ("adds a day", { $0.addAway(self.weekend) }), ("takes a day off", { $0.removeAway(self.christmas) }), ("changed nothing", { _ in }),
        ]
        for anna in changes {
            for marksBeforeTheRead in [false, true] {
                let order = "Anna \(anna.name), Daniel \(marksBeforeTheRead ? "marks a day at once" : "waits")"
                stubChurch(role: "member")
                _ = stubAwayServer(keeping: [christmas])
                let (store, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                await engine.syncNow()
                anna.make(store)
                SyncStub.routes["GET me"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
                await account.restore()
                XCTAssertFalse(account.isSignedIn, order)

                let daniel = #"{"ageConfirmed16":true,"displayName":"Daniel Bakker","id":"\#(other)"}"#
                SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(daniel),"token":"tok2"}"#) }
                SyncStub.routes["GET me"] = { _ in (200, daniel) }
                let kept = stubAwayServer(keeping: [weekend, christmas])
                await account.signInForTest(id: "daniel", name: "Daniel Bakker")
                XCTAssertEqual(store.myAway, [], "\(order): he sees none of hers")
                if marksBeforeTheRead { store.addAway(newYear) }
                await engine.syncNow()
                await engine.syncLight()
                let his = [weekend, christmas] + (marksBeforeTheRead ? [newYear] : [])
                XCTAssertEqual(kept(), his, "\(order): on the server")
                XCTAssertEqual(store.myAway, his, "\(order): on the phone")
            }
        }
    }

    /// A server put back to a version from before away dates answers 404: the list stays on the phone and goes once a full round finds the route.
    func testAServerWithoutAwayDatesKeepsTheListUntilItHasThem() async {
        let (store, _, engine) = await signedIn(role: "member")
        _ = stubAwayServer()
        await engine.syncNow()
        SyncStub.routes["GET me/away"] = nil
        SyncStub.routes["PUT me/away"] = nil
        store.addAway(christmas)
        await engine.syncNow()
        XCTAssertTrue(store.awayUnsent)
        XCTAssertEqual(store.myAway, [christmas], "a 404 to the read does not empty the list")
        let light = await requests { await engine.syncLight() }
        XCTAssertFalse(light.contains("PUT me/away"), "light rounds do not ask again")

        let kept = stubAwayServer()
        await engine.syncNow()
        XCTAssertEqual(kept(), [christmas])
        XCTAssertFalse(store.awayUnsent)
    }

    private enum NoGroupOpen: String, CaseIterable {
        case inNoGroup = "in no group"
        case groupsNotRead = "groups not read"
    }

    /// The two ways a signed-in person is without an open group: the server lists none, or it answered a new sign-in but not the list.
    private func loseTheGroup(_ state: NoGroupOpen, _ account: AccountModel) async {
        let down = #"{"error":true,"reason":"Service unavailable"}"#
        if state == .groupsNotRead {
            let known = SyncStub.routes["GET me"]
            SyncStub.routes["GET me"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
            await account.restore()
            SyncStub.routes["GET me"] = known
        }
        SyncStub.routes["GET churches"] = { _ in state == .inNoGroup ? (200, "[]") : (503, down) }
        if state == .groupsNotRead { await account.signInForTest(id: "anna", name: "Anna Probe") } else { await account.restore() }
    }

    /// Issue #1588: a change made while signed in with no group open was undone by the first full round once a group opened, and an earlier
    /// change still waiting went with it.
    func testAwayDatesChangedWhileSignedInWithNoGroupOpenGoOnceOneOpens() async {
        let newYear = AwayRange(startsOn: "2036-12-31", endsOn: "2037-01-01")
        let summer = AwayRange(startsOn: "2036-07-12", endsOn: "2036-08-02")
        // Each starts from the Christmas week, which the server has.
        let moves: [(name: String, make: (Store) -> Void, left: [AwayRange])] = [
            ("add", { $0.addAway(self.weekend) }, [weekend, christmas]),
            (
                "edit",
                {
                    $0.removeAway(self.christmas)
                    $0.addAway(newYear)
                }, [newYear]
            ),
            ("remove", { $0.removeAway(self.christmas) }, []),
        ]
        for state in NoGroupOpen.allCases {
            for summerWaits in [false, true] {
                for move in moves {
                    let order = "\(state.rawValue), \(summerWaits ? "a change waiting, " : "")\(move.name)"
                    stubChurch(role: "member")
                    let listed = SyncStub.routes["GET churches"]
                    let kept = stubAwayServer(keeping: [christmas])
                    let (store, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                    await engine.syncNow()
                    if summerWaits { store.addAway(summer) }

                    await loseTheGroup(state, account)
                    XCTAssertTrue(account.isSignedIn && store.account?.church == nil, "\(order): signed in with no group open")
                    move.make(store)
                    let wanted = (move.left + (summerWaits ? [summer] : [])).sorted()
                    XCTAssertEqual(store.myAway, wanted, "\(order): shown at once")
                    XCTAssertEqual(kept(), [christmas], "\(order): nothing goes with no group open")

                    SyncStub.routes["GET churches"] = listed
                    await account.restore()
                    XCTAssertNotNil(store.account?.church, "\(order): a group is open again")
                    await engine.syncNow()
                    XCTAssertEqual(store.myAway, wanted, "\(order): on this phone after the round")
                    XCTAssertEqual(kept(), wanted, "\(order): on the server, for the leaders and their other phones")
                    XCTAssertFalse(store.awayUnsent, "\(order): waits no longer")
                }
            }
        }
    }

    /// Intent (docs/TECH-SPEC.md, "Away dates"): "The list is the person's, not a group's", so the owner's block on the group that is open holds
    /// none of it, whether the phone knew of the block as the person signed in or hears of it in the round.
    func testABlockOfTheOpenGroupHoldsNoneOfThePersonsAwayDates() async {
        for role in ["member", "church_admin"] {
            for isKnown in [true, false] {
                let order = "\(role), the block \(isKnown ? "known at the sign-in" : "met in the round")"
                stubChurch(role: role)
                var kept = stubAwayServer(keeping: [christmas])
                if isKnown { blockChurch(role: role) }
                let (store, _, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                if !isKnown { blockChurch(role: role) }
                await engine.syncNow()
                XCTAssertTrue(store.openGroupBlocked, order)
                XCTAssertEqual(store.myAway, [christmas], "\(order): the days marked before show")

                store.addAway(weekend)
                let calls = await requests { await engine.syncLight() }
                XCTAssertEqual(calls, ["GET churches", "GET me/away", "PUT me/away"], "\(order): and nothing under the group is asked for")
                XCTAssertEqual(kept(), [weekend, christmas], "\(order): an added one reaches the server")
                store.removeAway(christmas)
                await engine.syncLight()
                XCTAssertEqual(kept(), [weekend], "\(order): one taken off leaves it")
                XCTAssertFalse(store.awayUnsent, order)

                kept = stubAwayServer(keeping: [christmas])
                await engine.syncNow()
                XCTAssertEqual(store.myAway, [christmas], "\(order): a change on another phone shows with a full round")
                XCTAssertEqual(kept(), [christmas], order)
                XCTAssertTrue(store.openGroupBlocked, order)
            }
        }
    }

    /// A range that has ended leaves the list: the next PUT, once the person edits it, holds only the ranges still to come.
    func testARangeThatEndedIsNotSentWithTheNextEdit() async {
        let ended = AwayRange(startsOn: "2020-03-01", endsOn: "2020-03-08")
        let (store, _, engine) = await signedIn(role: "member")
        _ = stubAwayServer(keeping: [ended, christmas])
        await engine.syncNow()
        nonisolated(unsafe) var sent: [AwayRange] = []
        SyncStub.routes["PUT me/away"] = { body in
            sent = try! JSONDecoder().decode([String: [AwayRange]].self, from: body)["dates"] ?? []
            return (200, self.json(sent))
        }
        store.addAway(weekend)
        await engine.syncLight()
        XCTAssertEqual(sent, [weekend, christmas], "the range that ended in 2020 is not sent again")
        XCTAssertEqual(store.myAway, [weekend, christmas])
    }

    /// The server's days are Gregorian (YYYY-MM-DD), so a phone set to the Japanese or Buddhist calendar still writes 2026, not Reiwa 8 or 2569.
    func testDayNamesAreGregorianWhateverCalendarThePhoneUses() {
        XCTAssertEqual(AwayRange.dayCalendar.identifier, .gregorian)
        XCTAssertEqual(AwayRange.dayCalendar.timeZone, TimeZone.current, "read where the phone is")
        var amsterdam = AwayRange.dayCalendar
        amsterdam.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let noon = amsterdam.date(from: DateComponents(year: 2026, month: 11, day: 13, hour: 12))!
        XCTAssertEqual(AwayRange.day(noon, amsterdam), "2026-11-13")
        XCTAssertEqual(AwayRange.date("2026-11-13", amsterdam), noon)
    }

    /// A refused list (here the server's 100-range limit) is not what leaders see, so the server's copy comes back.
    func testARefusedListGivesWayToTheServersCopy() async {
        let (store, _, engine) = await signedIn(role: "member")
        _ = stubAwayServer(keeping: [christmas])
        await engine.syncNow()
        SyncStub.routes["PUT me/away"] = { _ in (400, #"{"error":true,"reason":"At most 100 away ranges"}"#) }
        store.addAway(weekend)
        await engine.syncLight()
        XCTAssertFalse(store.awayUnsent)
        XCTAssertEqual(store.myAway, [christmas])
        XCTAssertEqual(store.lastRefusal, "At most 100 away ranges")
    }

    func testALeaderSeesWhoIsAwayOnADateAndAMemberNeverAsks() async {
        let (leader, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/away"] = { _ in (200, #"[{"userID":"\#(self.other)","startsOn":"2036-11-07","endsOn":"2036-11-09"}]"#) }
        await engine.syncNow()
        let service = leader.services.first { $0.id == sunday }!
        let daniel = PersonKey.account(UUID(uuidString: other)!)
        XCTAssertTrue(leader.isAway(daniel, on: service.date))
        XCTAssertEqual(leader.awayPeople(on: service.date).map(\.name), ["Daniel Bakker"], "the rota editor names him")
        XCTAssertEqual(leader.rota(for: service).awayWithPart, [daniel], "he holds Keys that day, so the date shows 1 away")
        XCTAssertFalse(leader.isAway(leader.me.key, on: service.date))

        SyncStub.routes["GET churches/\(church)/away"] = { _ in (200, "[]") }
        await engine.syncNow()
        XCTAssertEqual(leader.awayPeople(on: service.date).map(\.name), [], "taken back, he is no longer marked")

        let memberDir = dir.appendingPathComponent("member", isDirectory: true)
        stubChurch(role: "member")
        let (member, _, memberEngine) = await device(at: memberDir)
        let calls = await requests { await memberEngine.syncNow() }
        XCTAssertFalse(calls.contains("GET churches/\(church)/away"))
        XCTAssertEqual(member.awayPeople(on: service.date).map(\.name), [])
    }

    func testSigningOutLeavesNoAwayDatesForTheNextPerson() async {
        let (store, account, engine) = await signedIn(role: "member")
        _ = stubAwayServer()
        await engine.syncNow()
        store.addAway(christmas)
        await engine.syncLight()
        store.addAway(weekend)
        XCTAssertNotNil(store.state.unsent.awayDays, "a day still waits as they sign out")
        account.signOut()
        XCTAssertEqual(store.myAway, [], "the next person to sign in does not see them")
        await account.signOut(.keepSongs)
        XCTAssertEqual(store.state.myAway, MyAway())
        XCTAssertNil(store.state.unsent.awayDays, "and none waits for the next person")
    }

    /// Where the kept list stands as the server ends the sign-in.
    private enum Kept: String, CaseIterable {
        case sent
        case unsent
        case unread = "waiting for the first read"
    }

    /// Intent: "Away dates added or edited while the server has ended the sign-in are still there after signing in again, or no screen
    /// can change them then." The list is hidden then, so a change would start from an empty one and take the kept one's place: nothing
    /// changes it, and the same person signing in again finds it as it was, with and without a relaunch before the sign-in.
    func testNothingChangesAwayDatesOnceTheServerEndedTheSignIn() async {
        let changes: [(name: String, make: @MainActor (Store) -> Void)] = [
            ("add", { $0.addAway(self.weekend) }), ("edit", { $0.setMyAway([self.weekend]) }), ("remove", { $0.removeAway(self.christmas) }),
        ]
        for change in changes {
            for before in Kept.allCases {
                for relaunched in [true, false] {
                    let order = "\(change.name), \(before.rawValue), \(relaunched ? "relaunched" : "left open")"
                    stubChurch(role: "member")
                    let kept = stubAwayServer()
                    let phone = dir.appendingPathComponent(order, isDirectory: true)
                    var (store, account, engine) = await device(at: phone)
                    if before != .unread { await engine.syncNow() }
                    store.addAway(christmas)
                    if before == .sent { await engine.syncLight() }

                    account.signOut()
                    change.make(store)
                    XCTAssertEqual(store.myAway, [], "\(order): the list stays hidden while nobody is signed in")
                    if relaunched {
                        (store, account, engine) = await device(at: phone)
                    } else {
                        await account.signInForTest(id: "anna", name: "Anna Probe")
                    }
                    XCTAssertEqual(store.myAway, [christmas], "\(order): the list is back as it was")
                    await engine.syncNow()
                    await engine.syncLight()
                    XCTAssertEqual(store.myAway, [christmas], "\(order): and stays after a round")
                    XCTAssertEqual(kept(), [christmas], "\(order): and is what the leaders see")
                }
            }
        }
    }

    /// A range names days where the phone is: a Sunday service late in the evening is still that Sunday.
    func testARangeHoldsADateByItsDayWhereThePhoneIs() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let late = calendar.date(from: DateComponents(year: 2036, month: 12, day: 27, hour: 23, minute: 30))!
        let next = calendar.date(byAdding: .hour, value: 1, to: late)!
        XCTAssertTrue(christmas.contains(late, calendar: calendar))
        XCTAssertFalse(christmas.contains(next, calendar: calendar))
        XCTAssertEqual(
            AwayRange(from: late, to: calendar.date(byAdding: .day, value: -7, to: late)!, calendar: calendar), christmas,
            "picked the wrong way round, it is put in order")
    }
}
