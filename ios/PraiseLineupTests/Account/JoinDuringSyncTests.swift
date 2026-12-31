import XCTest

@testable import Domain
@testable import PraiseLineup

/// A person joins, makes or leaves a group while the server's list of their groups is on its way, so the list is older than that (#1358,
/// #1391, and two rules of `proofs/tla/SessionGroups.tla`: JoinedStays, "A group a person joined stays on the phone for as long
/// as the server has them in it", and LeftStaysAway, "A group a person left on this phone stays off it until they are in it again"). The same
/// holds for what they change of a group meanwhile: its name, its look or, handing it over, their own role (#1536). Each test plays one
/// order of the list, the change and their answers.
@MainActor
final class JoinDuringSyncTests: XCTestCase {
    private var dir: URL!
    private var account: AccountModel!
    private var store: Store!
    private let anna = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let praise = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    private let band = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let list = "GET churches"
    private let accept = "POST invites/K7Q4MD/accept"
    private var leave: String { "POST churches/\(newLife)/leave" }

    /// Anna is signed in and in two groups, New Life (open) and Praise Church. The server will let her into The Wanderers, and its list of
    /// her groups stays the one from before that.
    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-join-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        let user = #"{"ageConfirmed16":true,"displayName":"Anna","id":"\#(anna)"}"#
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"anna"}"#)
        StubServer.routes["GET me"] = (200, user)
        StubServer.routes[list] = (
            200, "[\(group(newLife, "New Life", kind: "church", role: "church_admin")),\(group(praise, "Praise Church", kind: "church", role: "church_admin"))]"
        )
        for (id, name, kind, role) in [
            (newLife, "New Life", "church", "church_admin"), (praise, "Praise Church", "church", "church_admin"), (band, "The Wanderers", "band", "member"),
        ] {
            StubServer.routes["GET churches/\(id)"] = (200, group(id, name, kind: kind, role: role))
            StubServer.routes["GET churches/\(id)/members"] = (
                200, #"[{"teamIDs":["\#(team)"],"role":"member","displayName":"Anna","userID":"\#(anna)","part":"Keys"}]"#
            )
            StubServer.routes["GET churches/\(id)/teams"] = (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(anna)"],"id":"\#(team)"}]"#)
            StubServer.routes["GET churches/\(id)/invites"] = (200, "[]")
            StubServer.routes["POST churches/\(id)/invites"] = (
                200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(team)"}"#
            )
        }
        StubServer.routes[accept] = (200, group(band, "The Wanderers", kind: "band", role: "member"))
        StubServer.routes["POST churches"] = (200, group(band, "The Wanderers", kind: "band", role: "church_admin"))
        StubServer.routes[leave] = (204, "")

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        store = Store(directory: dir)
        account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        await account.signInForTest(id: "anna", name: "Anna")
        XCTAssertEqual(names, ["New Life", "Praise Church"])
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func group(_ id: String, _ name: String, kind: String, role: String) -> String {
        #"{"name":"\#(name)","id":"\#(id)","role":"\#(role)","country":"NL","kind":"\#(kind)"}"#
    }

    private var names: Set<String> { Set(store.groups.map(\.church.name)) }

    /// Starts `work` and returns once its request for `key` waits for `StubServer.release`.
    private func holding(_ key: String, _ work: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
        StubServer.hold(key)
        let task = Task { await work() }
        await StubServer.waitUntilHeld(key)
        StubServer.stopHolding(key)
        return task
    }

    private func join() async {
        let joined = await account.join(code: "K7Q-4MD")
        XCTAssertTrue(joined, account.failure ?? "")
        XCTAssertEqual(names, ["New Life", "Praise Church", "The Wanderers"])
    }

    /// Anna leaves New Life, the open group, as the Leave sheet does.
    private func leaveNewLife() async {
        let left = await account.leaveChurch()
        XCTAssertTrue(left, account.failure ?? "")
        XCTAssertEqual(names, ["Praise Church"])
    }

    /// #1358: the sync asked for the list before the join. The next list was asked for after it, so that one does say who she is with.
    func testAGroupJoinedWhileAnOlderListIsOnItsWayStays() async {
        let refresh = await holding(list) { await self.account.refreshGroups() }
        await join()
        StubServer.release(list)
        await refresh.value
        XCTAssertEqual(names, ["New Life", "Praise Church", "The Wanderers"], "the list is older than the join")

        await account.refreshGroups()
        XCTAssertEqual(names, ["New Life", "Praise Church"], "a leader took her out of the band since")
    }

    /// #1358, "a group was joined or made": a band she starts is on no older list either.
    func testAGroupMadeWhileAnOlderListIsOnItsWayStays() async {
        let refresh = await holding(list) { await self.account.refreshGroups() }
        let made = await account.createBand(name: "The Wanderers", part: "Keys")
        XCTAssertTrue(made, account.failure ?? "")
        StubServer.release(list)
        await refresh.value
        XCTAssertEqual(names, ["New Life", "Praise Church", "The Wanderers"])
    }

    /// #1358 with the join on its way first: the server may answer the list before it takes the join, so a list asked for before the join
    /// is answered is an older one too.
    func testAGroupStaysWhenTheListWasAskedForWhileTheJoinWasOnItsWay() async {
        let joining = await holding(accept) { await self.join() }
        let refresh = await holding(list) { await self.account.refreshGroups() }
        StubServer.release(accept)
        await joining.value
        StubServer.release(list)
        await refresh.value
        XCTAssertEqual(names, ["New Life", "Praise Church", "The Wanderers"])
    }

    /// #1358 for the list the app asks for as it opens: she joins and goes back to the group she had open before that list comes.
    func testAGroupJoinedDuringTheLaunchRefreshStaysOnceAnotherGroupIsOpenAgain() async throws {
        let restore = await holding(list) { await self.account.restore() }
        await join()
        store.open(group: try XCTUnwrap(UUID(uuidString: newLife)))
        StubServer.release(list)
        await restore.value
        XCTAssertEqual(names, ["New Life", "Praise Church", "The Wanderers"])
        XCTAssertEqual(store.account?.church?.name, "New Life")
    }

    /// #1391: the sync asked for the list before she left. The next list was asked for after it, so a group on that one is hers again.
    func testAGroupLeftWhileAnOlderListIsOnItsWayStaysAway() async {
        let refresh = await holding(list) { await self.account.refreshGroups() }
        await leaveNewLife()
        StubServer.release(list)
        await refresh.value
        XCTAssertEqual(names, ["Praise Church"], "the list is older than the leave")

        await account.refreshGroups()
        XCTAssertEqual(names, ["New Life", "Praise Church"], "a leader added her again since")
    }

    /// #1391 with the leave on its way first: the server may answer the list before it takes the leave, so a list asked for before the
    /// leave is answered is an older one too.
    func testAGroupStaysAwayWhenTheListWasAskedForWhileTheLeaveWasOnItsWay() async {
        let leaving = await holding(leave) { await self.leaveNewLife() }
        let refresh = await holding(list) { await self.account.refreshGroups() }
        StubServer.release(leave)
        await leaving.value
        StubServer.release(list)
        await refresh.value
        XCTAssertEqual(names, ["Praise Church"])
    }

    /// Intent: "a late answer to a leave must not remove a group the person was taken out of and rejoined meanwhile". They are in it
    /// again with the code, or a leader added them and the list of groups brought it.
    func testALateAnswerToALeaveLeavesAGroupTheyAreInAgain() async {
        let both = StubServer.routes[list]
        StubServer.routes["POST invites/N3WL1F/accept"] = (200, group(newLife, "New Life", kind: "church", role: "church_admin"))
        for joinsHere in [true, false] {
            let leaving = await holding(leave) { _ = await self.account.leaveChurch() }
            StubServer.routes[list] = (200, "[\(group(praise, "Praise Church", kind: "church", role: "church_admin"))]")
            await account.refreshGroups()
            XCTAssertEqual(names, ["Praise Church"], "a leader took her out")
            StubServer.routes[list] = both
            if joinsHere { _ = await account.join(code: "N3W-L1F") } else { await account.refreshGroups() }
            XCTAssertEqual(names, ["New Life", "Praise Church"])

            StubServer.release(leave)
            await leaving.value
            XCTAssertEqual(names, ["New Life", "Praise Church"], joinsHere ? "she joined again since" : "a leader added her again since")
            store.open(group: UUID(uuidString: newLife)!)
        }
    }

    /// #1391 for the list the app asks for as it opens: she leaves the open group before that list comes.
    func testAGroupLeftDuringTheLaunchRefreshStaysAway() async {
        let restore = await holding(list) { await self.account.restore() }
        await leaveNewLife()
        StubServer.release(list)
        await restore.value
        XCTAssertEqual(names, ["Praise Church"])
        XCTAssertEqual(store.account?.church?.name, "Praise Church")
    }

    // MARK: What the person changed of the open group meanwhile

    /// Asks for the list as a full round does, makes the change, and lets the older list come after it.
    private func change(beforeAnOlderListComes change: () async -> Bool) async {
        let refresh = await holding(list) { await self.account.refreshGroups() }
        let changed = await change()
        XCTAssertTrue(changed, account.failure ?? "")
        StubServer.release(list)
        await refresh.value
    }

    func testANewNameStaysWhenAnOlderListComesAfterIt() async {
        StubServer.routes["PATCH churches/\(newLife)"] = (200, group(newLife, "New Life Church", kind: "church", role: "church_admin"))
        await change { await account.renameGroup(to: "New Life Church") }
        XCTAssertEqual(store.churchName, "New Life Church")
    }

    func testANewLookStaysWhenAnOlderListComesAfterIt() async throws {
        let id = try XCTUnwrap(UUID(uuidString: newLife))
        let look = GroupLook(icon: .dove, color: .sky)
        StubServer.routes["PUT churches/\(newLife)/look"] = (204, "")
        StubServer.routes[list] = (
            200, #"[{"name":"New Life","id":"\#(newLife)","role":"church_admin","country":"NL","kind":"church","icon":"church","color":"green"}]"#
        )
        await change { await account.setLook(look, for: id) }
        XCTAssertEqual(store.openLook, look)
    }

    func testAPersonWhoHandedTheGroupOverStaysALeaderWhenAnOlderListComesAfterIt() async {
        let ben = MemberDTO(userID: UUID(), displayName: "Ben", role: .member, teamIDs: [])
        StubServer.routes["POST churches/\(newLife)/transfer"] = (204, "")
        StubServer.routes["GET churches/\(newLife)"] = (200, group(newLife, "New Life", kind: "church", role: "leader"))
        await change { await account.handOver(to: ben) }
        XCTAssertEqual(store.account?.church?.role, .leader)
    }
}
