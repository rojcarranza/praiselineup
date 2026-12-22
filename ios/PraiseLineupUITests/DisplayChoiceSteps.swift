import XCTest

/// Settings' display choices, for the journeys that erase this device and check it starts again as a new install (the Start over, Sign out
/// and Delete questions erase "your settings"). A launch that passes My part, an appearance or a text size stands in for what the device
/// keeps, so these journeys leave those launch arguments out.
extension XCUIApplication {
    /// On Settings: My part on Drums, Dark, the Sunrise light theme (and its app icon), stage mode Light and the smallest text size at
    /// 17 pt, from wherever this simulator was left.
    func chooseDisplayChoices(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(buttons["my-part-drums"].waitForExistence(timeout: 10), "Settings shows My part", file: file, line: line)
        buttons["my-part-drums"].tap()
        displaySegment("appearance", "Dark").tap()
        let sunrise = buttons["light-theme-sunrise"]
        reveal(sunrise, file: file, line: line)
        // From Volt by day, so the pick always changes the app icon. The icon is the simulator's, not this launch's data root, so an
        // earlier test can have left Sunrise on it while the app's own choice reads Volt: the pick of Volt changes it back, or changes nothing.
        buttons["light-theme-volt"].tap()
        closeIconAlert()
        sunrise.tap()
        XCTAssertTrue(closeIconAlert(), "picking Sunrise changes the app icon", file: file, line: line)
        displaySegment("stage-appearance", "Light").tap()
        let larger = buttons["Increase"]
        let smaller = buttons["Decrease"]
        reveal(larger, file: file, line: line)
        // Down to the 12 pt floor, then five steps up.
        for _ in 0..<8 where !smallestTextSize(12).exists { smaller.tap() }
        for _ in 0..<5 { larger.tap() }
        let partAndLook = buttons["my-part-drums"].isSelected && displaySegment("appearance", "Dark").isSelected && sunrise.isSelected
        let stageAndSize = displaySegment("stage-appearance", "Light").isSelected && smallestTextSize(17).exists
        XCTAssertTrue(partAndLook && stageAndSize, "the choices took", file: file, line: line)
    }

    /// Closes iOS's "You have changed the icon" alert, which follows each change of the app icon; answers whether one came within 8 seconds.
    /// It answers once the alert has gone: while it shows, iOS draws the status bar for the alert, black over Welcome's dark green.
    @discardableResult
    func closeIconAlert() -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if let alert = [alerts.firstMatch, springboard.alerts.firstMatch].first(where: \.exists) {
                alert.buttons.firstMatch.tap()
                return alert.waitForNonExistence(timeout: 5)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    /// From Welcome after an erase, the way a new person reaches Settings: Get started, Just me, no instrument, then Practice's avatar.
    func openSettingsAsJustMe(file: StaticString = #filePath, line: UInt = #line) {
        buttons["Get started"].tap()
        buttons["choice-just-me"].tap()
        let skip = buttons["instrument-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "first run asks for an instrument", file: file, line: line)
        skip.tap()
        let settings = buttons.matching(NSPredicate(format: "label BEGINSWITH 'Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "Practice's avatar opens Settings", file: file, line: line)
        settings.tap()
        XCTAssertTrue(buttons["my-part-guitar"].waitForExistence(timeout: 5), "Settings shows My part", file: file, line: line)
    }

    /// A new install's choices, on Settings: My part on Guitar (chords, with guitar diagrams), Automatic, the Volt by day light theme, stage
    /// mode the same as the app, and the smallest text size at 14 pt, the design's chart-size-min.
    func assertNewInstallChoices(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(buttons["my-part-guitar"].waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(buttons["my-part-guitar"].isSelected, "My part is not back on Guitar \(when)", file: file, line: line)
        XCTAssertTrue(displaySegment("appearance", "Automatic").isSelected, "the appearance is not back on Automatic \(when)", file: file, line: line)
        XCTAssertTrue(buttons["light-theme-volt"].isSelected, "the light theme is not back on Volt by day \(when)", file: file, line: line)
        let sameAsApp = displaySegment("stage-appearance", "Same as app").isSelected
        XCTAssertTrue(sameAsApp, "stage mode does not look the same as the app \(when)", file: file, line: line)
        reveal(buttons["Increase"], file: file, line: line)
        XCTAssertTrue(smallestTextSize(14).exists, "the smallest text size is not back on 14 pt \(when)", file: file, line: line)
    }

    /// In Tools: the metronome's Drum beat sound, then back to Settings: on an iPhone through Practice, on whose page stack Settings stays
    /// open, and on an iPad through the sidebar's Settings row.
    func chooseDrumBeat(file: StaticString = #filePath, line: UInt = #line) {
        section("Tools").tap()
        let drums = buttons["Drum beat"]
        XCTAssertTrue(drums.waitForExistence(timeout: 10), "Tools shows the metronome's sounds", file: file, line: line)
        drums.tap()
        XCTAssertTrue(drums.isSelected, "Drum beat took", file: file, line: line)
        section(UIDevice.current.userInterfaceIdiom == .pad ? "Settings" : "Practice").tap()
    }

    /// In Tools: the metronome on Click, a new install's sound.
    func assertClickSound(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        section("Tools").tap()
        let click = buttons["Click"]
        XCTAssertTrue(click.waitForExistence(timeout: 10), "Tools shows the metronome's sounds", file: file, line: line)
        XCTAssertTrue(click.isSelected, "the metronome is not back on Click \(when)", file: file, line: line)
    }

    private func displaySegment(_ id: String, _ label: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", id, label)).firstMatch
    }

    /// The smallest text size stepper reads its number and its unit as one element.
    private func smallestTextSize(_ points: Int) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["\(points) pt", "\(points), pt"])).firstMatch
    }
}
