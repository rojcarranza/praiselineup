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
}
