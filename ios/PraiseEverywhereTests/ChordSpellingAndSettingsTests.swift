import XCTest
@testable import PraiseEverywhere

final class ChordSpellingAndSettingsTests: XCTestCase {
    // Intent: the design's ChordChart takes `transpose` and `capo` and spells chords with real accidentals (readme: "B♭, F♯").
    func testChartTransposeAndCapoSpellChords() {
        XCTAssertEqual(PEChordSpelling.shift("G", by: 2, flats: false), "A")
        XCTAssertEqual(PEChordSpelling.shift("Em", by: 2, flats: false), "F♯m")
        XCTAssertEqual(PEChordSpelling.shift("D", by: 3, flats: true), "F")
        XCTAssertEqual(PEChordSpelling.shift("C/E", by: 1, flats: true), "D♭/F")
        XCTAssertEqual(PEChordSpelling.shift("G7", by: -2, flats: false), "F7")
        XCTAssertEqual(PEChordSpelling.shift("G", by: 0, flats: false), "G")
        // Capo 2 on a song in A: the chart shows G shapes (transpose 0, capo 2).
        XCTAssertEqual(PEChordSpelling.shift("A", by: 0 - 2, flats: false), "G")
    }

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
