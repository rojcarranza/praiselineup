import XCTest

extension XCUIApplication {
    /// A section of the app where a person finds it (PLS-207): a button of the tab bar on an iPhone, a row of the sidebar on an iPad.
    /// Upright, an iPad tucks the sidebar away beside This Sunday's two columns, and the bar's Show Sidebar button brings it out first.
    func section(_ name: String) -> XCUIElement {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return tabBars.buttons[name] }
        let sidebar = collectionViews["Sidebar"]
        let show = navigationBars.buttons["Show Sidebar"].firstMatch
        if !sidebar.exists && show.exists { show.tap() }
        return sidebar.staticTexts[name]
    }
}
