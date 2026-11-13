import XCTest
@testable import PraiseLineup

/// Intent (PLS-277 plan item): "the chart toolbar offers Nashville numbers, showing each chord as its number in the current key".
/// Expected numbers are written by hand from music theory, never derived from the code.
final class NashvilleTests: XCTestCase {
    func testNumbersInEveryKeyMatchTheKeyTable() {
        for (key, row) in ChordKitTests.keyTable {
            let display = ChordDisplay(writtenKey: key, key: key, nashville: true)
            XCTAssertEqual(display.shown(for: row.I), "1", key)
            XCTAssertEqual(display.shown(for: row.ii), "2m", key)
            XCTAssertEqual(display.shown(for: row.iii), "3m", key)
            XCTAssertEqual(display.shown(for: row.IV), "4", key)
            XCTAssertEqual(display.shown(for: row.V), "5", key)
            XCTAssertEqual(display.shown(for: row.vi), "6m", key)
        }
    }

    func testNumbersStayTheSameWhenTheKeyOrCapoMoves() {
        // Written in G, played in A with capo 2 (G shapes): the chart is still the 4 and the 5.
        let moved = ChordDisplay(writtenKey: "G", key: "A", capo: 2, nashville: true)
        XCTAssertEqual(moved.shown(for: "C"), "4")
        XCTAssertEqual(moved.shown(for: "D7"), "5⁷")
        XCTAssertEqual(moved.name(for: "C"), "C", "tapping a chord still names the chord itself")
    }

    func testChordsOutsideTheMajorScaleAndBassNotes() {
        let d = ChordDisplay(writtenKey: "C", key: "C", nashville: true)
        XCTAssertEqual(d.shown(for: "Bb"), "♭7")
        XCTAssertEqual(d.shown(for: "Eb"), "♭3")
        XCTAssertEqual(d.shown(for: "F#dim"), "♯4dim")
        XCTAssertEqual(d.shown(for: "Csus4"), "1sus⁴")
        XCTAssertEqual(d.shown(for: "G/B"), "5/7")
        XCTAssertEqual(d.shown(for: "(D/F#)"), "(2/♯4)")
        XCTAssertEqual(d.shown(for: "/E"), "/3")
        XCTAssertEqual(d.shown(for: "N.C."), "N.C.")
    }

    func testOffShowsTheChordNames() {
        let d = ChordDisplay(writtenKey: "G", key: "A")
        XCTAssertEqual(d.shown(for: "C"), "D")
    }
}
