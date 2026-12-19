import XCTest

extension XCUIApplication {
    /// Types into the field in use, then waits for the on-screen keys to stand on the screen again with the field's end above them, as a person typing on the keys
    /// has them all along. The harness types through a hardware keyboard it attaches for the typing, and on the iOS 27.0 simulator the system takes the keys below
    /// the screen until it detaches, so a picture taken as the typing ends showed the sheet laid out with the keys down, its Save or caption where the note was;
    /// one taken as the keys rose again showed the keys over the note, before the page brought it above them. A tap in that time lands on a moving page: on an
    /// iPad a sheet in the middle of the screen slid down as the keys went and up as they came back, and a tap on its Use button missed it. The simulator logs
    /// "Hardware keyboard attached", then "setMinimized:1", and "setMinimized:0" as it detaches, though keep_keys_on_screen.sh has turned automatic minimizing off.
    /// Since issue #728 the app's debug build keeps the keys up on a simulator that script set up (`App/KeepKeysOnScreen.swift`), and this still checks that the
    /// field's end stands above them.
    /// A field that never comes above the keys fails here, as it fails the picture.
    func type(_ text: String, into field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        typeText(text)
        let keys = otherElements.matching(identifier: "inputView").firstMatch
        let screen = frame
        let shown = NSPredicate { _, _ in keys.exists && keys.frame.minY < screen.maxY && field.exists && field.frame.maxY <= keys.frame.minY + 0.5 }
        XCTAssertEqual(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 10), .completed,
            "after typing, the keys did not stand on the screen with the field's end above them", file: file, line: line)
    }
}
