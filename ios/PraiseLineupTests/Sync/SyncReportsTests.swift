// `SyncReportsTests` (a leader's full sync lists every open report the server holds, one post a row and none for a
// post removed since; Keep and Remove send each report on the post as resolved and Remove deletes the post; a kept
// report stays off the list while its resolve waits to be sent)

import XCTest

@testable import PraiseLineup

/// Intent (PRD 6.1 G: a reported post "appears in the leader's review list"; PLS-352): a leader's Members page lists every open report
/// the server holds for the group, Keep resolves it on the server and Remove deletes the post. The server is replaced by the answers a
/// local server gave on 12 November 2026: Daniel's amp sale reported by two people, his swap request
/// reported by one, and an old note of his that was reported and that he removed since. The round trip with three people is `SyncLiveTests`.
@MainActor
final class SyncReportsTests: SyncTestCase {
    private let ampPost = "09A33594-36A2-490D-832F-8DBDA483341C"
    private let swapPost = "445A7BDE-E5F5-4C84-843A-DB1192415447"
    private let swapReport = "0BBC4A10-A413-4B70-BFE1-A6422AE1E6D8"
    private let ampReports = ["D6774A9F-80DA-41FF-83F3-FA2C28B7FBDE", "C28FBBEE-7040-455B-99A6-2011BA9A3E1D"]
    private let amp = "Selling my old amp, message me for a price."
    private let swap = "Who can swap Sunday with me? I am away."

    /// `GET churches/{id}/reports` as the local server answered it, oldest report first.
    private let answer =
        #"[{"authorID":"6FF2B07B-66AE-445F-B469-FA5BCB24B60C","createdAt":"2026-11-12T18:32:35Z","id":"C01BFCA1-A8C9-4ED1-A949-1F2C43B0537E","postBody":"","authorName":"Daniel Bakker","postRemoved":true,"reporterID":"1F12A679-47B8-4EE5-B991-3E16ACA2806F","reason":"","postID":"E10B86C5-6DFE-4D5E-9F14-03C238FC6EB8","postKind":"post","status":"open"},{"authorID":"6FF2B07B-66AE-445F-B469-FA5BCB24B60C","createdAt":"2026-11-12T18:32:35Z","id":"D6774A9F-80DA-41FF-83F3-FA2C28B7FBDE","postBody":"Selling my old amp, message me for a price.","authorName":"Daniel Bakker","postRemoved":false,"reporterID":"1F12A679-47B8-4EE5-B991-3E16ACA2806F","reason":"","postID":"09A33594-36A2-490D-832F-8DBDA483341C","postKind":"post","status":"open"},{"authorID":"6FF2B07B-66AE-445F-B469-FA5BCB24B60C","createdAt":"2026-11-12T18:32:35Z","id":"C28FBBEE-7040-455B-99A6-2011BA9A3E1D","postBody":"Selling my old amp, message me for a price.","authorName":"Daniel Bakker","postRemoved":false,"reporterID":"140EF42A-F141-4A28-B4B6-CBF6C239855C","reason":"","postID":"09A33594-36A2-490D-832F-8DBDA483341C","postKind":"post","status":"open"},{"authorID":"6FF2B07B-66AE-445F-B469-FA5BCB24B60C","createdAt":"2026-11-12T18:32:35Z","id":"0BBC4A10-A413-4B70-BFE1-A6422AE1E6D8","postBody":"Who can swap Sunday with me? I am away.","authorName":"Daniel Bakker","postRemoved":false,"reporterID":"1F12A679-47B8-4EE5-B991-3E16ACA2806F","reason":"","postID":"445A7BDE-E5F5-4C84-843A-DB1192415447","postKind":"post","status":"open"}]"#

    /// A server holding those reports: a resolve takes one off its open list and answers it resolved, as the local server did; deleting
    /// a post empties its words and marks its reports, as the server's `removePost` does.
    private func stubReports() {
        nonisolated(unsafe) var open = try! JSONSerialization.jsonObject(with: Data(answer.utf8)) as! [[String: Any]]
        func json(_ value: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self) }
        SyncStub.routes["GET churches/\(church)/reports"] = { _ in (200, json(open)) }
        for report in open {
            let id = report["id"] as! String
            SyncStub.routes["PATCH churches/\(church)/reports/\(id)"] = { _ in
                guard let i = open.firstIndex(where: { $0["id"] as? String == id }) else { return (404, #"{"error":true,"reason":"Not Found"}"#) }
                var resolved = open.remove(at: i)
                resolved["status"] = "resolved"
                return (200, json(resolved))
            }
        }
        for post in [ampPost, swapPost] {
            SyncStub.routes["DELETE churches/\(church)/posts/\(post)"] = { _ in
                for i in open.indices where open[i]["postID"] as? String == post {
                    open[i]["postBody"] = ""
                    open[i]["postRemoved"] = true
                }
                return (204, "")
            }
        }
    }

    func testALeadersSyncListsEveryOpenReportOnTheServerOnePostARow() async {
        let (store, _, engine) = await signedIn(role: "leader")
        stubReports()
        XCTAssertEqual(store.reportedPosts, [], "nothing was reported on this phone")
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        let listed = store.reportedPosts
        XCTAssertEqual(listed.map(\.body), [swap, amp], "newest report first; the amp sale two people reported is one row; the removed note is not listed")
        XCTAssertEqual(listed.map(\.id), [swapPost, ampPost])
        XCTAssertEqual(listed.map(\.author), ["Daniel Bakker", "Daniel Bakker"])
        XCTAssertEqual(listed.map(\.kind), [.post, .post])
        XCTAssertEqual(ChurchStore(directory: dir).reportedPosts.map(\.body), [swap, amp], "the list is there after a relaunch, offline")
    }

    func testKeepResolvesEveryReportOnThePostAndRemoveDeletesThePostOnTheServer() async {
        let (store, _, engine) = await signedIn(role: "leader")
        stubReports()
        await engine.syncNow()

        store.dismissReport(swapPost)
        XCTAssertEqual(store.reportedPosts.map(\.body), [amp], "Keep takes it off the list at once")
        store.remove(ampPost)
        XCTAssertEqual(store.reportedPosts, [], "and Remove too")
        XCTAssertEqual(Array(store.outbox), [.resolveReport(swapReport), .removePost(ampPost)] + ampReports.map { .resolveReport($0) })

        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
        let sent = SyncStub.log.filter { $0.key.hasPrefix("PATCH") || $0.key.hasPrefix("DELETE") }
        XCTAssertEqual(
            sent.map(\.key),
            ["PATCH churches/\(church)/reports/\(swapReport)", "DELETE churches/\(church)/posts/\(ampPost)"]
                + ampReports.map { "PATCH churches/\(church)/reports/\($0)" })
        for patch in sent where patch.key.hasPrefix("PATCH") {
            XCTAssertEqual(try? JSONSerialization.jsonObject(with: patch.body) as? [String: String], ["status": "resolved"])
        }
        XCTAssertEqual(store.reportedPosts, [], "the server's list after the decisions has only the removed note, which is not listed")
    }

    /// A pull answered before a Keep reached the server must not bring the report back: the answer left the server before the decision.
    func testAKeptReportStaysOffTheListWhileItsResolveWaitsToBeSent() async throws {
        let (store, _, engine) = await signedIn(role: "leader")
        stubReports()
        await engine.syncNow()

        SyncStub.offline = true
        store.dismissReport(swapPost)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.resolveReport(swapReport)], "offline keeps the decision")
        let earlier = try XCTUnwrap(APIClient.decode([ReportDTO].self, from: Data(answer.utf8)))
        store.applyReports(earlier)
        XCTAssertEqual(store.reportedPosts.map(\.body), [amp])
        XCTAssertEqual(ChurchStore(directory: dir).reportedPosts.map(\.body), [amp], "and a relaunch keeps it")

        SyncStub.offline = false
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.reportedPosts.map(\.body), [amp], "the server no longer lists it")
    }
}
