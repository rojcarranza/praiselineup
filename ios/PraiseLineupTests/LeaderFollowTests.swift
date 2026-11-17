import XCTest
@testable import PraiseLineup

/// Intent (PRD 6.3, PLS-304): "during a service, the leader's page turns in stage mode move every teammate's stage mode to the same song
/// and page, and stage mode still works offline". The server is replaced by a one-slot link that holds what the leader sent last, in the
/// shape the live route answers; the route itself is the backend's, so `ServerLiveLink` is checked against the app's stub server.
@MainActor
final class LeaderFollowTests: SyncTestCase {
    private let songs = ["holy", "amazing", "oceans", "amazing"]

    /// The server's one live position, or a phone with no network.
    private final class Slot: LiveLink, @unchecked Sendable {
        private let lock = NSLock()
        private var held: LivePosition?
        private var down = false
        private var sentCount = 0
        private var ended = false
        private var wait: TimeInterval = 0
        /// How long a send takes on the way to the server; one already sent still lands after the phone gave up on it.
        var sendTime: TimeInterval { get { lock.withLock { wait } } set { lock.withLock { wait = newValue } } }
        var position: LivePosition? { get { lock.withLock { held } } set { lock.withLock { held = newValue } } }
        var offline: Bool { get { lock.withLock { down } } set { lock.withLock { down = newValue } } }
        var sends: Int { lock.withLock { sentCount } }
        var isEnded: Bool { lock.withLock { ended } }
        func send(_ position: LivePosition) async throws {
            let delay = sendTime
            if delay > 0 { await withCheckedContinuation { done in DispatchQueue.global().asyncAfter(deadline: .now() + delay) { done.resume() } } }
            try lock.withLock { if down { throw APIError(status: nil, message: "offline") }; held = position; sentCount += 1 }
        }
        func read() async throws -> LivePosition? {
            try lock.withLock { if down { throw APIError(status: nil, message: "offline") }; return held }
        }
        func end() async { lock.withLock { ended = true; held = nil } }
    }

    func testATeammateMovesToTheLeadersSongAndPage() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "oceans", index: 2, page: 1)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.index, 2)
        XCTAssertEqual(session.page, 1)
        XCTAssertTrue(follow.live)
        XCTAssertEqual(session.moves, 0, "the leader's turn is not this person's own")
    }

    func testASongThatStandsTwiceFollowsTheCopyNearestTheLeaders() {
        let place = LeaderFollow.target(for: LivePosition(songID: "amazing", index: 3, page: 0), songIDs: songs)
        XCTAssertEqual(place?.index, 3)
        let moved = LeaderFollow.target(for: LivePosition(songID: "amazing", index: 2, page: 2), songIDs: songs)
        XCTAssertEqual(moved?.index, 1, "the lineup changed here: the nearer copy, the earlier when two are as near")
        XCTAssertEqual(moved?.page, 2)
        XCTAssertNil(LeaderFollow.target(for: LivePosition(songID: "gone", index: 0, page: 0), songIDs: songs), "a song this phone does not have is not followed")
    }

    func testAPositionFromLastServiceIsNotFollowed() {
        let now = Date()
        let old = LivePosition(songID: "holy", index: 0, page: 0, updatedAt: now.addingTimeInterval(-LeaderFollow.freshFor - 60))
        XCTAssertNil(LeaderFollow.target(for: old, songIDs: songs, now: now))
        let fresh = LivePosition(songID: "holy", index: 0, page: 0, updatedAt: now.addingTimeInterval(-60))
        XCTAssertEqual(LeaderFollow.target(for: fresh, songIDs: songs, now: now)?.index, 0)
    }

    func testATeammateWhoTurnsAPageThemselvesStopsFollowingUntilTheyRejoin() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "holy", index: 0, page: 0)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        await follow.pollOnce(session, songIDs: songs)
        session.go(to: 1)
        slot.position = LivePosition(songID: "oceans", index: 2, page: 0)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertFalse(follow.following)
        XCTAssertEqual(session.index, 1, "their own turn stays where they put it")
        follow.rejoin(session)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertTrue(follow.following)
        XCTAssertEqual(session.index, 2, "rejoining brings them to the leader's place")
    }

    func testAPageBeyondThePagesThisPhoneHasStaysOnItsLastPage() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "holy", index: 0, page: 3)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        session.pageCount = 2
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.page, 1)
    }

    func testAJumpToAnotherCopyOfTheSameSongStaysWithinThePagesThisPhoneHas() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "amazing", index: 3, page: 3)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4, start: 1)
        session.pageCount = 2
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.index, 3)
        XCTAssertEqual(session.page, 1, "the copy has the same fit, so no new fit trims the page: the jump does")
    }

    func testAPhoneWithNoNetworkKeepsPlayingFromItsOwnStore() async {
        let slot = Slot()
        slot.offline = true
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.index, 0)
        XCTAssertFalse(follow.live, "nothing is shown until the server has answered")
        session.advance()
        XCTAssertEqual(session.index, 1, "the pedal still turns the song")
        let leader = LeaderFollow(role: .leader, link: slot, interval: .milliseconds(5))
        leader.leaderMoved(LivePosition(songID: "amazing", index: 1, page: 0))
        slot.offline = false
        await leader.settled()
        XCTAssertEqual(slot.position?.songID, "amazing", "a turn made offline reaches the server once the network is back")
    }

    func testALeaderSendsTheNewestPositionAndTellsTheServerWhenTheSetEnds() async {
        let slot = Slot()
        let leader = LeaderFollow(role: .leader, link: slot)
        leader.leaderMoved(LivePosition(songID: "holy", index: 0, page: 0))
        leader.leaderMoved(LivePosition(songID: "holy", index: 0, page: 1))
        leader.leaderMoved(LivePosition(songID: "holy", index: 0, page: 1))
        await leader.settled()
        XCTAssertEqual(slot.position, LivePosition(songID: "holy", index: 0, page: 1))
        XCTAssertTrue(leader.live)
        leader.stop()
        for _ in 0..<50 where !slot.isEnded { await Task.yield() }
        XCTAssertTrue(slot.isEnded)
        XCTAssertNil(slot.position)
    }

    func testALeaderWhoLeavesWhileATurnIsOnItsWayLeavesNoPositionBehind() async throws {
        let slot = Slot()
        slot.sendTime = 0.2
        let leader = LeaderFollow(role: .leader, link: slot)
        leader.leaderMoved(LivePosition(songID: "holy", index: 0, page: 1))
        try await Task.sleep(for: .milliseconds(20))
        leader.stop()
        for _ in 0..<100 where !slot.isEnded { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(slot.isEnded, "the set's end reaches the server though no turn had been accepted yet")
        XCTAssertNil(slot.position, "the end lands after the turn that was on its way, so teammates find no leader")
    }

    func testTheLeadersSignGoesWhenTheLeaderEndsTheSetButNotWhenTheNetworkDrops() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "holy", index: 0, page: 0)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertTrue(follow.live)
        slot.offline = true
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertTrue(follow.live, "a phone that lost the network still has its leader")
        slot.offline = false
        await slot.end()
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertFalse(follow.live, "the leader ended the set")
        session.go(to: 1)
        slot.position = LivePosition(songID: "holy", index: 0, page: 0)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertFalse(follow.following)
        XCTAssertTrue(follow.live, "a teammate who stepped out still sees a leader to rejoin")
        slot.position = nil
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertFalse(follow.live, "and no Rejoin once the leader has gone")
    }

    func testATeammateNeverSends() async {
        let slot = Slot()
        let follower = LeaderFollow(role: .follower, link: slot)
        follower.leaderMoved(LivePosition(songID: "holy", index: 0, page: 0))
        await follower.settled()
        XCTAssertEqual(slot.sends, 0)
    }

    func testTheServerLinkSendsAndReadsThePositionAndAnswers404AsNoLeader() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let api = APIClient(baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config), token: { "tok" })
        let path = "churches/\(church)/sundays/\(sunday)/live"
        let link = ServerLiveLink(api: api, path: path)
        let none = try await link.read()
        XCTAssertNil(none, "a server without the route, or without a leader, is nobody to follow")
        nonisolated(unsafe) var body: Data?
        SyncStub.routes["PUT \(path)"] = { data in body = data; return (204, "") }
        SyncStub.routes["GET \(path)"] = { _ in (200, #"{"songID":"holy","index":0,"page":2,"updatedAt":"2026-11-17T10:00:00Z"}"#) }
        try await link.send(LivePosition(songID: "holy", index: 0, page: 2))
        let sent = try JSONSerialization.jsonObject(with: XCTUnwrap(body)) as? [String: Any]
        XCTAssertEqual(sent?["songID"] as? String, "holy")
        XCTAssertEqual(sent?["page"] as? Int, 2)
        XCTAssertNil(sent?["updatedAt"], "the server stamps the time, not the phone")
        let read = try await link.read()
        XCTAssertEqual(read?.page, 2)
        XCTAssertNotNil(read?.updatedAt)
    }
}
