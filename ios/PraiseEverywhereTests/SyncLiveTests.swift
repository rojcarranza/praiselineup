import XCTest
@testable import PraiseEverywhere

/// Intent (captain's backend plan, piece 6): with two people online, a ready mark reaches the leader and a published lineup reaches the
/// member. This runs the real app code (store, outbox, engine) for a leader and a member against the live test server; it is skipped
/// when the server cannot be reached, and each run uses its own people and church.
@MainActor
final class SyncLiveTests: XCTestCase {
    private struct Person {
        var store: ChurchStore
        var account: AccountModel
        var engine: SyncEngine
    }

    private var dirs: [URL] = []
    override func tearDown() async throws { dirs.forEach { try? FileManager.default.removeItem(at: $0) } }

    private func person(_ tag: String) -> Person {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-live-\(UUID().uuidString)", isDirectory: true)
        dirs.append(dir)
        let store = ChurchStore(directory: dir)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: ServerConfig.testServer)
        return Person(store: store, account: account, engine: SyncEngine(store: store, account: account))
    }

    func testALeadersPublishedLineupReachesAMemberAndTheirReadyMarksAndPostsComeBack() async throws {
        var health = URLRequest(url: ServerConfig.testServer.appendingPathComponent("health"), timeoutInterval: 25)
        health.httpMethod = "GET"
        guard let (_, response) = try? await URLSession.shared.data(for: health), (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw XCTSkip("The test server cannot be reached.")
        }
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader"), member = person("member")

        await leader.account.signInForTest(id: "sync-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createChurch(name: "Sync check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        leader.account.finishInviting()
        await leader.engine.syncNow()

        // The leader builds this Sunday offline-first: a lineup of two starter hymns, a script note, published.
        let sunday = leader.store.thisSunday.id
        var lineup = Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace", bpm: 66)])
        lineup.scriptNote = "Pray after the second song"
        leader.store.saveLineup(lineup, for: sunday, publish: true)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        XCTAssertTrue(ChurchState.isServerID(leader.store.thisSunday.id))
        XCTAssertEqual(leader.store.thisSunday.lineup, .published)

        // The member joins by the leader's code and sees the lineup after one sync.
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "sync-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        XCTAssertEqual(member.store.thisSunday.id, leader.store.thisSunday.id)
        XCTAssertEqual(member.store.lineup.map(\.title), ["Holy, Holy, Holy", "Amazing Grace"])
        XCTAssertEqual(member.store.lineup.last?.bpm, 66, "the lineup's own tempo came with it")
        XCTAssertEqual(member.store.lineup(for: member.store.thisSunday.id).scriptNote, "Pray after the second song")
        XCTAssertEqual(member.store.song(member.store.lineup[0].id)?.title, "Holy, Holy, Holy")

        // The member marks both songs ready; the leader sees that after their next sync.
        let ids = member.store.lineup.map(\.id)
        ids.forEach { member.store.setReady(true, for: $0) }
        await member.engine.syncNow()
        XCTAssertEqual(member.store.outbox, [])
        await leader.engine.syncNow()
        let dan = try XCTUnwrap(leader.store.people.first { $0.name == "Dan Member" })
        XCTAssertTrue(leader.store.isTeammateReady(dan))

        // A prayer request goes the other way, and so does a tap on Pray.
        let post = member.store.post(.prayer, body: "Pray for the service")
        await member.engine.syncNow()
        await leader.engine.syncNow()
        let seen = try XCTUnwrap(leader.store.feed().first { $0.body == "Pray for the service" },
                                 "member refusal: \(member.store.lastRefusal ?? "none"), member status: \(member.engine.status), member outbox: \(member.store.outbox), leader feed: \(leader.store.team.posts.count), status \(leader.engine.status)")
        XCTAssertEqual(seen.author, "Dan Member")
        XCTAssertNotEqual(seen.id, post.id, "the member's local id became the server's")
        leader.store.setPrayed(true, for: seen.id)
        await leader.engine.syncNow()
        await member.engine.syncNow()
        XCTAssertEqual(member.store.prayingCount(try XCTUnwrap(member.store.feed().first)), 1)

        _ = await member.account.deleteAccount()
    }
}
