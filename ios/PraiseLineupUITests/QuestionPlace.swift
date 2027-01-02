import XCTest

/// Where an open question sits (PLS-620). iOS 27 opens a confirmation dialog as a popover from the view it is attached to, with its arrow on
/// that view's edge. Attached to the whole Settings page, Sign out, Delete my account and Start over opened from the middle of the screen,
/// their arrow at an unrelated row or at none; each must open from the row or button that asks it. So must the questions about an event, a
/// date, a song, a post and the calendar link (issue #1703).
extension XCUIApplication {
    /// Fails unless the open question points at `row`: its popover's arrow edge lies on one of the row's edges, across from the row's middle,
    /// where the arrow is.
    func assertQuestion(pointsAt row: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let question = openQuestion(name, file: file, line: line)
        let asked = row.frame
        let aboveOrBelow = abs(question.maxY - asked.minY) <= 2 || abs(question.minY - asked.maxY) <= 2
        let beside = abs(question.maxX - asked.minX) <= 2 || abs(question.minX - asked.maxX) <= 2
        let acrossX = question.minX < asked.midX && asked.midX < question.maxX
        let acrossY = question.minY < asked.midY && asked.midY < question.maxY
        XCTAssertTrue(
            aboveOrBelow && acrossX || beside && acrossY, "\(name): the question (\(question)) points at its row (\(asked))", file: file, line: line)
    }

    /// Fails unless the open question covers the middle of `button`, the place a button in the bar at the top had when it was tapped. There
    /// iOS 27 draws no arrow: the question grows out of the button, over it, and the button can be gone while the question is up.
    func assertQuestion(opensOver button: CGRect, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let question = openQuestion(name, file: file, line: line)
        XCTAssertTrue(
            question.contains(CGPoint(x: button.midX, y: button.midY)), "\(name): the question (\(question)) opens over its button (\(button))", file: file,
            line: line)
    }

    private func openQuestion(_ name: String, file: StaticString, line: UInt) -> CGRect {
        let popover = popovers.firstMatch
        XCTAssertTrue(popover.exists, "\(name): the question opens as a popover", file: file, line: line)
        photographQuestion(name)
        return popover.frame
    }

    /// Keeps a picture of the open question for the change's evidence, with `TEST_RUNNER_PL_SHOTS_DIR` set.
    private func photographQuestion(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        let words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("question-\(words)-\(device).png"))
    }

    /// Closes the open question, a popover, with a tap outside it, as a finger would. On an iPad a sheet keeps dismiss regions of its own
    /// under the popover's, so the tap goes to the one a finger reaches.
    func closeQuestion(file: StaticString = #filePath, line: UInt = #line) {
        let outside = otherElements.matching(identifier: "PopoverDismissRegion").allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(outside.count, 1, "not one dismiss region a finger reaches outside the question", file: file, line: line)
        outside.first?.tap()
        XCTAssertTrue(popovers.firstMatch.waitForNonExistence(timeout: 5), "a tap outside did not close the question", file: file, line: line)
    }

    /// Drags the page up until `row` sits clear of the tab bar, each drag no further than the row needs and held at its end, so the page
    /// neither flings nor runs past its end. A fling past the end, as `swipeUp()` gives near the bottom of Settings, can leave SwiftUI's
    /// scroll view holding an offset from the middle of the fling, which it puts back on its next update; when that update is the one that
    /// opens a question, the page moves 86 points under the question it just placed (PLS-620).
    func reveal(_ row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let bar = tabBars.firstMatch
        let bottom = { bar.exists && bar.frame.minY > self.frame.midY ? bar.frame.minY : self.frame.maxY }
        let clear = { row.isHittable && row.frame.maxY <= bottom() - 8 }
        for _ in 0..<12 {
            if clear() { return }
            // A drag shorter than this may not move the page at all, and a press that does not move is a tap.
            let distance = min(row.frame.maxY - (bottom() - 40), frame.height * 0.4)
            guard distance > 20 else { break }
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(clear(), "\(row) sits clear of the tab bar", file: file, line: line)
    }
}
