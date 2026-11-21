import XCTest
@testable import PraiseLineup

/// Intent (PLS-422, from the PLS-400 check): a drawing layer and a typed note keep the server's copy by one set of rules, so a fix to one is
/// a fix to both. The phase is read from the row alone; SyncDrawingTests and SyncLineNoteTests drive the send loop against a stub server.
final class NoteCopyTests: XCTestCase {
    private func layer(groups: [InkGroup] = [InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data())],
                       noteID: String? = nil, replaces: String? = nil) -> InkLayer {
        InkLayer(key: "G", capo: 0, lyricsOnly: false, groups: groups, noteID: noteID, replacesNoteID: replaces)
    }

    private func note(deleted: Bool? = nil, noteID: String? = nil, replaces: String? = nil) -> LineNote {
        LineNote(section: 0, line: 0, text: "softly", noteID: noteID, replacesNoteID: replaces, deleted: deleted)
    }

    func testADrawingAndATypedNoteAreInTheSamePhaseWhenTheirRowsSayTheSame() {
        XCTAssertEqual(NoteCopyPhase.of(layer()), .unsent)
        XCTAssertEqual(NoteCopyPhase.of(note()), .unsent)
        XCTAssertEqual(NoteCopyPhase.of(layer(noteID: "n1")), .sent)
        XCTAssertEqual(NoteCopyPhase.of(note(noteID: "n1")), .sent)
        XCTAssertEqual(NoteCopyPhase.of(layer(noteID: nil, replaces: "n0")), .remaking)
        XCTAssertEqual(NoteCopyPhase.of(note(noteID: nil, replaces: "n0")), .remaking)
    }

    func testAnErasedRowIsErasingWhetherOrNotItsNoteIdIsKnown() {
        for id in [nil, "n1"] {
            XCTAssertEqual(NoteCopyPhase.of(layer(groups: [], noteID: id)), .erasing)
            XCTAssertEqual(NoteCopyPhase.of(note(deleted: true, noteID: id)), .erasing)
        }
        XCTAssertEqual(NoteCopyPhase.of(layer(groups: [], noteID: "n1", replaces: "n0")), .erasing, "erasing wins over a replaced note")
    }
}
