import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent: saving who serves on a date that has started keeps everyone the server has on it, also somebody who has left since, was removed, or
/// served without the app and was removed or linked to a member; a date still to come never names somebody who is gone.
@MainActor
final class EarlierDateListTests: SyncTestCase {
    /// The account of Maya, who served without the app, once she has joined.
    private let mayaJoined = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E12"

    /// Somebody new with the name of a person who was removed.
    private let mayaTwo = "5E1B7A3C-0000-4000-8000-0000000000A3"

    /// The server's one date and the people of the group, with the backend's rules for who a date may name.
    private final class RotaServer {
        struct Part: Equatable { var role: String, user: String?, person: String? }
        struct Person {
            var name: String
            var user: String? = nil
            var removed = false
            var changedAt = 0
        }

        var members: [(id: String, name: String)] = []
        var people: [String: Person] = [:]
        var parts: [Part] = []
        var startsAt = Date.now
        private(set) var now = 1
        private(set) var dateChangedAt = 0
        var duringNextSave: (() -> Void)?

        private var isPast: Bool { startsAt < .now }

        func touchDate() {
            now += 1
            dateChangedAt = now
        }
        /// Leaving and being removed: the member's parts on a date still to come go, one that has started keeps them and is not sent again.
        func memberGoes(_ id: String) {
            members.removeAll { $0.id == id }
            guard !isPast else { return }
            parts.removeAll { $0.user == id }
            touchDate()
        }
        func removePerson(_ id: String) {
            if !isPast { parts.removeAll { $0.person == id } }
            touchDate()
            people[id]?.removed = true
            people[id]?.changedAt = now
        }
        func link(_ id: String, to user: String) {
            for i in parts.indices where parts[i].person == id { parts[i] = Part(role: parts[i].role, user: user, person: nil) }
            touchDate()
            people[id]?.user = user
            people[id]?.changedAt = now
        }
        /// `PUT sundays/{id}/roles`: nil when the list was taken, or the status it is refused with.
        func save(_ roles: [[String: String]]) -> Int? {
            duringNextSave?()
            duringNextSave = nil
            let mayServe = Set(members.map(\.id)).union(isPast ? parts.compactMap(\.user) : [])
            for role in roles {
                if let user = role["userID"], !mayServe.contains(user) { return 404 }
                guard let id = role["personID"] else { continue }
                guard let person = people[id], !person.removed || isPast else { return 404 }
                if person.user != nil { return 400 }
            }
            parts = roles.map { Part(role: $0["roleName"]!, user: $0["userID"], person: $0["personID"]) }
            touchDate()
            return nil
        }

        var membersJSON: String {
            json(members.enumerated().map { i, m in ["teamIDs": [], "role": i == 0 ? "church_admin" : "member", "displayName": m.name, "userID": m.id] })
        }
        func peopleJSON(changedAfter: Int = -1, withRemoved: Bool = false) -> String {
            json(
                people.filter { $0.value.changedAt > changedAfter && (withRemoved || !$0.value.removed) }.map { id, p in
                    var row = ["id": id, "displayName": p.name, "updatedAt": "2026-10-30T10:55:56Z"]
                    row["userID"] = p.user
                    row["deletedAt"] = p.removed ? "2026-10-30T10:55:56Z" : nil
                    return row
                })
        }
        func dateJSON(id: String, team: String) -> String {
            let roles = parts.map { p in
                var row = ["roleName": p.role]
                row["userID"] = p.user
                row["personID"] = p.person
                row["personName"] = p.person.flatMap { people[$0]?.name }
                return row
            }
            return
                #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":\#(json(roles)),"teamID":"\#(team)","id":"\#(id)","title":"","serviceAt":"\#(startsAt.formatted(.iso8601))","scriptNote":"","songs":[]}"#
        }
        private func json(_ object: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) }
    }

    private let clockStart = Date(timeIntervalSince1970: 1_793_357_754)

    /// `/changes` answers what changed after the `since` the phone sent, as the backend's does.
    private func changes(_ server: RotaServer) -> String {
        let asked = SyncStub.log.last?.query.flatMap { ISO8601DateFormatter().date(from: $0.replacingOccurrences(of: "since=", with: "")) }
        let since = asked.map { Int($0.timeIntervalSince(clockStart)) } ?? -1
        let dates = server.dateChangedAt > since ? server.dateJSON(id: sunday, team: team) : ""
        let time = (clockStart + Double(server.now)).formatted(.iso8601)
        return
            #"{"notes":[],"serverTime":"\#(time)","prefs":[],"sundays":[\#(dates)],"readyMarks":[],"songs":[],"people":\#(server.peopleJSON(changedAfter: since, withRemoved: true))}"#
    }

    /// A leader's phone that has read a date with Daniel on drums and Maya, who has no app, on keys.
    /// One that started an hour ago started today, also just after midnight: the app shows no date of an earlier day on the schedule.
    private func leader(startsIn seconds: TimeInterval = -3600) async -> (RotaServer, Store, AccountModel, SyncEngine) {
        let server = RotaServer()
        server.startsAt = max(.now.addingTimeInterval(seconds), Calendar.current.startOfDay(for: .now))
        server.members = [(me, "Anna Probe"), (other, "Daniel Bakker"), (mayaJoined, "Maya de Wit")]
        server.people = [maya: .init(name: "Maya Keys"), sam: .init(name: "Sam Drums")]
        server.parts = [.init(role: "Keys", user: nil, person: maya), .init(role: "Drums", user: other, person: nil)]
        let phone = await signedIn(changes: "")
        let group = "churches/\(church)"
        SyncStub.routes["GET \(group)/changes"] = { _ in (200, self.changes(server)) }
        SyncStub.routes["GET \(group)/members"] = { _ in (200, server.membersJSON) }
        SyncStub.routes["GET \(group)/people"] = { _ in (200, server.peopleJSON()) }
        SyncStub.routes["GET \(group)/sundays"] = { _ in (200, "[\(server.dateJSON(id: self.sunday, team: self.team))]") }
        SyncStub.routes["GET \(group)/sundays/\(sunday)"] = { _ in (200, server.dateJSON(id: self.sunday, team: self.team)) }
        SyncStub.routes["PUT \(group)/sundays/\(sunday)/roles"] = { body in
            let sent = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["roles"] as! [[String: String]]
            if let refused = server.save(sent) { return (refused, #"{"error":true,"reason":"Someone on this list is not in the group"}"#) }
            return (200, server.dateJSON(id: self.sunday, team: self.team))
        }
        SyncStub.routes["DELETE \(group)/members/\(other)"] = { _ in
            server.memberGoes(self.other)
            return (204, "")
        }
        SyncStub.routes["DELETE \(group)/people/\(maya)"] = { _ in
            server.removePerson(self.maya)
            return (204, "")
        }
        SyncStub.routes["PUT \(group)/people/\(maya)/link"] = { _ in
            server.link(self.maya, to: self.mayaJoined)
            return (200, #"{"id":"\#(self.maya)","displayName":"Maya Keys","userID":"\#(self.mayaJoined)"}"#)
        }
        await phone.2.syncNow()
        XCTAssertEqual(phone.0.service(sunday)?.assignments, ["Keys": "Maya Keys", "Drums": key(other)])
        return (server, phone.0, phone.1, phone.2)
    }

    /// What the leader does in Edit: the list as the phone has it, with one more part.
    private func addMyself(_ store: Store) {
        var list = store.service(sunday)?.assignments ?? [:]
        list["Vocals"] = key(me)
        store.assign(list, to: sunday)
    }

    private func names(_ server: RotaServer) -> [String: String] {
        Dictionary(uniqueKeysWithValues: server.parts.map { ($0.role, $0.user ?? $0.person ?? "") })
    }

    /// Saves the list with one more part and checks who the server has then: everyone from before, and the part added.
    private func assertASaveKeeps(
        _ kept: [String: String], _ server: RotaServer, _ store: Store, _ engine: SyncEngine, _ what: String, line: UInt = #line
    ) async {
        addMyself(store)
        await engine.syncNow()
        XCTAssertEqual(names(server), kept.merging(["Vocals": me]) { $1 }, what, line: line)
        XCTAssertNil(store.lastRefusal, what, line: line)
    }

    /// `read` says whether the phone reads the date again between somebody going and the save, as after any other change to the date.
    private func reads(_ body: (_ read: Bool) async throws -> Void) async rethrows {
        for read in [false, true] {
            SyncStub.reset()
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-sync-\(UUID().uuidString)", isDirectory: true)
            try await body(read)
        }
    }

    func testAMemberWhoLeftStaysOnADateThatHasStarted() async {
        await reads { read in
            let (server, store, _, engine) = await leader()
            server.memberGoes(other)
            if read { server.touchDate() }
            await engine.syncNow()
            await assertASaveKeeps(["Keys": maya, "Drums": other], server, store, engine, "date read again: \(read)")
        }
    }

    func testAMemberThisPhoneRemovedStaysOnADateThatHasStarted() async throws {
        try await reads { read in
            let (server, store, account, engine) = await leader()
            let daniel = try XCTUnwrap(store.state.account?.members.first { $0.userID.uuidString == other })
            let removed = await account.remove(daniel)
            XCTAssertTrue(removed)
            if read {
                server.touchDate()
                await engine.syncNow()
            }
            await assertASaveKeeps(["Keys": maya, "Drums": other], server, store, engine, "date read again: \(read)")
        }
    }

    func testAPersonWithoutTheAppWhoWasRemovedStaysOnADateThatHasStarted() async throws {
        try await reads { read in
            let (server, store, account, engine) = await leader()
            let removed = await account.remove(try XCTUnwrap(store.peopleWithoutApp.first { $0.displayName == "Maya Keys" }))
            XCTAssertTrue(removed)
            if read { await engine.syncNow() }
            await assertASaveKeeps(["Keys": maya, "Drums": other], server, store, engine, "removed here, date read again: \(read)")
        }
        try await reads { read in
            let (server, store, _, engine) = await leader()
            server.removePerson(maya)
            if read { await engine.syncNow() }
            await assertASaveKeeps(["Keys": maya, "Drums": other], server, store, engine, "removed by another leader, date read again: \(read)")
        }
    }

    func testAPersonWithoutTheAppWhoWasLinkedStaysOnADateThatHasStarted() async throws {
        try await reads { read in
            let (server, store, account, engine) = await leader()
            let person = try XCTUnwrap(store.peopleWithoutApp.first { $0.displayName == "Maya Keys" })
            let linked = await account.link(person, to: try XCTUnwrap(store.state.account?.members.first { $0.userID.uuidString == mayaJoined }))
            XCTAssertTrue(linked)
            if read { await engine.syncNow() }
            await assertASaveKeeps(["Keys": mayaJoined, "Drums": other], server, store, engine, "linked here, date read again: \(read)")
        }
        try await reads { read in
            let (server, store, _, engine) = await leader()
            server.link(maya, to: mayaJoined)
            if read { await engine.syncNow() }
            await assertASaveKeeps(["Keys": mayaJoined, "Drums": other], server, store, engine, "linked by another leader, date read again: \(read)")
        }
    }

    /// Linked first and gone after: the date names her by the account she has left with.
    func testAPersonWhoWasLinkedAndThenLeftStaysOnADateThatHasStarted() async {
        await reads { read in
            let (server, store, _, engine) = await leader()
            server.link(maya, to: mayaJoined)
            server.memberGoes(mayaJoined)
            server.removePerson(maya)
            if read { await engine.syncNow() }
            await assertASaveKeeps(["Keys": mayaJoined, "Drums": other], server, store, engine, "date read again: \(read)")
        }
    }

    /// The phone's own copy after the save and the read that follows it, as the pages show it.
    func testADateThatHasStartedSaysSomebodyServedWhoLeftAndAComingOneDoesNot() async {
        let (server, store, _, engine) = await leader()
        server.memberGoes(other)
        server.touchDate()
        await engine.syncNow()
        let gone = key(other)
        XCTAssertEqual(store.service(sunday)?.assignments, ["Keys": "Maya Keys", "Drums": gone])
        XCTAssertEqual(store.name(of: gone, on: .now.addingTimeInterval(-60)), "Former member", "the server names an account that left by its id only")
        XCTAssertNil(store.name(of: gone, on: .now.addingTimeInterval(60)), "a part on a date still to come is free")
        XCTAssertEqual(store.name(of: key(me), on: .now.addingTimeInterval(-60)), "Anna Probe")
    }

    func testADateStillToComeIsNeverSavedWithSomebodyWhoIsGone() async throws {
        try await reads { read in
            let (server, store, account, engine) = await leader(startsIn: 3600)
            server.memberGoes(other)
            let removed = await account.remove(try XCTUnwrap(store.peopleWithoutApp.first { $0.displayName == "Maya Keys" }))
            XCTAssertTrue(removed)
            if read { await engine.syncNow() }
            await assertASaveKeeps([:], server, store, engine, "date read again: \(read)")
            XCTAssertEqual(store.service(sunday)?.assignments, ["Vocals": key(me)])
        }
    }

    /// The date moves to a coming day in the same save, so the server frees it of who is gone and takes a list without them.
    func testAStartedDateMovedToAComingDayGoesWithoutWhoIsGone() async {
        let (server, store, _, engine) = await leader()
        server.memberGoes(other)
        server.touchDate()
        await engine.syncNow()
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in
            server.startsAt = .now.addingTimeInterval(86_400)
            server.memberGoes(self.other)
            return (200, server.dateJSON(id: self.sunday, team: self.team))
        }
        store.updateDate(sunday, kind: .service, date: .now.addingTimeInterval(86_400), place: "", sets: [])
        await assertASaveKeeps(["Keys": maya], server, store, engine, "moved")
    }

    /// The server takes a member who left only while the date still names them, so a list that names them after another leader's save would be
    /// refused whole, the leader's own change with it.
    func testAListGoesWithoutAMemberWhoLeftAndAnotherLeaderHasTakenOffTheDate() async {
        let (server, store, _, engine) = await leader()
        server.memberGoes(other)
        await engine.syncNow()
        server.duringNextSave = {
            server.parts.removeAll { $0.user == self.other }
            server.touchDate()
        }
        await assertASaveKeeps(["Keys": maya], server, store, engine, "taken off by another leader")
    }

    /// A name is free again once its person was removed, so somebody new may have it: the date still names the one who served.
    func testANewPersonOfTheSameNameDoesNotTakeOverADateThatHasStarted() async {
        await reads { read in
            let (server, store, _, engine) = await leader()
            server.removePerson(maya)
            server.touchDate()
            server.people[mayaTwo] = .init(name: "Maya Keys", changedAt: server.now)
            await engine.syncNow()
            if read {
                server.touchDate()
                await engine.syncNow()
            }
            await assertASaveKeeps(["Keys": maya, "Drums": other], server, store, engine, "date read again: \(read)")
        }
    }

    /// The app is closed and opened again between the read and the save.
    func testWhoServedIsKeptInTheSavedFile() async throws {
        let (server, store, _, engine) = await leader()
        server.removePerson(maya)
        server.memberGoes(other)
        await engine.syncNow()
        let saved = try JSONDecoder().decode(GroupDate.self, from: JSONEncoder().encode(try XCTUnwrap(store.service(sunday))))
        XCTAssertEqual(saved.assignments, ["Keys": "Maya Keys", "Drums": key(other)])
        XCTAssertEqual(saved.personID(named: "Maya Keys", for: "Keys")?.uuidString, maya)
        let (again, _, engineAgain) = await device(at: dir)
        await assertASaveKeeps(["Keys": maya, "Drums": other], server, again, engineAgain, "opened again")
    }

    /// Taking somebody who left off a started date is the leader's to do, and it stays done.
    func testALeaderCanTakeSomebodyWhoLeftOffADateThatHasStarted() async {
        let (server, store, _, engine) = await leader()
        server.memberGoes(other)
        await engine.syncNow()
        store.assign(["Keys": "Maya Keys"], to: sunday)
        await engine.syncNow()
        XCTAssertEqual(names(server), ["Keys": maya])
        XCTAssertNil(store.lastRefusal)
    }

    /// The leader saves with no connection and opens another group, so the save goes from the closed group's rows.
    func testAListSavedInAGroupThatIsNoLongerOpenKeepsWhoServed() async {
        let hope = GroupDTO(
            id: UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!, name: "Hope Church", country: "NL", ccliLicenceNumber: nil, role: .member,
            kind: .church)
        let (server, store, _, engine) = await leader()
        server.memberGoes(other)
        server.removePerson(maya)
        await engine.syncNow()
        addMyself(store)
        SyncStub.routes["GET churches"] = { [church] _ in
            (
                200,
                #"[{"name":"Probe Church","id":"\#(church)","role":"church_admin","country":"NL"},{"name":"Hope Church","id":"\#(hope.id)","role":"member","country":"NL"}]"#
            )
        }
        SyncStub.routes["GET churches/\(hope.id)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        store.mutate { $0.parked[hope.id.uuidString] = ParkedGroup(church: hope) }
        store.open(group: hope.id)
        XCTAssertEqual(store.state.account?.church?.id, hope.id)
        await engine.syncNow()
        XCTAssertEqual(names(server), ["Keys": maya, "Drums": other, "Vocals": me])
        XCTAssertNil(store.lastRefusal)
    }

    /// What can happen on the server or this phone between two saves of a list.
    private enum Move: CaseIterable {
        case danielLeaves, danielComesBack, mayaIsRemoved, mayaIsLinked, linkedMayaLeaves, danielIsTakenOff, phoneReads

        @MainActor func happens(on server: RotaServer, _ test: EarlierDateListTests, _ engine: SyncEngine) async -> Bool {
            let hasDaniel = server.members.contains { $0.id == test.other }
            guard let person = server.people[test.maya] else { return false }
            switch self {
            case .danielLeaves:
                guard hasDaniel else { return false }
                server.memberGoes(test.other)
            case .danielComesBack:
                guard !hasDaniel else { return false }
                server.members.append((test.other, "Daniel Bakker"))
            case .mayaIsRemoved:
                guard !person.removed, person.user == nil else { return false }
                server.removePerson(test.maya)
            case .mayaIsLinked:
                guard !person.removed, person.user == nil else { return false }
                server.link(test.maya, to: test.mayaJoined)
            case .linkedMayaLeaves:
                guard !person.removed, person.user != nil else { return false }
                server.memberGoes(test.mayaJoined)
                server.removePerson(test.maya)
            case .danielIsTakenOff:
                guard server.parts.contains(where: { $0.user == test.other }) else { return false }
                server.parts.removeAll { $0.user == test.other }
                server.touchDate()
            case .phoneReads: await engine.syncNow()
            }
            return true
        }
    }

    /// The rule for every order of up to three moves: the save is taken, and everybody on the server's date before it is there after it.
    func testNoOrderOfThreeMovesMakesASaveDropSomebodyOrBeRefused() async {
        var played = 0
        for seconds in [-3600.0, 3600] {
            var orders: [[Move]] = [[]]
            while !orders.isEmpty {
                let order = orders.removeFirst()
                SyncStub.reset()
                dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-sync-\(UUID().uuidString)", isDirectory: true)
                defer { try? FileManager.default.removeItem(at: dir) }
                let (server, store, _, engine) = await leader(startsIn: seconds)
                var isPossible = true
                for move in order where isPossible { isPossible = await move.happens(on: server, self, engine) }
                guard isPossible else { continue }
                if order.count < 3 { orders += Move.allCases.map { order + [$0] } }
                let before = names(server)
                addMyself(store)
                await engine.syncNow()
                let after = names(server)
                let what = "\(order), \(seconds < 0 ? "started" : "to come")"
                XCTAssertEqual(after.filter { before[$0.key] != nil }, before, what)
                XCTAssertEqual(after["Vocals"], me, what)
                XCTAssertNil(store.lastRefusal, what)
                played += 1
            }
        }
        XCTAssertEqual(played, 196, "the orders the moves above allow")
    }
}
