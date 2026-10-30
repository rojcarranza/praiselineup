import XCTest
@testable import PraiseEverywhere

/// Intent (captain's plan PRE-9, piece 4): "a new prayer request shows in the feed with its expiry date, and Pray
/// changes the count"; prayer requests expire after 30 days unless kept; report and block hide posts; joining with a
/// 6-character code; who you are survives a relaunch.
@MainActor
final class TeamFeedTests: XCTestCase {
    private var dir: URL!
    private let now = Date(timeIntervalSince1970: 1_761_739_200) // 29 October 2025, 12:00 UTC

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-team-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func testNewPrayerRequestShowsWithItsExpiryAndLeavesAfterThirtyDays() {
        let store = ChurchStore(directory: dir)
        let post = store.post(.prayer, body: "Please pray for Thursday.", at: now, id: "p1")
        XCTAssertEqual(store.feed(at: now).first { $0.id == "p1" }?.body, "Please pray for Thursday.")
        XCTAssertEqual(post.expiresAt, now.addingTimeInterval(30 * 86_400))
        XCTAssertEqual(post.author, Identity.leader.name)
        XCTAssertEqual(post.expiryLabel?.hasPrefix("Expires "), true, post.expiryLabel ?? "nil")
        XCTAssertNotNil(store.feed(at: now.addingTimeInterval(29 * 86_400)).first { $0.id == "p1" }, "still there on day 29")
        XCTAssertNil(store.feed(at: now.addingTimeInterval(31 * 86_400)).first { $0.id == "p1" }, "gone on day 31")
    }

    func testKeptPrayerRequestNeverExpires() {
        let store = ChurchStore(directory: dir)
        let post = store.post(.prayer, body: "Ongoing.", keep: true, at: now, id: "p2")
        XCTAssertNil(post.expiresAt)
        XCTAssertEqual(post.expiryLabel, "Kept")
        XCTAssertNotNil(store.feed(at: now.addingTimeInterval(400 * 86_400)).first { $0.id == "p2" })
        store.setKeep(false, for: "p2")
        XCTAssertNil(store.feed(at: now.addingTimeInterval(400 * 86_400)).first { $0.id == "p2" })
    }

    func testPrayChangesTheCountAndSurvivesARelaunch() {
        let store = ChurchStore(directory: dir)
        let esther = store.feed(at: .now).first { $0.kind == .prayer }!
        XCTAssertEqual(store.prayingCount(esther), 5, "the sample request starts with five")
        store.setPrayed(true, for: esther.id)
        XCTAssertEqual(store.prayingCount(esther), 6)
        XCTAssertTrue(store.isPrayed(esther.id))
        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.prayingCount(esther), 6)
        again.setPrayed(false, for: esther.id)
        XCTAssertEqual(again.prayingCount(esther), 5)
    }

    func testPinnedAnnouncementLeadsThenNewestFirst() {
        let store = ChurchStore(directory: dir)
        let today = Date() // the sample posts are dated from when the store was made
        store.post(.devotion, body: "New thought.", at: today, id: "d1")
        let feed = store.feed(at: today)
        XCTAssertEqual(feed.first?.kind, .announcement)
        XCTAssertTrue(feed.first!.pinned)
        XCTAssertEqual(feed.dropFirst().first?.id, "d1", "the newest unpinned post comes right after the pinned one")
        XCTAssertEqual(store.post(.announcement, body: "Soundcheck at 9.", at: today, id: "a2").pinned, true)
        XCTAssertFalse(store.post(.devotion, body: "x", keep: true, at: today, id: "d2").keep, "keep applies to prayer requests only")
    }

    func testReportRemoveAndBlockHidePosts() {
        let store = ChurchStore(directory: dir)
        let devotion = store.feed(at: .now).first { $0.kind == .devotion }!
        store.report(devotion.id)
        XCTAssertNil(store.feed(at: .now).first { $0.id == devotion.id })
        XCTAssertEqual(store.reportedPosts.map(\.id), [devotion.id])
        store.dismissReport(devotion.id)
        XCTAssertNotNil(store.feed(at: .now).first { $0.id == devotion.id })
        store.setBlocked(true, devotion.author)
        XCTAssertNil(store.feed(at: .now).first { $0.author == devotion.author })
        XCTAssertTrue(ChurchStore(directory: dir).isBlocked(devotion.author), "blocking survives a relaunch")
        store.setBlocked(false, devotion.author)
        XCTAssertNotNil(store.feed(at: .now).first { $0.id == devotion.id })
        store.remove(devotion.id)
        XCTAssertNil(ChurchStore(directory: dir).feed(at: .now).first { $0.id == devotion.id })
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
        let post = { (ago: TimeInterval) in Post(id: "t", kind: .devotion, author: "x", body: "", createdAt: self.now.addingTimeInterval(-ago)) }
        XCTAssertEqual(post(10).timeLabel(now: now), "Now")
        XCTAssertEqual(post(12 * 60).timeLabel(now: now), "12m")
        XCTAssertEqual(post(3 * 3_600).timeLabel(now: now), "3h")
        XCTAssertEqual(post(26 * 3_600).timeLabel(now: now), "Yesterday")
        let weekday = post(3 * 86_400).timeLabel(now: now)
        XCTAssertFalse(weekday.isEmpty); XCTAssertFalse(weekday.contains("h"), "a few days ago shows the weekday: \(weekday)")
    }
}
