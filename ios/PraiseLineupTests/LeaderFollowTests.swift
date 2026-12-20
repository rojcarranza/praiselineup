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
        private var wait: TimeInterval = 0
        /// How long a send takes on the way to the server; one already sent still lands after the phone gave up on it.
        var sendTime: TimeInterval {
            get { lock.withLock { wait } }
            set { lock.withLock { wait = newValue } }
        }
        var position: LivePosition? {
            get { lock.withLock { held } }
            set { lock.withLock { held = newValue } }
        }
        var offline: Bool {
            get { lock.withLock { down } }
            set { lock.withLock { down = newValue } }
        }
        var sends: Int { lock.withLock { sentCount } }
        func send(_ position: LivePosition) async throws {
            let delay = sendTime
            if delay > 0 { await withCheckedContinuation { done in DispatchQueue.global().asyncAfter(deadline: .now() + delay) { done.resume() } } }
            try lock.withLock {
                if down { throw APIError(status: nil, message: "offline") }
                held = LivePosition(songID: position.songID, index: position.index, page: position.page, updatedAt: Date())
                sentCount += 1
            }
        }
        func read() async throws -> LivePosition? {
            try lock.withLock {
                if down { throw APIError(status: nil, message: "offline") }
                return held
            }
        }
    }

    private func here(_ session: StageSession) -> LivePosition { LivePosition(songID: songs[session.index], index: session.index, page: session.page) }

    /// Intent (PLS-886): a run on a passed date plays alone, so a leader practising never sends turns to the team.
    func testAPracticeRunNeverJoinsALeader() {
        let run = StageRun()
        run.start(dateID: "past", songIDs: songs, practice: true)
        run.joinLeader(LeaderFollow(role: .leader, link: Slot()))
        XCTAssertNil(run.follow)
        XCTAssertTrue(run.isPractice)
        run.exit()
        run.start(dateID: "next", songIDs: songs)
        run.joinLeader(LeaderFollow(role: .leader, link: Slot()))
        XCTAssertNotNil(run.follow, "a coming date still follows")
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
        XCTAssertNil(
            LeaderFollow.target(for: LivePosition(songID: "gone", index: 0, page: 0), songIDs: songs), "a song this phone does not have is not followed")
    }

    func testAPositionFromLastServiceIsNotFollowed() {
        let now = Date()
        let old = LivePosition(songID: "holy", index: 0, page: 0, updatedAt: now.addingTimeInterval(-LeaderFollow.freshFor - 60))
        XCTAssertNil(LeaderFollow.target(for: old, songIDs: songs, now: now))
        let fresh = LivePosition(songID: "holy", index: 0, page: 0, updatedAt: now.addingTimeInterval(-60))
        XCTAssertEqual(LeaderFollow.target(for: fresh, songIDs: songs, now: now)?.index, 0)
    }

    /// Intent (PLS-492 follow_page = keep-following): a page turned inside the leader's song keeps a teammate following; another song steps them out.
    func testATeammateWhoTurnsAPageInTheLeadersSongKeepsFollowingAndAnotherSongStepsThemOut() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "holy", index: 0, page: 0)
        let follow = LeaderFollow(role: .follower, link: slot)
        let session = StageSession(count: 4)
        session.pageCount = 3
        await follow.pollOnce(session, songIDs: songs)
        session.advance()
        follow.turned(here(session))
        XCTAssertTrue(follow.following, "a page inside the leader's song does not step them out")
        slot.position = LivePosition(songID: "holy", index: 0, page: 2)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.page, 2, "the leader's next page still moves them")
        session.go(to: 1)
        follow.turned(here(session))
        XCTAssertFalse(follow.following)
        slot.position = LivePosition(songID: "oceans", index: 2, page: 0)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.index, 1, "their own song stays where they put it")
        follow.rejoin()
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
        await leader.pollOnce(session, songIDs: songs)
        XCTAssertFalse(leader.live, "a leader whose turns do not reach the server shows no Leading the team")
        leader.turned(LivePosition(songID: "amazing", index: 1, page: 1))
        slot.offline = false
        await leader.settled()
        XCTAssertEqual(
            slot.position?.place, LivePosition(songID: "amazing", index: 1, page: 1), "a turn made offline reaches the server once the network is back")
        XCTAssertTrue(leader.live)
    }

    /// Intent (PLS-492 who_leads = first-leader): with nobody leading, a leader leads from the place stage mode opened on, and sends only real turns after that.
    func testALeaderWithNobodyLeadingLeadsAndSendsTheNewestTurnAndQueuesTheEndWhenTheSetEnds() async {
        let slot = Slot()
        nonisolated(unsafe) var ends = 0
        let leader = LeaderFollow(role: .leader, link: slot, queueEnd: { ends += 1 })
        let session = StageSession(count: 4)
        await leader.pollOnce(session, songIDs: songs)
        await leader.settled()
        XCTAssertEqual(slot.position?.place, LivePosition(songID: "holy", index: 0, page: 0))
        leader.turned(LivePosition(songID: "holy", index: 0, page: 1))
        leader.turned(LivePosition(songID: "holy", index: 0, page: 1))
        await leader.settled()
        XCTAssertEqual(slot.position?.place, LivePosition(songID: "holy", index: 0, page: 1))
        XCTAssertTrue(leader.isLeadingLive)
        XCTAssertEqual(ends, 0)
        leader.stop()
        for _ in 0..<50 where ends == 0 { await Task.yield() }
        XCTAssertEqual(ends, 1, "the end is queued like any change, not sent from here")
    }

    /// Intent (PLS-492 change 25): a second leader in stage mode follows the first and does not send the band back to song 1.
    func testASecondLeaderFollowsTheFirstAndSendsNothingUntilTheyTapLeadTheTeam() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "oceans", index: 2, page: 1)
        let second = LeaderFollow(role: .leader, link: slot)
        let session = StageSession(count: 4)
        await second.pollOnce(session, songIDs: songs)
        await second.settled()
        XCTAssertEqual(session.index, 2, "a later leader follows")
        XCTAssertTrue(second.following)
        XCTAssertTrue(second.canTakeLead)
        XCTAssertEqual(slot.sends, 0, "opening stage mode moves nobody")
        second.takeLead(session: session, songIDs: songs)
        await second.settled()
        XCTAssertEqual(slot.position?.place, LivePosition(songID: "oceans", index: 2, page: 1))
        XCTAssertTrue(second.isLeadingLive)
        XCTAssertFalse(second.canTakeLead)
    }

    /// Intent (PLS-492 change 25): a leader who leads steps back to following when another leader takes the lead, and their exit leaves that leader's place.
    func testALeaderWhoLeadsFollowsALaterLeaderWhoTookTheLead() async {
        let slot = Slot()
        nonisolated(unsafe) var ends = 0
        let first = LeaderFollow(role: .leader, link: slot, queueEnd: { ends += 1 })
        let session = StageSession(count: 4)
        await first.pollOnce(session, songIDs: songs)
        await first.settled()
        XCTAssertTrue(first.isLeadingLive)
        slot.position = LivePosition(songID: "oceans", index: 2, page: 0)
        await first.pollOnce(session, songIDs: songs)
        XCTAssertTrue(first.following)
        XCTAssertEqual(session.index, 2)
        first.stop()
        await Task.yield()
        XCTAssertEqual(ends, 0)
    }

    /// Intent (PLS-492 change 25): a leader who reopens stage mode before the end was sent is the same leader: the team keeps its place.
    func testALeaderWhoReopensBeforeTheEndWasSentTakesTheEndBackAndSendsNothing() async {
        let slot = Slot()
        slot.position = LivePosition(songID: "oceans", index: 2, page: 0)
        let again = LeaderFollow(role: .leader, link: slot, cancelEnd: { true })
        let session = StageSession(count: 4)
        await again.pollOnce(session, songIDs: songs)
        await again.settled()
        XCTAssertEqual(slot.sends, 0)
        XCTAssertEqual(slot.position?.songID, "oceans", "followers stay where the leader left them")
        XCTAssertEqual(session.index, 0, "and the leader is not moved to the old place either")
        again.turned(LivePosition(songID: "holy", index: 0, page: 1))
        await again.settled()
        XCTAssertEqual(slot.position?.place, LivePosition(songID: "holy", index: 0, page: 1))
    }

    func testALeaderWhoLeavesWhileATurnIsOnItsWayQueuesTheEndOnlyAfterItLanded() async throws {
        let slot = Slot()
        let session = StageSession(count: 4)
        nonisolated(unsafe) var heldWhenQueued: LivePosition?
        nonisolated(unsafe) var queued = false
        let leader = LeaderFollow(
            role: .leader, link: slot,
            queueEnd: {
                heldWhenQueued = slot.position
                queued = true
            })
        await leader.pollOnce(session, songIDs: songs)
        await leader.settled()
        slot.sendTime = 0.2
        leader.turned(LivePosition(songID: "holy", index: 0, page: 1))
        try await Task.sleep(for: .milliseconds(20))
        leader.stop()
        for _ in 0..<100 where !queued { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(queued)
        XCTAssertEqual(heldWhenQueued?.page, 1, "the end comes after the turn that was on its way")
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
        slot.position = nil
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertFalse(follow.live, "the leader ended the set")
        session.go(to: 1)
        follow.turned(here(session))
        XCTAssertFalse(follow.live, "no Rejoin once the leader has gone")
        slot.position = LivePosition(songID: "oceans", index: 2, page: 0)
        await follow.pollOnce(session, songIDs: songs)
        XCTAssertEqual(session.index, 2, "a leader who comes back is followed, though this person looked ahead before")
        XCTAssertTrue(follow.following)
    }

    func testATeammateNeverSends() async {
        let slot = Slot()
        let follower = LeaderFollow(role: .follower, link: slot)
        follower.turned(LivePosition(songID: "holy", index: 0, page: 0))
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
        SyncStub.routes["PUT \(path)"] = { data in
            body = data
            return (204, "")
        }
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

    /// Intent (PLS-492 change 25): the set's end is queued like any change, so it survives no network and a relaunch.
    func testTheSetsEndIsSentFromTheOutboxAndKeptWhileOffline() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.enqueue(.liveEnd(sunday))
        SyncStub.offline = true
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.liveEnd(sunday)], "no network keeps the end")
        XCTAssertEqual(ChurchStore(directory: dir).outbox, [.liveEnd(sunday)], "a relaunch still holds it")
        SyncStub.offline = false
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)/live"] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE churches/\(church)/sundays/\(sunday)/live" }.count, 1)
    }

    func testAnEndTheServerNoLongerNeedsIsDoneWithoutARefusalLine() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.enqueue(.liveEnd(sunday))
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)/live"] = { _ in (404, #"{"error":true,"reason":"Not found"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
    }

    func testANewRunTakesBackTheWaitingEndButNotOneAlreadyOnItsWay() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.enqueue(.liveEnd(sunday))
        XCTAssertTrue(store.cancel(.liveEnd(sunday)))
        XCTAssertEqual(store.outbox, [])
        XCTAssertFalse(store.cancel(.liveEnd(sunday)), "nothing waits")
        store.enqueue(.liveEnd(sunday))
        _ = store.beginSending()
        XCTAssertFalse(store.cancel(.liveEnd(sunday)), "the end on its way stays")
        XCTAssertEqual(store.outbox.sending, .liveEnd(sunday))
    }
}
