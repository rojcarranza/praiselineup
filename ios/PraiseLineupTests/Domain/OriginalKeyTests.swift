import XCTest

@testable import PraiseLineup

/// PLS-272: a song's original key is the recording's key; `key` stays the chart's written key.
final class OriginalKeyTests: XCTestCase {
    private func song(_ chordPro: String, key: String = "G") -> Song {
        Song(id: "x", title: "Holy Forever", artist: "Chris Tomlin", key: key, time: "4/4", bpm: 72, chordPro: chordPro)
    }

    func testOriginalKeyReadsFromTheChartAndStaysApartFromTheWrittenKey() {
        let s = song("{title: Holy Forever}\n{key: G}\n{original_key: Bb}\n\n[G]Holy")
        XCTAssertEqual(s.originalKey, "B♭")
        XCTAssertEqual(s.key, "G")
        XCTAssertNil(song("{title: Holy Forever}\n{key: G}\n\n[G]Holy").originalKey)
    }

    func testEditorWritesAndKeepsTheOriginalKeyAndLeavesItOutOfTheChartBody() {
        var draft = SongEditorDraft(song: song("{title: Holy Forever}\n{key: G}\n{original_key: A}\n\n[G]Holy"))
        XCTAssertEqual(draft.originalKey, "A")
        XCTAssertFalse(draft.text.contains("original_key"))
        XCTAssertEqual(draft.song(existing: nil, id: "x").originalKey, "A")
        draft.originalKey = ""
        XCTAssertNil(draft.song(existing: nil, id: "x").originalKey)
        draft.originalKey = "E♭"
        XCTAssertTrue(draft.song(existing: nil, id: "x").chordPro.contains("{original_key: Eb}"))
    }

    func testLookUpLinkSearchesTheTitleAndWriters() {
        let url = Song.originalKeySearch(title: "Holy Forever", writers: "Chris Tomlin")
        XCTAssertTrue(url?.absoluteString.contains("Holy") == true && url?.absoluteString.contains("original") == true)
    }

    func testOriginalKeyTrimsWhitespaceBeforeValidationAndNormalization() {
        let withLeadingSpace = song("{title: Holy Forever}\n{key: G}\n{original_key:  Eb}\n\n[G]Holy")
        XCTAssertEqual(withLeadingSpace.originalKey, "E♭")

        let withTrailingSpace = song("{title: Holy Forever}\n{key: G}\n{original_key: F# }\n\n[G]Holy")
        XCTAssertEqual(withTrailingSpace.originalKey, "F♯")

        // A recording key is read in the song's mode (issue #1006), so a minor recording key belongs to a song in a minor key.
        let withBothSpaces = song("{title: Holy Forever}\n{key: Em}\n{original_key:  Am  }\n\n[Em]Holy", key: "Em")
        XCTAssertEqual(withBothSpaces.originalKey, "Am")

        let invalidAfterTrim = song("{title: Holy Forever}\n{key: G}\n{original_key:  X  }\n\n[G]Holy")
        XCTAssertNil(invalidAfterTrim.originalKey)
    }
}
