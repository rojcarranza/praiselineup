import XCTest

/// Where an open question sits (PLS-620). iOS 27 opens a confirmation dialog as a popover from the view it is attached to, with its arrow on
/// that view's edge. Attached to the whole Settings page, Sign out, Delete my account and Start over opened from the middle of the screen,
/// their arrow at an unrelated row or at none; each must open from the row or button that asks it.
extension XCUIApplication {
    /// Fails unless the open question points at `row`: its popover's arrow edge lies on the row's top or bottom edge, across from the row.
    func assertQuestion(pointsAt row: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let popover = popovers.firstMatch
        XCTAssertTrue(popover.exists, "\(name): the question opens as a popover", file: file, line: line)
        let question = popover.frame, asked = row.frame
        XCTAssertTrue(abs(question.maxY - asked.minY) <= 2 || abs(question.minY - asked.maxY) <= 2,
                      "\(name): the question (\(question)) points at its row (\(asked))", file: file, line: line)
        XCTAssertTrue(question.maxX > asked.minX && question.minX < asked.maxX,
                      "\(name): the question (\(question)) is across from its row (\(asked))", file: file, line: line)
    }
}
