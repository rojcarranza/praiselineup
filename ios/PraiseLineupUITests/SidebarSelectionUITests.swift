// Moved from ios/README.md, where this suite was described (README line 99):
//
// the glyph on each row tile, in any colour, at 4.5:1 or better in light and dark mode on Settings, Add song, the
// Leave sheet, a chord's menu and the import review, read from pictures of them, the iPad sidebar's section names on
// one line at the larger accessibility text sizes, the iPad sidebar's section names and Settings' Stage mode row
// title with every word whole in Dutch at the largest text size, read from pictures of them, the iPad sidebar's group
// names and its name card whole at accessibility XL with two groups, upright and on its side, a drag on a group's row
// bringing the card into view, read from pictures of them, iPad sidebar section selection where tapping each section
// selects only that row with visual and VoiceOver feedback (`SidebarSelectionUITests`)

import XCTest

/// Intent (task PLS-343's ask): "highlight what I press on in the navigation panel to see what is currently selected." On an iPad, tapping
/// each section of the sidebar leaves that row, and only that row, selected, so a person can see where they are. VoiceOver reads the same fact.
final class SidebarSelectionUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "the sidebar is the iPad's")
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func testTappingASectionSelectsOnlyItsRow() {
        let app = XCUIApplication()
        let extra = ProcessInfo.processInfo.environment["PL_SIDEBAR_ARGS"].map { $0.split(separator: " ").map(String.init) } ?? ["-appearance", "Light"]
        app.launchArguments = ["-plRoute", "sunday", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14"] + extra
        app.launch()
        let sidebar = app.collectionViews["Sidebar"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 15), "the sidebar did not show")
        let names = ["Library", "Tools", "Team", "Settings", "Sunday"]
        var problems: [String] = []
        for name in names {
            sidebar.staticTexts[name].tap()
            let row = sidebar.cells.containing(.staticText, identifier: name).firstMatch
            guard row.waitForExistence(timeout: 5) else { problems.append("\(name) has no row"); continue }
            let deadline = Date().addingTimeInterval(5)
            while !row.isSelected && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            shoot("sidebar-\(name)")
            for other in names {
                let cell = sidebar.cells.containing(.staticText, identifier: other).firstMatch
                if cell.isSelected != (other == name) { problems.append("\(name) open: \(other) row selected = \(cell.isSelected)") }
            }
        }
        XCTAssertEqual(problems, [])
    }
}
