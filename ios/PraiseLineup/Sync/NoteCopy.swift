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
    /// Changed here since the server last took it.
    var unsent: Bool? { get set }
    /// Whether both are kept for the same place and hold the same.
    func says(_ other: Self) -> Bool
}

extension NoteCopyRow {
    /// Whether the server is still to hear of this row: one changed here, or one without a note of its own there.
    var waits: Bool { unsent == true || noteID == nil || replacesNoteID != nil }

    /// The server took the row as it was sent; what changed here since is still to go.
    mutating func taken(as sent: Self) { if says(sent) { unsent = nil } }
}

extension Array where Element: NoteCopyRow {
    /// These rows after a change here, the ones it changed marked.
    func markingChanges(since before: [Element]) -> [Element] {
        map { row in
            var row = row
            if !before.contains(where: { $0.says(row) }) { row.unsent = true }
            return row
        }
    }
}

extension SavedState {
    /// An app from before rows were marked kept none, and sent every row of a song whose change waited.
    mutating func migrateUnmarkedNotes() {
        for op in ([sync] + parked.values.map(\.rows.sync)).flatMap({ $0.map { Array($0.outbox) } ?? [] }) {
            switch op {
            case .ink(let id): ink[id] = ink[id].map(Self.marked)
            case .lineNote(let id): lineNotes[id] = lineNotes[id].map(Self.marked)
            default: break
            }
        }
    }

    private static func marked<Row: NoteCopyRow>(_ rows: [Row]) -> [Row] {
        rows.contains { $0.unsent == true } ? rows : rows.markingChanges(since: [])
    }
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
    func says(_ other: InkLayer) -> Bool { matches(other) && groups == other.groups && isShared == other.isShared }
}

extension LineNote: NoteCopyRow {
    var isShared: Bool { shared == true }
    var isErased: Bool { deleted == true }
    func says(_ other: LineNote) -> Bool {
        sits(at: other.section, other.line) && text == other.text && isShared == other.isShared && isErased == other.isErased
    }
}
