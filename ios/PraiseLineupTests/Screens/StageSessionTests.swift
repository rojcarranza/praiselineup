// the stage session (pages, songs, pedal keys)

import UIKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRE-9 piece 3, done when): "a tap never leaves stage mode" and "arrow and page keys, which Bluetooth pedals send,
/// move through the lineup" (PRD 6.1 F, tech spec 10). The screen staying awake is `ScreenAwakeTests`'.
@MainActor
final class StageSessionTests: XCTestCase {
    func testATapTurnsThePageThenTheSongAndStaysAtTheEnds() {
        let s = StageSession(count: 3)
        s.pageCount = 2
        s.advance()
        XCTAssertEqual(s.index, 0)
        XCTAssertEqual(s.page, 1, "a song over one page turns the page first")
        s.advance()
        XCTAssertEqual(s.index, 1)
        XCTAssertEqual(s.page, 0, "then the next song opens on its first page")
        s.pageCount = 1
        s.advance()
        XCTAssertEqual(s.index, 2)
        s.advance()
        XCTAssertEqual(s.index, 2, "the last song stays; nothing leaves stage mode")
        s.back()
        XCTAssertEqual(s.index, 1)
        s.back()
        XCTAssertEqual(s.index, 0)
        XCTAssertEqual(s.page, 0)
        s.back()
        XCTAssertEqual(s.index, 0, "the first song stays")
        s.go(to: 2)
        XCTAssertEqual(s.index, 2)
        s.go(to: 7)
        XCTAssertEqual(s.index, 2, "a song outside the lineup is ignored")
    }

    func testPedalKeysMoveForwardAndBack() {
        for key in [UIKeyboardHIDUsage.keyboardRightArrow, .keyboardDownArrow, .keyboardPageDown, .keyboardSpacebar] {
            XCTAssertEqual(StageSession.move(for: key), .next, "\(key.rawValue)")
        }
        for key in [UIKeyboardHIDUsage.keyboardLeftArrow, .keyboardUpArrow, .keyboardPageUp] {
            XCTAssertEqual(StageSession.move(for: key), .previous, "\(key.rawValue)")
        }
        XCTAssertNil(StageSession.move(for: .keyboardEscape), "no key leaves stage mode")
        let s = StageSession(count: 2)
        XCTAssertTrue(s.handle(.keyboardRightArrow))
        XCTAssertEqual(s.index, 1)
        XCTAssertFalse(s.handle(.keyboardEscape))
        XCTAssertEqual(s.index, 1)
        XCTAssertTrue(s.handle(.keyboardUpArrow))
        XCTAssertEqual(s.index, 0)
    }

    func testAShorterSongKeepsThePageInRange() {
        let s = StageSession(count: 2, start: 1)
        s.pageCount = 3
        s.advance()
        s.advance()
        XCTAssertEqual(s.page, 2)
        s.pageCount = 1
        XCTAssertEqual(s.page, 0, "a refit to one page pulls the page back")
        XCTAssertEqual(StageSession(count: 5, start: 9).index, 4, "a start past the end lands on the last song")
    }

    // MARK: One run (PLS-400, Stage run: what a set follows when the lineup changes under it)

    private func run(_ ids: [String], at index: Int = 0) -> StageRun {
        let run = StageRun()
        XCTAssertEqual(run.start(dateID: "d", songIDs: ids, index: index), .none)
        return run
    }

    func testARunWithNoSongsOrNoSignInNeverOpensAndASecondRequestKeepsTheFirst() {
        let none = StageRun()
        XCTAssertEqual(none.start(dateID: nil, songIDs: []), .refused(.noSongs))
        XCTAssertFalse(none.isPlaying, "stage mode opened with no songs would show a page with no way out")
        XCTAssertEqual(none.start(dateID: nil, songIDs: ["a"], firstRun: true), .refused(.firstRun))
        XCTAssertFalse(none.isPlaying)
        let playing = run(["a", "b"], at: 1)
        XCTAssertEqual(playing.start(dateID: "x", songIDs: ["z"]), .refused(.alreadyPlaying))
        XCTAssertEqual(playing.play, StageRun.Play(dateID: "d", songIDs: ["a", "b"]))
        XCTAssertEqual(playing.session.index, 1)
        XCTAssertEqual(playing.exit(), .closed)
        XCTAssertFalse(playing.isPlaying)
    }

    func testALineupChangeIsFollowedAtOnceAndTheSongOnScreenStaysOnScreen() {
        let r = run(["a", "b", "c"], at: 1)
        XCTAssertEqual(r.lineupChanged(["x", "a", "b", "c", "y"]), .none, "a song added around the current one leaves it on screen")
        XCTAssertEqual(r.session.index, 2)
        XCTAssertEqual(r.session.count, 5)
        XCTAssertTrue(r.session.hasNext, "an added song is a Next that works")
        r.session.pageCount = 3
        r.session.advance()
        XCTAssertEqual(r.session.page, 1)
        XCTAssertEqual(r.lineupChanged(["b", "a", "x", "c", "y"]), .none)
        XCTAssertEqual(r.session.index, 0, "a reordered lineup moves the index with the song")
        XCTAssertEqual(r.session.page, 1, "and the page it was on")
    }

    func testASongPlayedTwiceKeepsTheCopyNearestWhereItWas() {
        let r = run(["a", "b", "a"], at: 2)
        XCTAssertEqual(r.lineupChanged(["x", "a", "b", "a"]), .none)
        XCTAssertEqual(r.session.index, 3, "the later copy stays on screen, not the first")
    }

    func testARemovedSongMovesToItsPlaceAndNeverStrandsTheRun() {
        let r = run(["a", "b", "c"], at: 1)
        XCTAssertEqual(r.lineupChanged(["a", "c"]), .songChanged, "the song on screen is gone: the next one takes its place")
        XCTAssertEqual(r.session.index, 1)
        XCTAssertEqual(r.lineupChanged(["a"]), .songChanged)
        XCTAssertEqual(r.session.index, 0, "past the end it lands on the last song")
        XCTAssertEqual(r.lineupChanged([]), .none, "an emptied lineup keeps the pinned songs; only the hold leaves")
        XCTAssertTrue(r.isPlaying)
        XCTAssertEqual(r.play?.songIDs, ["a"])
    }

    func testASetDrawsEachSongAsTheLineupPlaysItAndFallsBackToTheLibraryOnlyForARemovedOne() {
        func song(_ id: String, key: String, bpm: Int) -> Song { Song(id: id, title: id, artist: "", key: key, time: "4/4", bpm: bpm, chordPro: "") }
        let library = [song("a", key: "C", bpm: 68), song("b", key: "C", bpm: 80)]
        let lineup = [song("a", key: "D", bpm: 72)]
        let drawn = StageRun.songs(for: ["a", "b"], lineup: lineup, library: { id in library.first { $0.id == id } })
        XCTAssertEqual(drawn.map(\.id), ["a", "b"])
        XCTAssertEqual(drawn[0].key, "D")
        XCTAssertEqual(drawn[0].bpm, 72, "the lineup's key and tempo, not the library's master")
        XCTAssertEqual(drawn[1].bpm, 80, "a song the lineup dropped is still played from the library")
    }

    func testNothingOfOursShowsOverAChartThatIsPlaying() {
        let push = PushModel(settings: NotificationSettings(defaults: UserDefaults(suiteName: "StageRunPush-\(UUID().uuidString)")!))
        let payload: [AnyHashable: Any] = ["kind": "lineup"]
        XCTAssertFalse(push.present(userInfo: payload).isEmpty, "a push shows a banner while no set runs")
        push.holdsStage = true
        XCTAssertTrue(push.present(userInfo: payload).isEmpty, "no banner and no sound over the chart")
    }
}
