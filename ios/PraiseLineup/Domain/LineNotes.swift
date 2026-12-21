import ChordKit
import Foundation

// Typed notes on a song's chart (PRD 6.1 C "Notes in songs", Q17). A person taps a line or a section's heading and types "softly here".
// The note is theirs alone: it goes to the server as a song note that only its author reads, so it follows them to their other devices.
// A leader can share the note on a song that is on a date's lineup, and then everyone playing that date sees it with the leader's name.
// A note is stored apart from the ChordPro text, addressed like ink and chord marks by section and line in the song's chart (the section
// counted before repeats are folded away), so editing the chart never edits a note: one whose line is gone moves to the start of its section.

/// One typed note on one line, or on a section's heading (`line` is `LineNote.heading`).
struct LineNote: Codable, Hashable {
    /// The line number a note on a section's heading has.
    static let heading = -1
    /// The longest note, in characters.
    static let limit = 300

    var section: Int
    var line: Int
    var text: String
    /// The song note on the server that carries this note, once it has been sent; nil for a note the server never hears of (no group, a song
    /// the server does not have).
    var noteID: String?
    /// The lineup song the note names: set when the note is first made while the song is on this Sunday's lineup, and when a leader shares it.
    /// Only a note that names one can be shared.
    var lineupSongID: String?
    /// A leader shared this note with the team on that lineup song.
    var shared: Bool?
    /// A note to delete before this one is sent again: it named no lineup song, or another one, and the server cannot change that.
    var replacesNoteID: String?
    /// Deleted here, and waiting to be deleted on the server.
    var deleted: Bool?
    /// On a teammate's shared note, who wrote it. This person's own notes have none.
    var author: String?

    var isHeading: Bool { line == Self.heading }
    func sits(at section: Int, _ line: Int) -> Bool { self.section == section && self.line == line }
}

enum LineNotes {
    /// What a person typed, cleaned up: the ends trimmed, cut to the limit; empty means no note.
    static func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(LineNote.limit))
    }

    /// Whether what was typed is longer than a note can be, so saving it would cut it.
    static func tooLong(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).count > LineNote.limit }

    /// The notes with the ones whose place changed with the chart moved to where they can show: a note whose line is gone is on its section's
    /// heading, and one whose section is gone is left out. `lineCounts` is the number of lines of each section of the song's chart.
    static func resolved(_ notes: [LineNote], lineCounts: [Int]) -> [LineNote] {
        notes.compactMap { note in
            guard lineCounts.indices.contains(note.section) else { return nil }
            var n = note
            if !n.isHeading && !(0..<lineCounts[note.section]).contains(n.line) { n.line = LineNote.heading }
            return n
        }
    }

    /// The indices of the notes, not deleted, that show at a place: the one stored there first, then the ones the chart moved there because
    /// their line is gone. Without the chart's `lineCounts`, only the one stored there.
    static func shownAt(_ notes: [LineNote], section: Int, line: Int, lineCounts: [Int]?) -> [Int] {
        let live = notes.indices.filter { notes[$0].deleted != true }
        let exact = live.filter { notes[$0].sits(at: section, line) }
        guard let lineCounts else { return exact }
        return exact
            + live.filter { !notes[$0].sits(at: section, line) && resolved([notes[$0]], lineCounts: lineCounts).first?.sits(at: section, line) == true }
    }

    /// The words one note shows on the chart: a teammate's carries their first name.
    static func shownText(_ note: LineNote) -> String {
        guard let author = note.author else { return note.text }
        return "\(String(author.split(separator: " ").first ?? Substring(String(localized: "A teammate")))): \(note.text)"
    }

    /// The chart's sections (repeats folded, each with its place in the song) with the notes on their lines and headings, shown as the
    /// chart's own note chips, after a `{comment}` the chart already has there. Notes the fit counts as it counts a comment.
    static func apply(_ notes: [LineNote], to sections: [ChartSectionModel], lineCounts: [Int]) -> [ChartSectionModel] {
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
