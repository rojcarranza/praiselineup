import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 change 32, the captain's answer post_refused = marked): a post's way to the team is one value on the post. A post
/// deleted before it is sent never reaches the team; a post the server refuses stays on its author's feed, marked as not sent, with
/// Try again and Delete; and the post menu, which holds the id the post had when it opened, still deletes it after the send renames it.
@MainActor
final class PostDeliveryTests: SyncTestCase {
    private var postsPath: String { "churches/\(church)/teams/\(team)/posts" }
    private let serverID = "A1B2C3D4-0000-4000-8000-0000000000B1"

    private func postAnswer(_ body: String) -> String {
        #"{"id":"\#(serverID)","teamID":"\#(team)","kind":"post","authorID":"\#(me)","authorName":"Anna Probe","body":"\#(body)","pinned":false,"createdAt":"2026-11-19T09:00:00Z"}"#
    }

    /// The server accepts a post: it answers the send, and its feed now lists the post (a pull replaces the feed with the server's).
    private func accept(_ body: String) {
        SyncStub.routes["POST \(postsPath)"] = { _ in
            SyncStub.routes["GET \(self.postsPath)"] = { _ in (200, "[\(self.postAnswer(body))]") }
            return (200, self.postAnswer(body))
        }
    }

    private func sends() -> [SyncStub.Call] { SyncStub.log.filter { $0.key == "POST \(postsPath)" } }

    func testEachMoveTheCaptainDecidedLandsOnItsState() {
        XCTAssertEqual(PostDelivery.queued.after(.sendStarted), .sending)
        XCTAssertEqual(PostDelivery.sending.after(.accepted), .sent)
        XCTAssertEqual(PostDelivery.sending.after(.refused("Too long")), .refused("Too long"))
        XCTAssertEqual(PostDelivery.refused("Too long").after(.retried), .queued)
        XCTAssertEqual(PostDelivery.queued.after(.deleted), .withdrawn)
        XCTAssertEqual(PostDelivery.refused("x").after(.deleted), .withdrawn)
        XCTAssertEqual(PostDelivery.sending.after(.deleted), .sending, "a send on its way cannot be called back")
        XCTAssertEqual(PostDelivery.sent.after(.deleted), .sent, "a sent post is deleted on the server, not withdrawn")
    }

    func testAFeedSavedBeforeDeliveryReadsAServerIDAsSentAndALocalIDAsQueued() throws {
        let saved = #"{"id":"p1","kind":"post","author":"A","body":"b","createdAt":0,"pinned":false}"#
        XCTAssertEqual(try JSONDecoder().decode(Post.self, from: Data(saved.utf8)).deliveryState, .queued)
        XCTAssertEqual(try JSONDecoder().decode(Post.self, from: Data(saved.replacingOccurrences(of: "p1", with: serverID).utf8)).deliveryState, .sent)
    }

    func testAPostDeletedBeforeItIsSentNeverReachesTheServer() async {
        let (store, _, engine) = await signedIn()
        store.post(.post, body: "Gone before it goes", id: "local-1")
        XCTAssertEqual(Array(store.outbox), [.post("local-1")])
        store.remove("local-1")
        XCTAssertEqual(Array(store.outbox), [], "the queued send is taken back, and no delete is queued for a post the server never had")
        XCTAssertNil(store.post("local-1"))
        accept("Gone before it goes")
        await engine.syncNow()
        XCTAssertEqual(sends().count, 0, "teammates are never told")
    }

    func testARefusedPostStaysMarkedAndTryAgainSendsItOnce() async throws {
        let (store, _, engine) = await signedIn()
        SyncStub.routes["POST \(postsPath)"] = { _ in (422, #"{"error":true,"reason":"Too long"}"#) }
        store.post(.post, body: "A very long post", id: "local-2")
        await engine.syncNow()
        XCTAssertEqual(store.post("local-2")?.deliveryState, .refused("Too long"))
        XCTAssertEqual(store.feed().first { $0.id == "local-2" }?.deliveryState.refusal, "Too long", "still on its author's feed")
        XCTAssertEqual(Store(directory: dir).post("local-2")?.deliveryState, .refused("Too long"), "and after a relaunch")
        await engine.syncNow()
        XCTAssertEqual(sends().count, 1, "a refused post is not sent again by itself")

        accept("A very long post")
        store.retry("local-2")
        XCTAssertEqual(store.post("local-2")?.deliveryState, .queued)
        await engine.syncNow()
        XCTAssertNil(store.post("local-2"))
        XCTAssertEqual(store.post(serverID)?.deliveryState, .sent)
    }

    func testAPostWhoseSendWasStartedIsDeletedOnTheServerNotWithdrawn() async {
        let (store, _, engine) = await signedIn()
        SyncStub.offline = true
        store.post(.post, body: "Answer lost", id: "local-6")
        await engine.syncNow()
        SyncStub.offline = false
        store.remove("local-6")
        XCTAssertTrue(store.outbox.contains(.removePost("local-6")), "the server may hold it, so the delete goes after the send")
    }

    func testDeletingARefusedPostDropsItWithNothingToTheServer() async {
        let (store, _, engine) = await signedIn()
        SyncStub.routes["POST \(postsPath)"] = { _ in (422, #"{"error":true,"reason":"Too long"}"#) }
        store.post(.post, body: "Refused", id: "local-3")
        await engine.syncNow()
        SyncStub.log.removeAll()
        store.remove("local-3")
        XCTAssertNil(store.post("local-3"))
        XCTAssertEqual(Array(store.outbox), [])
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.filter { $0.key.hasPrefix("DELETE") }.isEmpty)
    }

    func testTheMenuOpenedBeforeTheSendStillDeletesThePostAfterTheSendRenamesIt() async {
        let (store, _, engine) = await signedIn()
        accept("Sent while the menu was open")
        SyncStub.routes["DELETE churches/\(church)/posts/\(serverID)"] = { _ in (204, "") }
        store.post(.post, body: "Sent while the menu was open", id: "local-4")
        await engine.syncNow()
        XCTAssertNotNil(store.post(serverID))
        store.remove("local-4")  // the id the menu held
        XCTAssertNil(store.feed().first { $0.id == serverID }, "the post leaves the feed")
        XCTAssertEqual(Array(store.outbox), [.removePost(serverID)])
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key.hasPrefix("DELETE") }.map(\.key), ["DELETE churches/\(church)/posts/\(serverID)"])
    }

    func testReportingByTheOldIDReportsTheRenamedPost() async {
        let (store, _, engine) = await signedIn()
        accept("x")
        store.post(.post, body: "x", id: "local-5")
        await engine.syncNow()
        store.report("local-5")
        XCTAssertEqual(Array(store.outbox), [.report(serverID)])
    }
}
