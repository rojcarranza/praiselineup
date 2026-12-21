import XCTest

@testable import ChordKit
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

    func testKeysSpelledWithSharpsOrFlatsNumberTheirOwnChords() {
        // C♯ minor: i = C♯m, ♭III = E, ♭VI = A, ♭VII = B, v = G♯m.
        let cSharpMinor = ChordDisplay(writtenKey: "C#m", key: "C#m", nashville: true)
        XCTAssertEqual(cSharpMinor.shown(for: "C#m"), "1m")
        XCTAssertEqual(cSharpMinor.shown(for: "E"), "♭3")
        XCTAssertEqual(cSharpMinor.shown(for: "A"), "♭6")
        XCTAssertEqual(cSharpMinor.shown(for: "B"), "♭7")
        XCTAssertEqual(cSharpMinor.shown(for: "G#m"), "5m")
        // G♯ minor: i = G♯m, ♭III = B, iv = C♯m, ♭VI = E, ♭VII = F♯.
        let gSharpMinor = ChordDisplay(writtenKey: "G#m", key: "G#m", nashville: true)
        XCTAssertEqual(gSharpMinor.shown(for: "G#m"), "1m")
        XCTAssertEqual(gSharpMinor.shown(for: "B"), "♭3")
        XCTAssertEqual(gSharpMinor.shown(for: "C#m"), "4m")
        XCTAssertEqual(gSharpMinor.shown(for: "E"), "♭6")
        XCTAssertEqual(gSharpMinor.shown(for: "F#"), "♭7")
        // G♭ major: I = G♭, IV = C♭, V = D♭, vi = E♭m; the same chords spelled with sharps give the same numbers.
        let gFlat = ChordDisplay(writtenKey: "Gb", key: "Gb", nashville: true)
        XCTAssertEqual(gFlat.shown(for: "Gb"), "1")
        XCTAssertEqual(gFlat.shown(for: "Cb"), "4")
        XCTAssertEqual(gFlat.shown(for: "Db"), "5")
        XCTAssertEqual(gFlat.shown(for: "Ebm"), "6m")
        XCTAssertEqual(gFlat.shown(for: "F#"), "1")
        XCTAssertEqual(gFlat.shown(for: "C#/F"), "5/7")
    }

    func testOffShowsTheChordNames() {
        let d = ChordDisplay(writtenKey: "G", key: "A")
        XCTAssertEqual(d.shown(for: "C"), "D")
    }
}
