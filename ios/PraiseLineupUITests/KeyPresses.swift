import XCTest

extension XCUIElement {
    /// The one way a UI test presses a key (`check_ui_waits.py` fails a `typeKey` anywhere else). A simulator loses a key press now and
    /// then, most often the first with a modifier it is sent, so a key nothing answers, F19 with the same modifiers, goes before `key`.
    /// `reached` waits for the effect `effect` names; while it says no, both are pressed again, so it must be safe to press `key` again
    /// when the effect has not come.
    func press(
        _ key: XCUIKeyboardKey, modifiers: XCUIElement.KeyModifierFlags = [], until effect: String, tries: Int = 4,
        file: StaticString = #filePath, line: UInt = #line, reached: () -> Bool
    ) {
        for _ in 0..<tries {
            typeKey(.F19, modifierFlags: modifiers)
            typeKey(key, modifierFlags: modifiers)
            if reached() { return }
        }
        XCTFail("after \(tries) key presses it was still not so that \(effect)", file: file, line: line)
    }
}
