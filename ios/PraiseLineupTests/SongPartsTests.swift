// Moved from ios/README.md, where this suite was described (README line 139):
//
// Also described together with `ListenFixesTests`: see the comment at the top of `ListenFixesTests.swift`.

import XCTest
@testable import PraiseLineup

/// PLS-786 piece 2: "the player bar shows a button per sung part from timed lyrics", in the order the recording sings them. The lyrics are the
/// real LRCLIB answer for the hymn "Great Is Thy Faithfulness" that `ChordTimingTests` holds: Verse 1, Chorus, Verse 2, then the Chorus again.
final class SongPartsTests: XCTestCase {
    private func parts(_ chart: String, lrc: String = ChordTimingTests.fullLrc) throws -> [SongPart] {
        SongParts.parts(sections: ChordPro.parse(chart).sections, beatsPerBar: 4, lyrics: try XCTUnwrap(TimedLyrics(lrc: lrc)), order: ChordPro.parse(chart).order)
    }

    func testPartsFollowTheRecordingsOrderWithEachChorusTime() throws {
        let found = try parts(ChordTimingTests.versesThenChorus)
        XCTAssertEqual(found.map(\.name), ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        for (second, expected) in zip(found.map(\.second), [8.88, 41.85, 81.99, 114.24]) { XCTAssertEqual(second, expected, accuracy: 0.001) }
        XCTAssertEqual(found.map(\.section), [0, 2, 1, 2], "each button names the chart section it is for")
        XCTAssertEqual(found.map(\.id), [0, 1, 2, 3])
    }

    /// A chart that writes the chorus first still lists the verse first: the recording sings it first.
    func testTheChartsWrittenOrderDoesNotOrderTheButtons() throws {
        let found = try parts(ChordTimingTests.chorusFirst)
        XCTAssertEqual(found.map(\.name), ["Verse 1", "Chorus", "Chorus"])
        XCTAssertEqual(found.first?.second, 8.88)
    }

    func testLyricsThatAreNotTheChartsWordsGiveNoParts() throws {
        let other = "[00:05.00]Amazing grace how sweet the sound\n[00:12.00]That saved a wretch like me\n[00:20.00]I once was lost but now am found\n[00:28.00]Was blind but now I see"
        XCTAssertEqual(try parts(ChordTimingTests.chart, lrc: other), [])
    }

    /// A section known only by a line far into it could start well before that line, so it gets no button.
    func testASectionMatchedOnlyByItsLastLineGetsNoButton() throws {
        let lastLineOnly = "[00:10.00]Great is Thy faithfulness, Lord, unto me\n[00:20.00]Great is Thy faithfulness, Lord, unto me"
        let found = try parts(ChordTimingTests.chart, lrc: lastLineOnly)
        XCTAssertFalse(found.contains { $0.name == "Chorus" })
    }
}
