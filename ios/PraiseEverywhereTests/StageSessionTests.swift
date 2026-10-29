import UIKit
import XCTest
@testable import PraiseEverywhere

/// Intent (PRE-9 piece 3, done when): "a tap never leaves stage mode", "arrow and page keys, which Bluetooth pedals send,
/// move through the lineup" and "the screen stays awake while stage mode is open" (PRD 6.1 F, tech spec 10).
@MainActor
final class StageSessionTests: XCTestCase {
    func testATapTurnsThePageThenTheSongAndStaysAtTheEnds() {
        let s = StageSession(count: 3)
        s.pageCount = 2
        s.advance(); XCTAssertEqual(s.index, 0); XCTAssertEqual(s.page, 1, "a song over one page turns the page first")
        s.advance(); XCTAssertEqual(s.index, 1); XCTAssertEqual(s.page, 0, "then the next song opens on its first page")
        s.pageCount = 1
        s.advance(); XCTAssertEqual(s.index, 2)
        s.advance(); XCTAssertEqual(s.index, 2, "the last song stays; nothing leaves stage mode")
        s.back(); XCTAssertEqual(s.index, 1)
        s.back(); XCTAssertEqual(s.index, 0); XCTAssertEqual(s.page, 0)
        s.back(); XCTAssertEqual(s.index, 0, "the first song stays")
        s.go(to: 2); XCTAssertEqual(s.index, 2)
        s.go(to: 7); XCTAssertEqual(s.index, 2, "a song outside the lineup is ignored")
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
        XCTAssertTrue(s.handle(.keyboardRightArrow)); XCTAssertEqual(s.index, 1)
        XCTAssertFalse(s.handle(.keyboardEscape)); XCTAssertEqual(s.index, 1)
        XCTAssertTrue(s.handle(.keyboardUpArrow)); XCTAssertEqual(s.index, 0)
    }

    func testTheScreenStaysAwakeOnlyWhileStageModeIsOpen() {
        let s = StageSession(count: 1)
        s.activate()
        XCTAssertTrue(s.active); XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
        s.deactivate()
        XCTAssertFalse(s.active); XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
    }

    func testAShorterSongKeepsThePageInRange() {
        let s = StageSession(count: 2, start: 1)
        s.pageCount = 3; s.advance(); s.advance(); XCTAssertEqual(s.page, 2)
        s.pageCount = 1; XCTAssertEqual(s.page, 0, "a refit to one page pulls the page back")
        XCTAssertEqual(StageSession(count: 5, start: 9).index, 4, "a start past the end lands on the last song")
    }
}
