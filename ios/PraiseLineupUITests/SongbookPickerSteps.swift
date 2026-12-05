import XCTest

extension XCUIApplication {
    /// Types `text` into the Songbook picker's search, clearing what an earlier search left in the field.
    func searchSongbookPicker(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = textFields["Title, writer or key"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the picker has its search", file: file, line: line)
        field.tap()
        if let typed = field.value as? String, !typed.isEmpty, typed != "Title, writer or key" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count))
        }
        field.typeText(text)
    }
}
