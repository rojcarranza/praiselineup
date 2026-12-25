import XCTest

extension XCUIApplication {
    /// Types `text` into the Songbook picker's search, clearing what an earlier search left in the field.
    func searchSongbookPicker(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        search(for: text, in: "Title, writer or key", file: file, line: line)
    }

    /// Types `text` into the search of a sheet that picks songs (Add from library, a song of Combine songs, the Setlist sheet), clearing what an
    /// earlier search left in the field. The sheet lists the whole Songbook A to Z and draws only the rows near its top, so a song is searched for.
    func searchSongSheet(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        search(for: text, in: "Title, artist or key", file: file, line: line)
    }

    private func search(for text: String, in placeholder: String, file: StaticString, line: UInt) {
        let field = textFields[placeholder]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the sheet has its search", file: file, line: line)
        field.tap()
        if let typed = field.value as? String, !typed.isEmpty, typed != placeholder {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count))
        }
        field.typeText(text)
    }

    /// Picks a song in the Setlist sheet of someone who plays alone, by its id, found by its title.
    func pickForSetlist(_ id: String, titled title: String, file: StaticString = #filePath, line: UInt = #line) {
        searchSongSheet(title, file: file, line: line)
        let row = buttons["setlist-pick-\(id)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the Setlist sheet does not offer \(title)", file: file, line: line)
        row.tap()
    }
}
