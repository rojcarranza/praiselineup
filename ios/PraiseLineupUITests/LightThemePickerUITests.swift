import XCTest
import UIKit

/// Intent: Settings > Appearance offers three light mode themes, Volt by day by default. Tapping one recolors the app at once, the choice
/// stays after the app is closed, an unknown saved theme falls back to Volt by day, and dark mode keeps its own colors.
/// The expected fill colours are the `--accent-fill` values of `design-system/delivered/tokens/themes.css` (and `--accent` of the dark
/// palette in `colors.css`), the design system's spec, read here as plain hex so a generator or `PLColor` mistake cannot pass both sides.
final class LightThemePickerUITests: UITestCase {
    private static let fills = ["volt": (0xc8, 0xf5, 0x42), "evergreen": (0x05, 0x72, 0x2f), "sunrise": (0xff, 0xc9, 0x27)]

    /// How many of iOS's "You have changed the icon" alerts the monitor `launch` registers has dismissed in this test.
    private var iconAlerts = 0
    private var monitorsIconAlerts = false

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ extra: [String], appearance: String = "Light", title: String = "Settings") -> XCUIApplication {
        if !monitorsIconAlerts {
            monitorsIconAlerts = true
            addUIInterruptionMonitor(withDescription: "icon changed") { [unowned self] alert in
                iconAlerts += 1
                alert.buttons.firstMatch.tap()
                return true
            }
        }
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "settings", "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", appearance] + extra
        app.launch()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 15), "Settings did not open")
        return app
    }

    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func tile(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let tile = app.buttons["light-theme-\(id)"]
        // Scroll until the tile sits whole above the floating tab bar, so a tap lands on it and a screenshot shows it.
        let tabBar = app.tabBars.firstMatch
        func clear() -> Bool { tile.exists && tile.frame.maxY < (tabBar.exists ? tabBar.frame.minY : app.frame.maxY) - 8 }
        for _ in 0..<6 where !clear() { app.swipeUp() }
        XCTAssertTrue(tile.exists, "Settings shows no \(id) light theme tile")
        return tile
    }

    /// Taps a theme tile, then waits until iOS's icon-changed alert, if the tap changed the icon, has come and been dismissed, so later taps
    /// and screenshots reach the page. Taps on the navigation bar let a pending alert interrupt and never land on a setting. Returns whether
    /// an alert came.
    @discardableResult
    private func pick(_ id: String, in app: XCUIApplication) -> Bool {
        let before = iconAlerts
        tile(id, in: app).tap()
        let deadline = Date().addingTimeInterval(8)
        while iconAlerts == before && Date() < deadline {
            app.navigationBars.firstMatch.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return iconAlerts > before
    }

    /// The colour of the Smallest text size row's icon tile, drawn in `accent-fill`: a point inside its left edge, clear of the glyph.
    private func rowTileColour(in app: XCUIApplication) -> (Int, Int, Int) {
        // PLListRow reads its icon tile and its words as one element, labelled with its title and subtitle, so that element starts at the
        // tile's left edge and the tile sits centred on its height. The element tree also lists the title and the subtitle under it, each
        // starting right of the tile: a query for the title alone finds the title and samples its words, not the tile.
        let row = app.staticTexts["Smallest text size, Charts never shrink below this"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Settings shows no Smallest text size row")
        // The row sits below the theme tiles; scroll until it is clear of the navigation bar and the tab bar.
        for _ in 0..<8 where !(row.isHittable && row.frame.minY > 150 && row.frame.maxY < 680) {
            if row.exists, row.frame.minY <= 150 { app.swipeDown() } else { app.swipeUp() }
        }
        let shot = XCUIScreen.main.screenshot().image
        let scale = shot.scale
        // Sample 4 pt inside the tile's left edge, clear of the glyph.
        let point = CGPoint(x: (row.frame.minX + 4) * scale, y: row.frame.midY * scale)
        guard let cg = shot.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return (-1, -1, -1) }
        let offset = Int(point.y) * cg.bytesPerRow + Int(point.x) * (cg.bitsPerPixel / 8)
        let bgra = cg.bitmapInfo.contains(.byteOrder32Little)
        let (r, g, b) = bgra ? (bytes[offset + 2], bytes[offset + 1], bytes[offset]) : (bytes[offset], bytes[offset + 1], bytes[offset + 2])
        return (Int(r), Int(g), Int(b))
    }

    private func assertTile(_ app: XCUIApplication, is expected: (Int, Int, Int), _ message: String) {
        let got = rowTileColour(in: app)
        let close = abs(got.0 - expected.0) <= 6 && abs(got.1 - expected.1) <= 6 && abs(got.2 - expected.2) <= 6
        XCTAssertTrue(close, "\(message): the Smallest text size row's icon tile is \(got), expected \(expected)")
    }

    func testAnUnknownSavedThemeFallsBackToVoltByDay() {
        let app = launch(["-lightTheme", "no-such-theme"])
        XCTAssertTrue(tile("volt", in: app).isSelected, "Volt by day is not selected when the saved theme is unknown")
        XCTAssertFalse(tile("evergreen", in: app).isSelected)
        XCTAssertFalse(tile("sunrise", in: app).isSelected)
        XCTAssertEqual(tile("volt", in: app).label, "Volt by day")
        assertTile(app, is: Self.fills["volt"]!, "unknown theme")
        shoot("light-theme-unknown-falls-back-to-volt")
    }

    func testTappingAThemeRecolorsAtOnceAndStaysAfterRelaunch() {
        var app = launch([])
        pick("volt", in: app)
        XCTAssertTrue(tile("volt", in: app).isSelected)
        assertTile(app, is: Self.fills["volt"]!, "Volt by day")
        shoot("light-theme-volt")

        pick("evergreen", in: app)
        XCTAssertTrue(tile("evergreen", in: app).isSelected, "Fresh evergreen is not selected after tapping it")
        XCTAssertFalse(tile("volt", in: app).isSelected)
        assertTile(app, is: Self.fills["evergreen"]!, "after tapping Fresh evergreen")
        shoot("light-theme-evergreen")

        app.terminate()
        app = launch([])
        XCTAssertTrue(tile("evergreen", in: app).isSelected, "Fresh evergreen is not selected after the app was closed and opened")
        assertTile(app, is: Self.fills["evergreen"]!, "after relaunch")
        shoot("light-theme-evergreen-after-relaunch")

        pick("sunrise", in: app)
        XCTAssertTrue(tile("sunrise", in: app).isSelected)
        assertTile(app, is: Self.fills["sunrise"]!, "after tapping Sunrise")
        shoot("light-theme-sunrise")

        // Dark mode keeps its own colours whatever the light theme: its fill is the dark palette's accent, #c8f542.
        app.terminate()
        app = launch([], appearance: "Dark")
        XCTAssertTrue(tile("sunrise", in: app).isSelected)
        assertTile(app, is: (0xc8, 0xf5, 0x42), "dark mode with Sunrise chosen")
        shoot("light-theme-sunrise-dark-mode")

        pick("volt", in: app)
    }

    func testThemeNamesAreDutchInDutch() {
        let app = launch(["-AppleLanguages", "(nl)", "-AppleLocale", "nl_NL", "-lightTheme", "volt"], title: "Instellingen")
        XCTAssertEqual(tile("volt", in: app).label, "Volt overdag")
        XCTAssertEqual(tile("evergreen", in: app).label, "Fris immergroen")
        XCTAssertEqual(tile("sunrise", in: app).label, "Zonsopgang")
        XCTAssertTrue(app.staticTexts["Licht thema"].exists, "the picker's heading is not Dutch")
        shoot("light-theme-picker-dutch")
    }

    /// Intent (captain, PLS-455 piece 2): picking a theme sets the app icon it names. iOS answers a changed icon with its own alert,
    /// so the alert showing is the proof it accepted the new icon; the Home Screen is photographed with the icon on it.
    func testPickingAThemeChangesTheAppIconAndBackAgain() {
        let app = launch([])
        // A run that stopped part way can leave another icon set; picking Volt by day puts the default icon back first.
        pick("volt", in: app)
        for (id, home) in [("sunrise", "app-icon-sunrise-home"), ("evergreen", "app-icon-evergreen-home"), ("volt", "app-icon-volt-home")] {
            XCTAssertTrue(pick(id, in: app), "iOS did not report changing the app icon for \(id)")
            XCUIDevice.shared.press(.home)
            sleep(1)
            shoot(home)
            app.activate()
            XCTAssertTrue(tile(id, in: app).isSelected)
        }
    }
}
