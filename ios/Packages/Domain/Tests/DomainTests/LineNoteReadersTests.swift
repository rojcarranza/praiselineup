// who the note sheet says reads the note (`LineNoteReadersTests`: for every mix of up to three notes at a place and
// every state of the Share switch, the words match who reads the note before and after Save)

import Testing

@testable import Domain

/// Intent (PRD 6.6 rule 3): the note sheet never says that only its author sees a note the team reads once it is saved, and says when Save
/// takes a note away from the team.
struct LineNoteReadersTests {
    @Test func theSheetSaysWhoReadsTheNoteAfterSave() throws {
        let counts = [2]
        let heading = LineNote.heading
        let kinds: [Bool??] = [nil, .some(nil), .some(false), .some(true)]
        for own in kinds {
            for moved in kinds {
                for alsoMoved in kinds {
                    let notes = zip([heading, 90, 91], [own, moved, alsoMoved]).compactMap { line, kind in
                        kind.map { LineNote(section: 0, line: line, text: "note \(line)", shared: $0) }
                    }
                    for share in [nil, false, true] as [Bool?] {
                        var after = LineNotes.saved("words", in: notes, section: 0, line: heading, lineCounts: counts, sent: true)
                        if let share {
                            after = LineNotes.sharing(share, in: after, section: 0, line: heading, lineCounts: counts, lineupSongID: "lineup song")
                        }
                        let kept = try #require(after.first { $0.deleted != true })
                        let teamReadsNow = notes.contains { $0.shared == true }
                        let expected: LineNoteReaders = kept.shared == true ? .team : teamReadsNow ? .authorOnceSaved : .author
                        #expect(LineNotes.readers(of: notes.map(\.shared), share: share) == expected, "\(notes), switch \(String(describing: share))")
                    }
                }
            }
        }
    }
}
