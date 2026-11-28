import XCTest

extension XCUIApplication {
    /// Swipes until the whole element sits below `bar`, the page's navigation bar, and can take a tap. An element only partly scrolled
    /// into view under the bar already counts as hittable, and a tap at its visible centre lands on the bar, so a text field never takes
    /// the keys (issue #51). The swipe goes by where the element is: above the bar's lower edge it is brought down, below it brought up.
    /// An element scrolled off the top is not hittable either, so hittability alone cannot tell which way to swipe.
    /// An element scrolled wholly out of view has no frame to go by: XCUITest gives it an empty or null rectangle, a null one's infinite
    /// minY reading as below the bar, and on the iOS 27 simulator asking such an element whether it is hittable fails the test ("Activation
    /// point invalid"). So the frame is read first, hittability is asked only of an element seen below the bar, and an element with no
    /// frame is looked for above: the chart editor this reveals heads the song editor.
    /// `scroller` is what a swipe scrolls: the screen by default; on an iPad, a column of its own, where the screen's middle is another column.
    func revealBelowTheBar(_ element: XCUIElement, bar: XCUIElement, scroller: XCUIElement? = nil, swipes: Int = 6,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(bar.exists, "the page has no navigation bar to clear", file: file, line: line)
        let page = scroller ?? self
        let clear = { () -> Bool in
            let frame = element.frame
            return !frame.isEmpty && frame.minY >= bar.frame.maxY && element.isHittable
        }
        for _ in 0..<swipes where !clear() {
            let frame = element.frame
            if frame.isEmpty || frame.minY < bar.frame.maxY { page.swipeDown() } else { page.swipeUp() }
        }
        XCTAssertTrue(clear(), "\(element) is still under the navigation bar", file: file, line: line)
    }

    /// Drags the chart until the whole element sits above Edit chart's bar, which floats over the chart's foot. The bar's top is its highest
    /// part: the Undo row, or at the accessibility text sizes what stands unsaved, or Cancel move in its place, on a line of its own above
    /// that row (issue #845). A slow drag held at its end stops there; a swipe coasts on and can carry the element off the top. Each drag
    /// starts above the bar and ends below the navigation bar, so it moves the chart, never the bar or the song's title.
    func revealAboveTheBar(_ element: XCUIElement, drags: Int = 6, file: StaticString = #filePath, line: UInt = #line) {
        let parts = [buttons["Undo"], staticTexts["edit-status"], buttons["Cancel move"]]
        let top = { parts.filter(\.exists).map(\.frame.minY).min() ?? self.frame.maxY }
        let clear = { element.frame.maxY <= top() - 8 }
        for _ in 0..<drags where !clear() {
            let y = min(element.frame.minY + 10, top() - 30)
            let start = coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: element.frame.midX, dy: y))
            let distance = max(0, min(element.frame.maxY - top() + 20, y - 130))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(clear(), "\(element) is still under the bar: \(element.frame), the bar at \(top())", file: file, line: line)
    }
}
