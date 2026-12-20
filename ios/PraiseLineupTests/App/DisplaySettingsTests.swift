import XCTest

@testable import PraiseLineup

final class DisplaySettingsTests: XCTestCase {
    // Intent: Settings keeps Appearance, stage appearance, smallest text size and My part on the device.
    func testDisplaySettingsPersistAndClamp() {
        let suite = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let first = DisplaySettings(defaults: suite)
        XCTAssertEqual(first.appearance, .automatic)
        XCTAssertEqual(first.stageAppearance, .sameAsApp)
        XCTAssertEqual(first.smallestTextSize, 14)
        XCTAssertEqual(first.myPart, .chords)
        first.appearance = .dark
        first.stageAppearance = .light
        first.smallestTextSize = 16
        first.myPart = .drums
        let second = DisplaySettings(defaults: suite)
        XCTAssertEqual(second.appearance, .dark)
        XCTAssertEqual(second.stageAppearance, .light)
        XCTAssertEqual(second.smallestTextSize, 16)
        XCTAssertEqual(second.myPart, .drums)
        suite.set(99, forKey: "smallestTextSize")
        XCTAssertEqual(DisplaySettings(defaults: suite).smallestTextSize, DisplaySettings.maxTextSize)
    }

    // Intent (captain, PLS-666): stage mode follows the app's light or dark, so a person with a light app no longer gets a dark stage; a Dark or
    // Light chosen under the old key is not carried over, and on Automatic the stage sets no scheme so iOS decides live.
    func testStageLookFollowsTheAppUnlessChosen() {
        let suite = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        suite.set("Dark", forKey: "stageAppearance")
        XCTAssertEqual(DisplaySettings(defaults: suite).stageAppearance, .sameAsApp)
        XCTAssertNil(PLStageAppearance.sameAsApp.colorScheme(appearance: .automatic))
        XCTAssertEqual(PLStageAppearance.sameAsApp.colorScheme(appearance: .light), .light)
        XCTAssertEqual(PLStageAppearance.sameAsApp.colorScheme(appearance: .dark), .dark)
        for appearance in PLAppearance.allCases {
            XCTAssertEqual(PLStageAppearance.dark.colorScheme(appearance: appearance), .dark)
            XCTAssertEqual(PLStageAppearance.light.colorScheme(appearance: appearance), .light)
        }
    }

    // Intent (captain, PLS-455): the theme a person picks stays picked, Volt by day is the default, and a theme that is gone falls back to it.
    func testLightThemePersistsAndFallsBackToTheDefault() {
        defer { PLLightThemeState.shared.id = PLLightTheme.defaultID }
        let suite = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let first = DisplaySettings(defaults: suite)
        XCTAssertEqual(first.lightTheme, "volt")
        XCTAssertEqual(PLLightTheme.defaultID, "volt")
        first.lightTheme = "sunrise"
        XCTAssertEqual(PLLightThemeState.shared.id, "sunrise")
        XCTAssertEqual(DisplaySettings(defaults: suite).lightTheme, "sunrise")
        suite.set("gone", forKey: "lightTheme")
        XCTAssertEqual(DisplaySettings(defaults: suite).lightTheme, "volt")
    }
}
