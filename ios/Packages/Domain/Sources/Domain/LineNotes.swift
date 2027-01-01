import ChordKit
import Foundation

// Typed notes on a song's chart (PRD 6.1 C "Notes in songs", Q17). A person taps a line or a section's heading and types "softly here".
// The note is theirs alone: it goes to the server as a song note that only its author reads, so it follows them to their other devices.
// A leader can share the note on a song that is on a date's lineup, and then everyone playing that date sees it with the leader's name.
// A note is stored apart from the ChordPro text, addressed like ink and chord marks by section and line in the song's chart (the section
// counted before repeats are folded away), so editing the chart never edits a note: one whose line is gone moves to the start of its section.

/// One typed note on one line, or on a section's heading (`line` is `LineNote.heading`).
public struct LineNote: Codable, Hashable, Sendable {
    /// The line number a note on a section's heading has.
    public static let heading = -1
    /// The longest note, in characters.
    public static let limit = 300

    public var section: Int
    public var line: Int
    public var text: String
    /// The song note on the server that carries this note, once it has been sent; nil for a note the server never hears of (no group, a song
    /// the server does not have).
    public var noteID: String?
    /// The lineup song the note names: set when the note is first made while the song is on this Sunday's lineup, and when a leader shares it.
    /// Only a note that names one can be shared.
    public var lineupSongID: String?
    /// A leader shared this note with the team on that lineup song.
    public var shared: Bool?
    /// A note to delete before this one is sent again: it named no lineup song, or another one, and the server cannot change that.
    public var replacesNoteID: String?
    /// Deleted here, and waiting to be deleted on the server.
    public var deleted: Bool?
    /// Changed here since the server last took it.
    public var unsent: Bool?
    /// On a teammate's shared note, who wrote it. This person's own notes have none.
    public var author: String?

    public var isHeading: Bool { line == Self.heading }

    /// This note on another song that takes the place of this one; nil for one that was deleted. The server's copy cannot move to another
    /// song, and a note is shared on one song of a date, so the new song's note starts unsent and private.
    public var onNewSong: LineNote? { deleted == true ? nil : LineNote(section: section, line: line, text: text) }
    public func sits(at section: Int, _ line: Int) -> Bool { self.section == section && self.line == line }

    public init(
        section: Int, line: Int, text: String, noteID: String? = nil, lineupSongID: String? = nil, shared: Bool? = nil, replacesNoteID: String? = nil,
        deleted: Bool? = nil, author: String? = nil
    ) {
        self.section = section
        self.line = line
        self.text = text
        self.noteID = noteID
        self.lineupSongID = lineupSongID
        self.shared = shared
        self.replacesNoteID = replacesNoteID
        self.deleted = deleted
        self.author = author
    }
}

/// Who reads the note being typed at a place (`LineNotes.readers`).
public enum LineNoteReaders: Hashable, Sendable {
    case author
    /// The team reads some of it now, and Save stops that.
    case authorOnceSaved
    case team
}

public enum LineNotes: Sendable {
    /// What a person typed, cleaned up: the ends trimmed, cut to the limit; empty means no note.
    public static func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(LineNote.limit))
    }

    /// Whether what was typed is longer than a note can be, so saving it would cut it.
    public static func tooLong(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).count > LineNote.limit }

    /// The notes with the ones whose place changed with the chart moved to where they can show: a note whose line is gone is on its section's
    /// heading, and one whose section is gone is left out. `lineCounts` is the number of lines of each section of the song's chart.
    public static func resolved(_ notes: [LineNote], lineCounts: [Int]) -> [LineNote] {
        notes.compactMap { note in
            guard lineCounts.indices.contains(note.section) else { return nil }
            var n = note
            if !n.isHeading && !(0..<lineCounts[note.section]).contains(n.line) { n.line = LineNote.heading }
            return n
        }
    }

    /// The indices of the notes, not deleted, that show at a place: the one stored there first, then the ones the chart moved there because
    /// their line is gone. Without the chart's `lineCounts`, only the one stored there.
    public static func shownAt(_ notes: [LineNote], section: Int, line: Int, lineCounts: [Int]?) -> [Int] {
        let live = notes.indices.filter { notes[$0].deleted != true }
        let exact = live.filter { notes[$0].sits(at: section, line) }
        guard let lineCounts else { return exact }
        return exact
            + live.filter { !notes[$0].sits(at: section, line) && resolved([notes[$0]], lineCounts: lineCounts).first?.sits(at: section, line) == true }
    }

    /// The notes after Save at a place; nothing but spaces deletes what it shows. The place keeps one note: others the chart moved there are
    /// deleted. `sent` says the server may hold copies, so a deleted note stays, marked, until the server has deleted its own.
    public static func saved(_ text: String, in notes: [LineNote], section: Int, line: Int, lineCounts: [Int]?, sent: Bool) -> [LineNote] {
        let cleaned = cleaned(text)
        guard !cleaned.isEmpty else { return removed(from: notes, section: section, line: line, lineCounts: lineCounts, sent: sent) }
        let here = shownAt(notes, section: section, line: line, lineCounts: lineCounts)
        var out = notes
        guard let i = here.first ?? notes.firstIndex(where: { $0.sits(at: section, line) }) else {
            return notes + [LineNote(section: section, line: line, text: cleaned)]
        }
        // Read from the notes shown, so a deleted note still waiting for the server brings no shared mark back to a new text.
        out[i].shared = NoteSharing.stays(here.map { notes[$0].shared }) ? true : nil
        out[i].text = cleaned
        out[i].deleted = nil
        return dropping(Array(here.dropFirst()), from: out, sent: sent)
    }

    /// The notes after Delete at a place. One the server has, or may be making from a send under way, stays, marked, until the server has
    /// deleted it.
    public static func removed(from notes: [LineNote], section: Int, line: Int, lineCounts: [Int]?, sent: Bool) -> [LineNote] {
        dropping(shownAt(notes, section: section, line: line, lineCounts: lineCounts), from: notes, sent: sent)
    }

    /// The notes after the Share switch for a place, which acts on every note it shows. A note that named no lineup song, or another one, is made again, since the
    /// server cannot change which one a note names.
    public static func sharing(_ shared: Bool, in notes: [LineNote], section: Int, line: Int, lineCounts: [Int]?, lineupSongID: String) -> [LineNote] {
        var out = notes
        for i in shownAt(notes, section: section, line: line, lineCounts: lineCounts) {
            out[i].shared = shared
            if shared && out[i].lineupSongID != lineupSongID {
                out[i].replacesNoteID = out[i].noteID ?? out[i].replacesNoteID
                out[i].noteID = nil
                out[i].lineupSongID = lineupSongID
            }
        }
        return out
    }

    /// Who reads what the field of a place holds, for the sheet's words under it. `marks` are the shared marks of the notes the place shows,
    /// and `share` is the Share switch, nil where the sheet offers none: Save then keeps the note shared only when all of them were.
    public static func readers(of marks: [Bool?], share: Bool?) -> LineNoteReaders {
        if share ?? NoteSharing.stays(marks) { return .team }
        return marks.contains(true) ? .authorOnceSaved : .author
    }

    private static func dropping(_ indices: [Int], from notes: [LineNote], sent: Bool) -> [LineNote] {
        var out = notes
        for i in indices.sorted(by: >) {
            if !sent && out[i].noteID == nil && out[i].replacesNoteID == nil { out.remove(at: i) } else { out[i].deleted = true }
        }
        return out
    }

    /// The words one note shows on the chart: a teammate's carries their first name.
    public static func shownText(_ note: LineNote) -> String {
        guard let author = note.author else { return note.text }
        return "\(String(author.split(separator: " ").first ?? Substring(String(localized: "A teammate")))): \(note.text)"
    }

    /// The chart's sections (repeats folded, each with its place in the song) with the notes on their lines and headings, shown as the
    /// chart's own note chips, after a `{comment}` the chart already has there. Notes the fit counts as it counts a comment.
    public static func apply(_ notes: [LineNote], to sections: [ChartSectionModel], lineCounts: [Int]) -> [ChartSectionModel] {
        let notes = resolved(notes.filter { $0.deleted != true }, lineCounts: lineCounts)
        guard !notes.isEmpty else { return sections }
        func join(_ comment: String?, _ typed: [LineNote]) -> String? {
            guard !typed.isEmpty else { return comment }
            return ([comment].compactMap { $0 } + typed.map(shownText)).joined(separator: " · ")
        }
        var out = sections
        for i in out.indices {
            let origin = out[i].origin
            let here = notes.filter { $0.section == origin }
            guard !here.isEmpty else { continue }
            out[i].note = join(out[i].note, here.filter(\.isHeading))
            for j in out[i].lines.indices {
                out[i].lines[j].note = join(out[i].lines[j].note, here.filter { $0.line == out[i].lineOffset + j })
            }
        }
        return out
    }
}
