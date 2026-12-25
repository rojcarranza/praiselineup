import XCTest

@testable import PraiseLineup

/// Intent (PLS-492 change 25, the captain's answers who_leads = first-leader and follow_page = keep-following): `FollowState` decides who
/// leads and who follows with no network and no clock. Only the moves the captain decided are pinned.
final class FollowStateTests: XCTestCase {
    private let holy = LivePosition(songID: "holy", index: 0, page: 0)
    private let oceans = LivePosition(songID: "oceans", index: 2, page: 1)

    private func run(_ role: FollowState.Role, _ events: [FollowState.Event]) -> (FollowState, [FollowState.Effect]) {
        var state = FollowState(role: role)
        var effects: [FollowState.Effect] = []
        for event in events { effects += state.handle(event) }
        return (state, effects)
    }

    func testTheFirstLeaderInLeadsFromWhereStageModeOpened() {
        let (state, effects) = run(.leader, [.read(.nobody(here: holy))])
        XCTAssertEqual(state.phase, .leadingOffline, "leading, until a send has reached the server")
        XCTAssertEqual(effects, [.send(holy)])
        var accepted = state
        _ = accepted.handle(.sendAccepted(holy))
        XCTAssertEqual(accepted.phase, .leading)
        XCTAssertTrue(accepted.isLive)
    }

    func testALaterLeaderFollowsAndSendsNothingUntilTheyTakeTheLead() {
        var (state, effects) = run(.leader, [.read(.leader(oceans, index: 2, page: 1))])
        XCTAssertEqual(state.phase, .following)
        XCTAssertEqual(effects, [.jump(index: 2, page: 1)])
        XCTAssertTrue(state.canTakeLead)
        XCTAssertEqual(state.handle(.turned(holy)), [], "a page turn inside a follow sends nothing")
        XCTAssertEqual(state.handle(.takeLead(here: holy)), [.send(holy)])
        XCTAssertTrue(state.isLeading)
    }

    func testATeammateCannotTakeTheLead() {
        var (state, _) = run(.follower, [.read(.leader(oceans, index: 2, page: 1))])
        XCTAssertFalse(state.canTakeLead)
        XCTAssertEqual(state.handle(.takeLead(here: holy)), [])
        XCTAssertEqual(state.phase, .following)
    }

    func testAPageInTheLeadersSongKeepsFollowingAndAnotherSongStepsOut() {
        var (state, _) = run(.follower, [.read(.leader(oceans, index: 2, page: 1))])
        XCTAssertEqual(state.handle(.turned(LivePosition(songID: "oceans", index: 2, page: 3))), [])
        XCTAssertEqual(state.phase, .following)
        _ = state.handle(.turned(holy))
        XCTAssertEqual(state.phase, .steppedOut)
        XCTAssertEqual(state.handle(.read(.leader(LivePosition(songID: "oceans", index: 2, page: 2), index: 2, page: 2))), [], "stepped out stays put")
        _ = state.handle(.rejoin)
        XCTAssertEqual(state.handle(.read(.leader(oceans, index: 2, page: 1))), [.jump(index: 2, page: 1)])
        XCTAssertEqual(state.phase, .following)
    }

    func testTheSamePositionIsNotAppliedTwice() {
        var (state, _) = run(.follower, [.read(.leader(oceans, index: 2, page: 1))])
        XCTAssertEqual(state.handle(.read(.leader(oceans, index: 2, page: 1))), [])
    }

    func testNobodyToStepOutOfBeforeALeaderIsThere() {
        var (state, _) = run(.follower, [.read(.nobody(here: holy))])
        XCTAssertEqual(state.phase, .leaderGone)
        _ = state.handle(.turned(oceans))
        XCTAssertEqual(state.phase, .leaderGone)
        XCTAssertEqual(state.handle(.read(.leader(oceans, index: 2, page: 1))), [.jump(index: 2, page: 1)])
        XCTAssertEqual(state.phase, .following)
    }

    func testAFailedAskKeepsATeammatesLeaderButALeaderLeadsFromTheirNextTurn() {
        var (state, _) = run(.follower, [.read(.leader(oceans, index: 2, page: 1)), .readFailed])
        XCTAssertEqual(state.phase, .following)
        let (leader, effects) = run(.leader, [.readFailed])
        XCTAssertTrue(leader.isLeading)
        XCTAssertEqual(effects, [], "an ask that failed may hide a leader already leading: only a real turn is sent")
    }

    func testALeaderWhoLeadsSendsEveryTurnAndShowsNoPillWhenASendDoesNotReach() {
        var (state, _) = run(.leader, [.read(.nobody(here: holy)), .sendAccepted(holy)])
        XCTAssertEqual(state.handle(.turned(oceans)), [.send(oceans)])
        _ = state.handle(.sendFailed)
        XCTAssertFalse(state.isLive)
        XCTAssertEqual(state.handle(.turned(holy)), [.send(holy)], "a turn is still sent")
    }

    func testAResumedLeaderSendsNothingAndTheEndIsQueuedOnlyForALeaderWhoLeads() {
        let (resumed, effects) = run(.leader, [.resumed])
        XCTAssertEqual(effects, [])
        XCTAssertTrue(resumed.isLeading)
        var leader = resumed
        XCTAssertEqual(leader.handle(.runEnded), [.queueEnd])
        XCTAssertEqual(leader.handle(.turned(holy)), [], "nothing moves after the run ended")
        var follower = FollowState(role: .follower)
        XCTAssertEqual(follower.handle(.runEnded), [])
        var second = run(.leader, [.read(.leader(oceans, index: 2, page: 1))]).0
        XCTAssertEqual(second.handle(.runEnded), [], "a leader who only followed leaves a position that is not theirs")
    }

    func testALeaderWhoseFirstLeaderLeftLeadsOnTheNextTurn() {
        var (state, _) = run(.leader, [.read(.leader(oceans, index: 2, page: 1)), .read(.nobody(here: holy))])
        XCTAssertEqual(state.phase, .leaderGone)
        XCTAssertEqual(state.handle(.turned(holy)), [.send(holy)])
        XCTAssertTrue(state.isLeading)
    }

    /// Intent (PLS-492 change 25): a leader who leads learns that a later leader took the lead, and does not send over them.
    func testALeaderWhoLeadsStepsBackToFollowingWhenAnotherLeaderTakesTheLead() {
        var (state, _) = run(.leader, [.read(.nobody(here: holy)), .sendAccepted(holy)])
        var stamped = holy
        stamped.updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(state.handle(.read(.leader(stamped, index: 0, page: 0))), [], "their own position, as the server stamps it, is not another leader's")
        XCTAssertEqual(state.phase, .leading)
        XCTAssertEqual(state.handle(.read(.nobody(here: holy))), [], "a lost position is put back by the next turn")
        XCTAssertTrue(state.isLeading)
        XCTAssertEqual(state.handle(.read(.leader(oceans, index: 2, page: 1))), [.jump(index: 2, page: 1)])
        XCTAssertEqual(state.phase, .following)
        XCTAssertEqual(state.handle(.runEnded), [], "so their exit does not end the new leader's set")
    }

    /// Intent (issues #1353 and #1355): who leads is the server's word when it gives one.
    func testTheServersWordOnWhoseAPositionIsDecidesWhetherALeaderStillLeads() {
        var (state, _) = run(.leader, [.read(.nobody(here: holy)), .sendAccepted(holy)])
        var own = oceans
        own.mine = true
        XCTAssertEqual(state.handle(.read(.leader(own, index: 2, page: 1))), [], "their own, though not the place they sent last")
        XCTAssertEqual(state.phase, .leading)
        var theirs = holy
        theirs.mine = false
        XCTAssertEqual(state.handle(.read(.leader(theirs, index: 0, page: 0))), [.jump(index: 0, page: 0)], "theirs, though at the same place")
        XCTAssertEqual(state.phase, .following)
    }

    /// Intent (issue #1353): a leader the server turns away follows, and their exit leaves the new leader's set.
    func testALeaderTheServerTurnsAwayFollowsAndEndsNothing() {
        var (state, _) = run(.leader, [.read(.nobody(here: holy)), .sendFailed, .takenOver])
        XCTAssertEqual(state.phase, .following)
        XCTAssertTrue(state.canTakeLead)
        XCTAssertEqual(state.handle(.turned(oceans)), [], "their turns go nowhere now")
        XCTAssertEqual(state.handle(.runEnded), [])
    }

    /// Intent (PLS-492 change 25): the usual takeover is at the same place, since the later leader was following there.
    func testALeaderWhoLeadsSeesATakeoverAtTheirOwnPlace() {
        var (state, _) = run(.leader, [.read(.nobody(here: holy)), .sendAccepted(holy)])
        var own = holy
        own.updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(state.handle(.read(.leader(own, index: 0, page: 0))), [])
        XCTAssertEqual(state.handle(.read(.leader(own, index: 0, page: 0))), [], "the same send read again is still their own")
        XCTAssertEqual(state.phase, .leading)
        var theirs = holy
        theirs.updatedAt = Date(timeIntervalSince1970: 1_800_000_030)
        XCTAssertEqual(state.handle(.read(.leader(theirs, index: 0, page: 0))), [.jump(index: 0, page: 0)])
        XCTAssertEqual(state.phase, .following)
    }
}
