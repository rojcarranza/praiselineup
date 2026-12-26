import XCTest

@testable import Domain
@testable import PraiseLineup

/// A person joins or makes a group while the server's list of their groups is on its way, so the list is older than the group (#1358, and
/// the rule JoinedStays of `docs/state-machines/SessionGroups.tla`: "A group a person joined stays on the phone for as long as the server
/// has them in it"). Each test plays one order of the list, the join and their answers.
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
        for id in [newLife, praise, band] {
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
}
