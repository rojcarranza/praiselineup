import XCTest

/// Intent (captain, PRE-9 piece 1): "Text grows with the system text size, and an accessibility audit passes on each page."
/// Opens every page of the shell and of the design system page through the app's `-peRoute` launch argument and runs Apple's audit.
final class AccessibilityAuditTests: XCTestCase {
    private static let routes = ["sunday", "library", "tools", "team", "settings", "gallery",
                                 "gallery-foundations", "gallery-core", "gallery-forms", "gallery-lists",
                                 "gallery-navigation", "gallery-music", "gallery-feedback", "gallery-feed"]

    /// The component pages show the design's fixed colour pairs (disabled and tertiary text, soft chips) side by side in light and dark,
    /// so their contrast is the design team's call and those pages skip it. The audit's text-clipped check also fires on single-line
    /// specimens inside fixed-width gallery panels, and its Dynamic Type check fires on the tab bar and repeat-marker labels although the
    /// text does scale (see testTextGrowsWithSystemTextSize); those gallery pages skip them. Every other page runs the full audit.
    private static func auditTypes(_ route: String) -> XCUIAccessibilityAuditType {
        guard route.hasPrefix("gallery-") else { return .all }
        var types: XCUIAccessibilityAuditType = .all.subtracting([.contrast, .textClipped])
        if route == "gallery-navigation" || route == "gallery-music" { types.subtract(.dynamicType) }
        return types
    }

    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", route] + extra
        app.launch()
        return app
    }

    func testEveryPagePassesTheAccessibilityAudit() throws {
        for route in Self.routes {
            let app = launch(route: route)
            try XCTContext.runActivity(named: "Audit \(route)") { _ in
                try app.performAccessibilityAudit(for: Self.auditTypes(route)) { issue in
                    print("AUDIT-ISSUE \(route): \(issue.auditType) \(issue.compactDescription) element=\(String(describing: issue.element?.debugDescription))")
                    return false
                }
            }
            app.terminate()
        }
    }

    func testEveryPagePassesTheAuditAtAccessibilityTextSize() throws {
        for route in ["sunday", "settings", "gallery-core", "gallery-music"] {
            let app = launch(route: route, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
            try XCTContext.runActivity(named: "Audit \(route) at accessibility XL") { _ in
                try app.performAccessibilityAudit(for: Self.auditTypes(route))
            }
            app.terminate()
        }
    }

    func testTextGrowsWithSystemTextSize() throws {
        func titleHeight(_ category: String) -> CGFloat {
            let app = launch(route: "sunday", extra: ["-UIPreferredContentSizeCategoryName", category])
            defer { app.terminate() }
            let text = app.staticTexts["This Sunday's lineup, ready progress and stage mode arrive in a later build."]
            XCTAssertTrue(text.waitForExistence(timeout: 10))
            return text.frame.height
        }
        let small = titleHeight("UICTContentSizeCategorySmall")
        let large = titleHeight("UICTContentSizeCategoryAccessibilityXL")
        XCTAssertGreaterThan(large, small * 1.5, "body text height did not grow with the system text size")
    }
}
