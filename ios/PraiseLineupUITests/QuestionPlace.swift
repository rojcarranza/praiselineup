import XCTest

/// Where an open question sits (PLS-620). iOS 27 opens a confirmation dialog as a popover from the view it is attached to, with its arrow on
/// that view's edge. Attached to the whole Settings page, Sign out, Delete my account and Start over opened from the middle of the screen,
/// their arrow at an unrelated row or at none; each must open from the row or button that asks it.
extension XCUIApplication {
    /// Fails unless the open question points at `row`: its popover's arrow edge lies on the row's top or bottom edge, across from the row.
    func assertQuestion(pointsAt row: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let popover = popovers.firstMatch
        XCTAssertTrue(popover.exists, "\(name): the question opens as a popover", file: file, line: line)
        let question = popover.frame
        let asked = row.frame
        XCTAssertTrue(
            abs(question.maxY - asked.minY) <= 2 || abs(question.minY - asked.maxY) <= 2,
            "\(name): the question (\(question)) points at its row (\(asked))", file: file, line: line)
        XCTAssertTrue(
            question.maxX > asked.minX && question.minX < asked.maxX,
            "\(name): the question (\(question)) is across from its row (\(asked))", file: file, line: line)
    }

    /// Drags the page up until `row` sits clear of the tab bar, each drag no further than the row needs and held at its end, so the page
    /// neither flings nor runs past its end. A fling past the end, as `swipeUp()` gives near the bottom of Settings, can leave SwiftUI's
    /// scroll view holding an offset from the middle of the fling, which it puts back on its next update; when that update is the one that
    /// opens a question, the page moves 86 points under the question it just placed (PLS-620).
    func reveal(_ row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let bar = tabBars.firstMatch
        let bottom = { bar.exists && bar.frame.minY > self.frame.midY ? bar.frame.minY : self.frame.maxY }
        let clear = { row.isHittable && row.frame.maxY <= bottom() - 8 }
        for _ in 0..<12 where !clear() {
            // A drag shorter than this may not move the page at all, and a press that does not move is a tap.
            let distance = min(row.frame.maxY - (bottom() - 40), frame.height * 0.4)
            guard distance > 20 else { break }
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(clear(), "\(row) sits clear of the tab bar", file: file, line: line)
    }
}
