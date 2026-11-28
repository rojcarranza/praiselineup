import XCTest

extension XCUIApplication {
    /// The Listen strip's promise (PLS-64): it keeps its own room under the chart, so it never covers the chart's last lines. A chart that
    /// fits the room the strip leaves stays still; at the largest text sizes the title, the strip and the dock leave too little room to fit
    /// it, so it scrolls (PLS-832). The chart is flicked up until it stops moving, and then every chord ends above the strip's top edge.
    func assertChartClearsTheStrip(_ strip: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws {
        let stripTop = strip.frame.minY
        // Every chord on the page and where it ends, read in one look at the page: asking for each chord's frame takes a look each.
        func chords() throws -> [(label: String, bottom: CGFloat)] {
            var found: [(label: String, bottom: CGFloat)] = []
            func walk(_ element: XCUIElementSnapshot) {
                if element.label.hasPrefix("chord "), element.frame.height > 0 { found.append((element.label, element.frame.maxY)) }
                element.children.forEach(walk)
            }
            walk(try snapshot())
            return found
        }
        var shown = try chords()
        XCTAssertFalse(shown.isEmpty, "the chart shows no chord", file: file, line: line)
        // Just above the strip, on the chart or its title, and clear of a paged chart's dots in the middle, which a press can turn.
        let start = coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: strip.frame.minX + strip.frame.width * 0.2, dy: stripTop - 24))
        let end = start.withOffset(CGVector(dx: 0, dy: -stripTop * 0.6))
        for _ in 0..<20 {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            let moved = try chords()
            if let before = shown.first?.bottom, let after = moved.first?.bottom, abs(after - before) < 1 { break }
            shown = moved
        }
        for chord in shown {
            XCTAssertLessThanOrEqual(chord.bottom, stripTop + 1, "the strip covers \(chord.label)", file: file, line: line)
        }
    }
}
