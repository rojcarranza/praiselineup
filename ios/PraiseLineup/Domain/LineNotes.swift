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

    /// The words one note shows on the chart: a teammate's carries their first name.
    static func shownText(_ note: LineNote) -> String {
        guard let author = note.author else { return note.text }
        return "\(String(author.split(separator: " ").first ?? "A teammate")): \(note.text)"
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

extension ChurchStore {
    /// This person's notes on a song, as the outbox sends them: the ones deleted and not yet gone from the server too.
    func rawLineNotes(_ songID: String) -> [LineNote] { state.lineNotes?[songID] ?? [] }

    /// This person's notes on a song.
    func lineNotes(_ songID: String) -> [LineNote] { rawLineNotes(songID).filter { $0.deleted != true } }

    /// Teammates' notes a leader shared on this song, as the server last sent them.
    func sharedLineNotes(_ songID: String) -> [LineNote] { state.sharedLineNotes?[songID] ?? [] }

    /// Every note the chart of this song shows: this person's, and the shared ones.
    func shownLineNotes(_ songID: String) -> [LineNote] { lineNotes(songID) + sharedLineNotes(songID) }

    /// This person's note at a place: the one stored there, or else one the song's chart now shows there because its line is gone.
    func lineNote(_ songID: String, section: Int, line: Int) -> LineNote? {
        let mine = lineNotes(songID)
        if let exact = mine.first(where: { $0.sits(at: section, line) }) { return exact }
        guard let lineCounts = song(songID)?.chart.sections.map(\.lines.count) else { return nil }
        return mine.first { LineNotes.resolved([$0], lineCounts: lineCounts).first?.sits(at: section, line) == true }
    }

    /// The sections as the song page and stage mode draw them: with the notes shown on them.
    func withLineNotes(_ sections: [ChartSectionModel], for song: Song) -> [ChartSectionModel] {
        let notes = shownLineNotes(song.id)
        guard !notes.isEmpty else { return sections }
        return LineNotes.apply(notes, to: sections, lineCounts: song.chart.sections.map(\.lines.count))
    }

    /// Saves what was typed at a place; nothing but spaces deletes the note.
    func setLineNote(_ text: String, for songID: String, section: Int, line: Int) {
        let cleaned = LineNotes.cleaned(text)
        guard !cleaned.isEmpty else { return removeLineNote(for: songID, section: section, line: line) }
        updateLineNotes(songID) { notes in
            if let i = notes.firstIndex(where: { $0.sits(at: section, line) }) {
                notes[i].text = cleaned
                notes[i].deleted = nil
            } else {
                notes.append(LineNote(section: section, line: line, text: cleaned))
            }
        }
        queueLineNotes(songID)
    }

    /// Deletes this person's note at a place. One the server has, or may be making from a send under way, stays, marked, until the server
    /// has deleted it.
    func removeLineNote(for songID: String, section: Int, line: Int) {
        let sent = isSynced && ChurchState.isServerID(songID)
        updateLineNotes(songID) { notes in
            guard let i = notes.firstIndex(where: { $0.sits(at: section, line) }) else { return }
            if !sent && notes[i].noteID == nil && notes[i].replacesNoteID == nil { notes.remove(at: i) } else { notes[i].deleted = true }
        }
        queueLineNotes(songID)
    }

    /// The leader's Share with the team switch for a note, on the lineup song the song is on this Sunday. A note that named no lineup song,
    /// or another one, is made again, since the server cannot change which one a note names.
    func setLineNoteShared(_ shared: Bool, for songID: String, section: Int, line: Int, lineupSongID: String) {
        updateLineNotes(songID) { notes in
            guard let i = notes.firstIndex(where: { $0.sits(at: section, line) }) else { return }
            notes[i].shared = shared
            if shared && notes[i].lineupSongID != lineupSongID {
                notes[i].replacesNoteID = notes[i].noteID ?? notes[i].replacesNoteID
                notes[i].noteID = nil
                notes[i].lineupSongID = lineupSongID
            }
        }
        queueLineNotes(songID)
    }

    /// The server's note for a note of this person's, after it was sent: the note now goes by it.
    func recordLineNote(_ dto: NoteDTO, for songID: String, section: Int, line: Int) {
        updateLineNotes(songID) { notes in
            guard let i = notes.firstIndex(where: { $0.sits(at: section, line) }) else { return }
            notes[i].noteID = dto.id.uuidString
            notes[i].lineupSongID = dto.lineupSongID?.uuidString
            notes[i].replacesNoteID = nil
        }
    }

    /// The old note a shared note replaced is gone from the server.
    func clearLineNoteReplacement(for songID: String, section: Int, line: Int) {
        updateLineNotes(songID) { notes in
            if let i = notes.firstIndex(where: { $0.sits(at: section, line) }) { notes[i].replacesNoteID = nil }
        }
    }

    /// The note's server copy is gone (deleted here, or found gone): a note deleted here leaves, one still wanted is sent again as new.
    func forgetLineNoteCopy(for songID: String, section: Int, line: Int) {
        updateLineNotes(songID) { notes in
            guard let i = notes.firstIndex(where: { $0.sits(at: section, line) }) else { return }
            if notes[i].deleted == true { notes.remove(at: i) } else { notes[i].noteID = nil }
        }
    }

    /// Teammates' shared notes on a song, as the server last sent them.
    func setSharedLineNotes(_ notes: [LineNote], for songID: String) {
        mutate { state in
            var all = state.sharedLineNotes ?? [:]
            all[songID] = notes.isEmpty ? nil : notes
            state.sharedLineNotes = all.isEmpty ? nil : all
        }
    }

    private func updateLineNotes(_ songID: String, _ change: (inout [LineNote]) -> Void) {
        mutate { state in
            var notes = state.lineNotes?[songID] ?? []
            change(&notes)
            var all = state.lineNotes ?? [:]
            all[songID] = notes.isEmpty ? nil : notes
            state.lineNotes = all.isEmpty ? nil : all
        }
    }

    /// Notes on a song the server has go to it as song notes; without a group, or on a song only this device knows, they stay here.
    private func queueLineNotes(_ songID: String) {
        if ChurchState.isServerID(songID) { enqueue(.lineNote(songID)) }
    }
}
