import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Intent: the captain's pick on PLS-400 candidate 5 (Chart follow while the click plays): the five faults found there stay fixed. Turning Auto-scroll
/// off and on does not make the chart jump; a page swipe is not turned back; the pill switches the follow on a song with chord beats; a stroke being
/// drawn holds it; a tap pauses it as the product text says.
final class ChartFollowTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1000)
    private let anchor = InkAnchor(section: 0, line: 2, segment: 0)
    private let scrolled = ChartFollow.Pace(paged: false, secondsPerLine: 4, lineHeight: 40, pageLines: 8, hasNextPage: true)
    private let paged = ChartFollow.Pace(paged: true, secondsPerLine: 4, lineHeight: 40, pageLines: 2, hasNextPage: true)

    private func playing(timeline: Bool, drums: Bool = false) -> ChartFollow {
        var follow = ChartFollow()
        follow.send(.song(hasTimeline: timeline, drums: drums))
        follow.send(.click(true))
        return follow
    }

    private func scrolled(_ move: ChartFollow.Move, by expected: CGFloat, line: UInt = #line) {
        guard case .scroll(let by) = move else { return XCTFail("expected a scroll, got \(move)", line: line) }
        XCTAssertEqual(by, expected, accuracy: 0.001, line: line)
    }

    private func tick(_ follow: inout ChartFollow, at seconds: Double, pace: ChartFollow.Pace? = nil, countIn: Bool = false) -> ChartFollow.Move {
        follow.send(.tick(t0.addingTimeInterval(seconds), countIn: countIn, pace: pace ?? scrolled))
    }

    func testClickDecidesStillOrFollowing() {
        var follow = ChartFollow()
        follow.send(.song(hasTimeline: false, drums: false))
        XCTAssertEqual(follow.mode, .still)
        follow.send(.click(true))
        XCTAssertEqual(follow.mode, .byTime)
        _ = tick(&follow, at: 0, countIn: true)
        XCTAssertEqual(follow.mode, .countingIn)
        follow.send(.click(false))
        XCTAssertEqual(follow.mode, .still)
    }

    /// Fault 1: the pill off for 30 s, then on, scrolled by the whole 30 s.
    func testAutoScrollOffAndOnDoesNotJump() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0)
        scrolled(tick(&follow, at: 1.0 / 30), by: 40.0 / 4 / 30)
        // The pill is off: no ticks arrive for 30 s.
        follow.send(.pill(false))
        XCTAssertEqual(follow.mode, .off)
        follow.send(.pill(true))
        // The first tick afterwards has a gap of 30 s and moves nothing; the next moves one tick's worth.
        XCTAssertEqual(tick(&follow, at: 30), .none)
        scrolled(tick(&follow, at: 30 + 1.0 / 30), by: 40.0 / 4 / 30)
    }

    func testAPagedChartDoesNotTurnAtOnceAfterThePillComesBack() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0)
        follow.send(.pill(false))
        follow.send(.pill(true))
        XCTAssertEqual(tick(&follow, at: 60, pace: paged), .none)
        XCTAssertEqual(tick(&follow, at: 61, pace: paged), .none)
    }

    func testAPagedChartTurnsAfterItsLinesHaveTheirTime() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0, pace: paged)
        var move = ChartFollow.Move.none
        var seconds = 0.0
        while move == .none, seconds < 20 {
            seconds += 0.1
            move = tick(&follow, at: seconds, pace: paged)
        }
        // Two lines at 4 s each.
        XCTAssertEqual(move, .nextPage)
        XCTAssertEqual(seconds, 8, accuracy: 0.15)
    }

    /// Fault 3: the pill did nothing on a song with chord beats.
    func testThePillSwitchesTheChordFollowOnATimedSong() {
        var follow = playing(timeline: true)
        XCTAssertEqual(follow.mode, .byChord)
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: false)), .show(anchor))
        follow.send(.pill(false))
        XCTAssertEqual(follow.mode, .off)
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: false)), .none)
        follow.send(.pill(true))
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: false)), .show(anchor))
    }

    func testADrummerWithoutAPillStillFollowsTheChords() {
        var follow = playing(timeline: true, drums: true)
        follow.send(.pill(false))
        XCTAssertEqual(follow.mode, .byChord)
        var untimed = playing(timeline: false, drums: true)
        XCTAssertEqual(untimed.mode, .off)
        XCTAssertEqual(tick(&untimed, at: 0), .none)
        XCTAssertEqual(tick(&untimed, at: 0.1), .none)
    }

    func testChordsAreNotFollowedBeforeTheCountInEnds() {
        var follow = playing(timeline: true)
        XCTAssertEqual(follow.send(.chord(nil, onShownPage: true)), .none)
        XCTAssertEqual(follow.mode, .byChord)
    }

    /// Fault 2: a swipe to another page was turned back at the next chord.
    func testASwipeHoldsTheFollowUntilTheChordReachesThePageShown() {
        var follow = playing(timeline: true)
        follow.send(.swiped)
        XCTAssertEqual(follow.mode, .held)
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: false)), .none)
        XCTAssertEqual(follow.mode, .held)
        // The chord reaches the page the person is on: the chart follows again.
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: true)), .show(anchor))
        XCTAssertEqual(follow.mode, .byChord)
    }

    func testASwipeRestartsThePageClockOfATimedPageTurn() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0, pace: paged)
        for i in 1...60 { _ = tick(&follow, at: Double(i) * 0.1, pace: paged) }  // 6 s of 8 s
        follow.send(.swiped)
        XCTAssertEqual(follow.mode, .byTime)
        XCTAssertEqual(tick(&follow, at: 6.1, pace: paged), .none)
        XCTAssertEqual(tick(&follow, at: 6.2, pace: paged), .none)
    }

    /// Fault 4: drawing did not hold the follow.
    func testDrawingHoldsBothFollows() {
        var chords = playing(timeline: true)
        chords.send(.drawing(true))
        XCTAssertEqual(chords.mode, .held)
        XCTAssertEqual(chords.send(.chord(anchor, onShownPage: false)), .none)
        chords.send(.drawing(false))
        XCTAssertEqual(chords.send(.chord(anchor, onShownPage: false)), .show(anchor))

        var timed = playing(timeline: false)
        _ = tick(&timed, at: 0)
        timed.send(.drawing(true))
        XCTAssertEqual(tick(&timed, at: 0.1), .none)
        timed.send(.drawing(false))
        XCTAssertEqual(tick(&timed, at: 0.2), .none)
        scrolled(tick(&timed, at: 0.3), by: 40.0 / 4 * 0.1)
    }

    func testAFingerOnTheChartHoldsTheScroll() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0)
        follow.send(.touching(true))
        XCTAssertEqual(tick(&follow, at: 0.1), .none)
        follow.send(.touching(false))
        XCTAssertEqual(tick(&follow, at: 0.2), .none)
        XCTAssertNotEqual(tick(&follow, at: 0.3), .none)
    }

    /// Fault 5: the product text says a tap pauses auto-scroll; none did.
    func testATapPausesUntilThePillIsPressed() {
        var follow = playing(timeline: false)
        _ = tick(&follow, at: 0)
        follow.send(.tapped)
        XCTAssertEqual(follow.mode, .held)
        XCTAssertTrue(follow.tapped)
        XCTAssertFalse(follow.pillShows(true))
        XCTAssertEqual(tick(&follow, at: 2), .none)
        XCTAssertEqual(tick(&follow, at: 2.1), .none)
        follow.send(.resume)
        XCTAssertTrue(follow.pillShows(true))
        _ = tick(&follow, at: 2.2)
        XCTAssertNotEqual(tick(&follow, at: 2.3), .none)
    }

    func testATapDoesNothingWhileStillOrWithThePillOff() {
        var still = ChartFollow()
        still.send(.song(hasTimeline: false, drums: false))
        still.send(.tapped)
        still.send(.click(true))
        XCTAssertEqual(still.mode, .byTime)
        var off = playing(timeline: true)
        off.send(.pill(false))
        off.send(.tapped)
        off.send(.pill(true))
        XCTAssertEqual(off.mode, .byChord)
    }

    /// A drummer has no pill to press, so a tap must not hold the chord follow.
    func testADrummersTapDoesNotHoldTheChordFollow() {
        var follow = playing(timeline: true, drums: true)
        follow.send(.chord(anchor, onShownPage: true))
        follow.send(.tapped)
        XCTAssertEqual(follow.mode, .byChord)
        XCTAssertFalse(follow.tapped)
        XCTAssertEqual(follow.send(.chord(anchor, onShownPage: true)), .show(anchor))
    }

    func testANewSongOrClickStartDropsAHold() {
        var follow = playing(timeline: true)
        follow.send(.tapped)
        follow.send(.reset)
        XCTAssertEqual(follow.mode, .byChord)
        follow.send(.swiped)
        follow.send(.click(false))
        follow.send(.click(true))
        XCTAssertEqual(follow.mode, .byChord)
    }
}
