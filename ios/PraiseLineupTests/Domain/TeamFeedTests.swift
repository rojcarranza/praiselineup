// the feed rules

import XCTest

@testable import PraiseLineup

/// Intent (captain's plan PRE-9, piece 4): report and block hide posts; joining with a 6-character code; who you are survives a
/// relaunch. Intent (PLS-7, the captain's words): "Post can be devotion or prayer or anything and announcement", with "No Pray button
/// and no expiry anywhere".
@MainActor
final class TeamFeedTests: XCTestCase {
    private var dir: URL!
    private let now = Date(timeIntervalSince1970: 1_761_739_200)  // 29 October 2025, 12:00 UTC

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-team-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func testAPostShowsInTheFeedAndStaysThereAfterAYear() {
        let store = ChurchStore(directory: dir)
        let post = store.post(.post, body: "Please pray for Thursday.", at: now.addingTimeInterval(-400 * 86_400), id: "p1")
        XCTAssertEqual(post.kind, .post)
        XCTAssertEqual(post.author, Identity.leader.name)
        XCTAssertFalse(post.pinned)
        XCTAssertEqual(store.feed().first { $0.id == "p1" }?.body, "Please pray for Thursday.", "a post 400 days old is still in the feed")
        XCTAssertEqual(ChurchStore(directory: dir).post("p1")?.kind, .post, "and after a relaunch")
    }

    /// Intent (the task's goal): "A member asks the leaders for a song with a 'Request a song' button, and leaders see the requests."
    func testASongRequestShowsInTheFeedAsARequestAndSurvivesARelaunch() {
        let store = ChurchStore(directory: dir)
        let request = store.post(.songRequest, body: "  Goodness of God, Bethel  ", at: now, id: "r1")
        XCTAssertEqual(request.kind, .songRequest)
        XCTAssertEqual(request.body, "Goodness of God, Bethel")
        XCTAssertFalse(request.pinned)
        XCTAssertEqual(store.feed().first { $0.id == "r1" }?.kind, .songRequest)
        XCTAssertEqual(ChurchStore(directory: dir).post("r1")?.kind, .songRequest, "and after a relaunch")
    }

    /// The server takes `post` and `announcement` only, so a request goes as a post whose words start with a marker and comes back as a request.
    func testASongRequestGoesToTheServerAsAPostAndComesBackAsARequest() {
        let sent = SongRequestWire.outgoing(.songRequest, body: "Goodness of God")
        XCTAssertEqual(sent.kind, "post")
        XCTAssertEqual(sent.body, "[song request] Goodness of God")
        let back = SongRequestWire.incoming(kind: sent.kind, body: sent.body)
        XCTAssertEqual(back.kind, .songRequest)
        XCTAssertEqual(back.body, "Goodness of God")

        let plain = SongRequestWire.outgoing(.post, body: "Hello")
        XCTAssertEqual(plain.kind, "post")
        XCTAssertEqual(plain.body, "Hello")
        XCTAssertEqual(SongRequestWire.incoming(kind: "post", body: "Hello").kind, .post)
        XCTAssertEqual(SongRequestWire.incoming(kind: "announcement", body: "[song request] x").kind, .announcement, "only a post can be a request")
        XCTAssertEqual(SongRequestWire.incoming(kind: "devotion", body: "Pray").kind, .post, "kinds from before generic posts still read as posts")
    }

    func testPinnedAnnouncementLeadsThenNewestFirst() {
        let store = ChurchStore(directory: dir)
        let today = Date()  // the sample posts are dated from when the store was made
        store.post(.post, body: "New thought.", at: today, id: "d1")
        let feed = store.feed()
        XCTAssertEqual(feed.first?.kind, .announcement)
        XCTAssertTrue(feed.first!.pinned)
        XCTAssertEqual(feed.dropFirst().first?.id, "d1", "the newest unpinned post comes right after the pinned one")
        XCTAssertEqual(store.post(.announcement, body: "Soundcheck at 9.", at: today, id: "a2").pinned, true)
    }

    /// The store the build before generic posts saved on a simulator, its three sample posts word for word, with a team tempo, a prayer
    /// request posted 400 days ago that would have expired, and the Pray tap and Keep switch left in the outbox. The store is read with
    /// `try?`, so one key it cannot read would lose everything on the device.
    func testAStoreSavedBeforeGenericPostsReadsEveryPostAsAPostAndKeepsTheVerse() throws {
        let saved = #"""
            {"customSongs":[],"memberName":"Anna Visser","prefs":{},"ready":[],"teamBpm":{"amazing-grace":76},
             "team":{"blocked":[],"posts":[
              {"author":"Anna Visser","body":"Run-through at 9:15 on Sunday. Ruth, the click is on in-ears this week.","createdAt":815346571.343091,"id":"sample-announcement","keep":false,"kind":"announcement","pinned":true,"praying":0},
              {"author":"Esther de Vries","body":"Please pray for my mum's surgery on Thursday.","createdAt":815339371.343091,"id":"sample-prayer","keep":false,"kind":"prayer","pinned":false,"praying":5},
              {"author":"Daniel Bakker","body":"A thought for this week as we learn Be Thou My Vision together.","createdAt":815256571.343091,"id":"sample-devotion","keep":false,"kind":"devotion","pinned":false,"praying":0,"verse":"“Behold, I am making all things new.” Revelation 21:5"},
              {"author":"Anna Visser","body":"Pray for our new bassist.","createdAt":780786571.343091,"expiresAt":783378571.343091,"id":"post-1A2B3C4D","keep":false,"kind":"prayer","pinned":false,"praying":0}
             ],"prayed":["sample-prayer"],"removed":[],"reported":[]},
             "sync":{"churchID":"E880D9ED-9385-4F35-9923-A58B20F4C554","outbox":[{"post":{"_0":"post-1A2B3C4D"}},{"praying":{"_0":"sample-prayer"}},{"keep":{"_0":"post-1A2B3C4D"}}],
              "songVersions":{},"readyMarks":{},"conflicts":[],"starters":[],"adopted":[]}}
            """#
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(saved.utf8).write(to: dir.appendingPathComponent("church.json"))

        let store = ChurchStore(directory: dir)
        XCTAssertEqual(store.state.teamBpm["amazing-grace"], 76, "the rest of the store is still there")
        XCTAssertEqual(
            store.feed().map(\.id), ["sample-announcement", "sample-prayer", "sample-devotion", "post-1A2B3C4D"],
            "nothing expired, the announcement still leads")
        XCTAssertEqual(store.feed().map(\.kind), [.announcement, .post, .post, .post], "a prayer request and a devotion are posts")
        XCTAssertEqual(store.post("sample-devotion")?.verse, "“Behold, I am making all things new.” Revelation 21:5")
        XCTAssertEqual(store.outbox, [.post("post-1A2B3C4D"), .praying("sample-prayer"), .keep("post-1A2B3C4D")])
        store.save()
        let resaved = try String(contentsOf: dir.appendingPathComponent("church.json"), encoding: .utf8)
        XCTAssertFalse(resaved.contains(#""kind":"prayer""#), "the next save writes a post")
    }

    func testReportRemoveAndBlockHidePosts() {
        let store = ChurchStore(directory: dir)
        let devotion = store.feed().first { $0.id == "sample-devotion" }!
        store.report(devotion.id)
        XCTAssertNil(store.feed().first { $0.id == devotion.id })
        XCTAssertEqual(store.reportedPosts.map(\.id), [devotion.id])
        store.dismissReport(devotion.id)
        XCTAssertNotNil(store.feed().first { $0.id == devotion.id })
        store.setBlocked(true, devotion.by)
        XCTAssertNil(store.feed().first { $0.author == devotion.author })
        XCTAssertTrue(ChurchStore(directory: dir).isBlocked(devotion.by), "blocking survives a relaunch")
        store.setBlocked(false, devotion.by)
        XCTAssertNotNil(store.feed().first { $0.id == devotion.id })
        store.remove(devotion.id)
        XCTAssertNil(ChurchStore(directory: dir).feed().first { $0.id == devotion.id })
    }

    func testInviteCodeTakesSixCharactersInTheDesignShape() {
        XCTAssertEqual(InviteCode.format("rvs4k2"), "RVS-4K2")
        XCTAssertEqual(InviteCode.format("RV"), "RV")
        XCTAssertEqual(InviteCode.format("rvs-4k2xyz"), "RVS-4K2", "no more than six characters")
        XCTAssertEqual(InviteCode.format("r v!s"), "RVS")
        XCTAssertTrue(InviteCode.isComplete("RVS-4K2"))
        XCTAssertFalse(InviteCode.isComplete("RVS-4K"))
    }

    /// Intent (PREB-21): the Join page's field takes its shape inside the keystroke, so it also places the caret. Without this,
    /// fixing a wrong character in the middle of a code would send the next key to the end of it.
    func testAnInviteCodeEditKeepsTheCaretAfterTheSameCharacters() {
        func edit(_ text: String, _ location: Int, _ length: Int, _ typed: String) -> (String, Int) {
            let result = InviteCode.edit(text, replacing: [NSRange(location: location, length: length)], with: typed)
            return (result.text, result.caret)
        }
        XCTAssertTrue(edit("", 0, 0, "r") == ("R", 1), "the first key, as typed")
        XCTAssertTrue(edit("RVS", 3, 0, "4") == ("RVS-4", 5), "the fourth key brings the hyphen and lands after it")
        XCTAssertTrue(edit("RVS-4", 4, 1, "") == ("RVS", 3), "deleting the fourth takes the hyphen with it")
        XCTAssertTrue(edit("RVS-4K2", 1, 1, "x") == ("RXS-4K2", 2), "replacing a character stays beside it")
        XCTAssertTrue(edit("RVS-4K2", 3, 1, "") == ("RVS-4K2", 3), "deleting the hyphen moves the caret past it")
        XCTAssertTrue(edit("RVS-4K2", 7, 0, "x") == ("RVS-4K2", 7), "a seventh key changes nothing")
        XCTAssertTrue(edit("", 0, 0, "rvs-4k2") == ("RVS-4K2", 7), "a pasted code takes the shape at once")
    }

    func testIdentityIsEmptyUntilFirstRunAndThenPersists() {
        let store = ChurchStore(directory: dir)
        XCTAssertNil(store.identity, "first run shows Welcome")
        XCTAssertEqual(store.me.name, Identity.leader.name, "until then the sample leader stands in")
        store.setIdentity(.member)
        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.identity?.name, "Daniel Bakker")
        XCTAssertEqual(again.me.name, "Daniel Bakker")
        XCTAssertFalse(again.isLeader)
        XCTAssertEqual(again.me.roleLabel, "Member")
    }

    func testTimeLabelsReadLikeTheDesign() {
        let post = { (ago: TimeInterval) in Post(id: "t", kind: .post, author: "x", body: "", createdAt: self.now.addingTimeInterval(-ago)) }
        XCTAssertEqual(post(10).timeLabel(now: now), "Now")
        XCTAssertEqual(post(12 * 60).timeLabel(now: now), "12m")
        XCTAssertEqual(post(3 * 3_600).timeLabel(now: now), "3h")
        XCTAssertEqual(post(26 * 3_600).timeLabel(now: now), "Yesterday")
        let weekday = post(3 * 86_400).timeLabel(now: now)
        XCTAssertFalse(weekday.isEmpty)
        XCTAssertFalse(weekday.contains("h"), "a few days ago shows the weekday: \(weekday)")
    }

    /// Intent (the design's Team feed, PRD 7.5): the sample posts read "1h", "3h" and "Yesterday". The bug: a devotion dated 26 hours back
    /// read a weekday from midnight to 2 AM, so the Team page's approved picture failed then. This checks an ordinary day: in the first
    /// hour after a spring-forward night the devotion reads "23h", because that yesterday was only 23 hours long and `Post.timeLabel`
    /// shows hours under 24.
    func testSampleFeedReadsLikeTheDesignAtAnyHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        for (hour, minute) in [(0, 0), (0, 30), (1, 59), (12, 0), (23, 59)] {
            let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: hour, minute: minute))!
            let labels = SampleTeam.posts(now: now, calendar: calendar).map { $0.timeLabel(now: now, calendar: calendar) }
            XCTAssertEqual(labels, ["1h", "3h", "Yesterday"], "at \(hour):\(minute)")
        }
    }
}
