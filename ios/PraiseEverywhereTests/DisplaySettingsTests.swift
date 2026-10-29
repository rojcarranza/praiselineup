import XCTest
@testable import PraiseEverywhere

final class DisplaySettingsTests: XCTestCase {
    // Intent: Settings keeps Appearance, stage appearance, smallest text size and My part on the device.
    func testDisplaySettingsPersistAndClamp() {
        let suite = UserDefaults(suiteName: "pe-test-\(UUID().uuidString)")!
        let first = DisplaySettings(defaults: suite)
        XCTAssertEqual(first.appearance, .automatic)
        XCTAssertEqual(first.stageAppearance, .dark)
        XCTAssertEqual(first.smallestTextSize, 14)
        XCTAssertEqual(first.myPart, .chords)
        first.appearance = .dark; first.stageAppearance = .light; first.smallestTextSize = 16; first.myPart = .drums
        let second = DisplaySettings(defaults: suite)
        XCTAssertEqual(second.appearance, .dark)
        XCTAssertEqual(second.stageAppearance, .light)
        XCTAssertEqual(second.smallestTextSize, 16)
        XCTAssertEqual(second.myPart, .drums)
        suite.set(99, forKey: "smallestTextSize")
        XCTAssertEqual(DisplaySettings(defaults: suite).smallestTextSize, DisplaySettings.maxTextSize)
    }
}
