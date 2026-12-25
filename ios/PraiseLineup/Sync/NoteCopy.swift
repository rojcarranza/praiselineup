import Domain
import Foundation

// The server's copy of one of this person's song notes (PLS-422, from the PLS-400 check). A drawing layer and a typed note are the same
// kind of thing to the server: one song note each, made once, patched on a change, deleted when erased, made again when the server cannot
// change what it names. This file names the steps once; `SyncEngine.sendNoteCopies` is the one loop that takes them for both.

/// What is kept here for one drawing layer or one typed note, as far as its server copy goes.
protocol NoteCopyRow {
    /// The song note that carries it, once the phone knows its id.
    var noteID: String? { get }
    /// The lineup song the note names; the server cannot change it afterwards.
    var lineupSongID: String? { get }
    /// A leader shared it with the team.
    var isShared: Bool { get }
    /// A note to delete before this one is sent again.
    var replacesNoteID: String? { get }
    /// Nothing is left to show (a drawing erased, a note deleted) but the server may still hold a copy.
    var isErased: Bool { get }
}

/// How the one send loop reads and writes one kind of row.
struct NoteCopyKind<Row: NoteCopyRow> {
    var rows: [Row]
    /// Whether a note the server holds, written by this person, is this row's copy.
    var isCopy: (Row, NoteDTO) -> Bool
    /// The body the note carries; nil sends nothing for this row.
    var body: (Row) -> String?
    /// What a first post names beyond the body: a typed note's section and line, a drawing none.
    var place: (Row) -> (section: Int?, line: Int?)
    var clearReplacement: (Row) -> Void
    var record: (Row, NoteDTO) -> Void
    var forget: (Row) -> Void
}

extension InkLayer: NoteCopyRow {
    var isShared: Bool { shared == true }
    var isErased: Bool { groups.isEmpty }
}

extension LineNote: NoteCopyRow {
    var isShared: Bool { shared == true }
    var isErased: Bool { deleted == true }
}
