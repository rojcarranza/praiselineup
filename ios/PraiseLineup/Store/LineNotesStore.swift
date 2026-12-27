import ChordKit
import Domain
import Foundation

// The part of the line notes that lives in the store: kept apart from LineNotes.swift so the share extension compiles that file alone.

extension Store {
    /// This person's notes on a song, as the outbox sends them: the ones deleted and not yet gone from the server too.
    func rawLineNotes(_ songID: String) -> [LineNote] { reading(.inkNotes) { $0.lineNotes[songID] ?? [] } }

    /// This person's notes on a song.
    func lineNotes(_ songID: String) -> [LineNote] { rawLineNotes(songID).filter { $0.deleted != true } }

    /// Teammates' notes a leader shared on this song, as the server last sent them.
    func sharedLineNotes(_ songID: String) -> [LineNote] { reading(.inkNotes) { $0.sharedLineNotes[songID] ?? [] } }

    /// Every note the chart of this song shows: this person's, and the shared ones.
    func shownLineNotes(_ songID: String) -> [LineNote] { lineNotes(songID) + sharedLineNotes(songID) }

    /// This person's notes that show at a place: the one stored there first, then ones the song's chart moved there because their line is gone.
    func lineNotes(_ songID: String, section: Int, line: Int) -> [LineNote] {
        let notes = rawLineNotes(songID)
        return LineNotes.shownAt(notes, section: section, line: line, lineCounts: lineCounts(songID)).map { notes[$0] }
    }

    /// This person's note at a place.
    func lineNote(_ songID: String, section: Int, line: Int) -> LineNote? { lineNotes(songID, section: section, line: line).first }

    /// The sections as the song page and stage mode draw them: with the notes shown on them.
    func withLineNotes(_ sections: [ChartSectionModel], for song: Song) -> [ChartSectionModel] {
        let notes = shownLineNotes(song.id)
        guard !notes.isEmpty else { return sections }
        return LineNotes.apply(notes, to: sections, lineCounts: song.chart.sections.map(\.lines.count))
    }

    /// Saves what was typed at a place; nothing but spaces deletes the note. The place keeps one note: others the chart moved there are deleted,
    /// and it stays shared only when all of them were.
    func setLineNote(_ text: String, for songID: String, section: Int, line: Int) {
        let cleaned = LineNotes.cleaned(text)
        guard !cleaned.isEmpty else { return removeLineNote(for: songID, section: section, line: line) }
        let counts = lineCounts(songID)
        let sent = sendsLineNotes(songID)
        updateLineNotes(songID) { notes in
            let here = LineNotes.shownAt(notes, section: section, line: line, lineCounts: counts)
            if let i = here.first ?? notes.firstIndex(where: { $0.sits(at: section, line) }) {
                // Read from the notes shown, so a deleted note still waiting for the server brings no shared mark back to a new text.
                notes[i].shared = LineNotes.staysShared(here.map { notes[$0] }) ? true : nil
                notes[i].text = cleaned
                notes[i].deleted = nil
                Self.drop(Array(here.dropFirst()), from: &notes, sent: sent)
            } else {
                notes.append(LineNote(section: section, line: line, text: cleaned))
            }
        }
        queueLineNotes(songID)
    }

    /// Deletes this person's notes at a place. One the server has, or may be making from a send under way, stays, marked, until the server
    /// has deleted it.
    func removeLineNote(for songID: String, section: Int, line: Int) {
        let counts = lineCounts(songID)
        let sent = sendsLineNotes(songID)
        updateLineNotes(songID) { notes in
            Self.drop(LineNotes.shownAt(notes, section: section, line: line, lineCounts: counts), from: &notes, sent: sent)
        }
        queueLineNotes(songID)
    }

    /// The leader's Share with the team switch for the note at a place, on the lineup song the song is on this Sunday. A note that named no
    /// lineup song, or another one, is made again, since the server cannot change which one a note names.
    func setLineNoteShared(_ shared: Bool, for songID: String, section: Int, line: Int, lineupSongID: String) {
        let counts = lineCounts(songID)
        updateLineNotes(songID) { notes in
            guard let i = LineNotes.shownAt(notes, section: section, line: line, lineCounts: counts).first else { return }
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
            var all = state.sharedLineNotes
            all[songID] = notes.isEmpty ? nil : notes
            state.sharedLineNotes = all
        }
    }

    private func updateLineNotes(_ songID: String, _ change: (inout [LineNote]) -> Void) {
        mutate { state in
            var notes = state.lineNotes[songID] ?? []
            change(&notes)
            var all = state.lineNotes
            all[songID] = notes.isEmpty ? nil : notes
            state.lineNotes = all
        }
    }

    private func lineCounts(_ songID: String) -> [Int]? { song(songID)?.chart.sections.map(\.lines.count) }

    private func sendsLineNotes(_ songID: String) -> Bool { isSynced && SavedState.isServerID(songID) }

    private static func drop(_ indices: [Int], from notes: inout [LineNote], sent: Bool) {
        for i in indices.sorted(by: >) {
            if !sent && notes[i].noteID == nil && notes[i].replacesNoteID == nil { notes.remove(at: i) } else { notes[i].deleted = true }
        }
    }

    /// Notes on a song the server has go to it as song notes; without a group, or on a song only this device knows, they stay here.
    private func queueLineNotes(_ songID: String) {
        if SavedState.isServerID(songID) { enqueue(.lineNote(songID), forSong: songID) }
    }
}
