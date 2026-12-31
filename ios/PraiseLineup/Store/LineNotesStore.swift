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

    /// Saves what was typed at a place (`LineNotes.saved`).
    func setLineNote(_ text: String, for songID: String, section: Int, line: Int) {
        if inEndedGroup(ofSong: songID, { $0.setLineNote(text, for: songID, section: section, line: line) }) != nil { return }
        let counts = lineCounts(songID)
        let sent = sendsLineNotes(songID)
        changeLineNotes(songID) { LineNotes.saved(text, in: $0, section: section, line: line, lineCounts: counts, sent: sent) }
    }

    /// Deletes this person's notes at a place (`LineNotes.removed`).
    func removeLineNote(for songID: String, section: Int, line: Int) {
        if inEndedGroup(ofSong: songID, { $0.removeLineNote(for: songID, section: section, line: line) }) != nil { return }
        let counts = lineCounts(songID)
        let sent = sendsLineNotes(songID)
        changeLineNotes(songID) { LineNotes.removed(from: $0, section: section, line: line, lineCounts: counts, sent: sent) }
    }

    /// The leader's Share with the team switch for the note at a place, on the lineup song the song is on this Sunday (`LineNotes.sharing`).
    func setLineNoteShared(_ shared: Bool, for songID: String, section: Int, line: Int, lineupSongID: String) {
        let saved = inEndedGroup(ofSong: songID) {
            $0.setLineNoteShared(shared, for: songID, section: section, line: line, lineupSongID: lineupSongID)
        }
        if saved != nil { return }
        let counts = lineCounts(songID)
        changeLineNotes(songID) {
            LineNotes.sharing(shared, in: $0, section: section, line: line, lineCounts: counts, lineupSongID: lineupSongID)
        }
    }

    /// The server's note for a note of this person's, after it was sent: the note now goes by it.
    func recordLineNote(_ dto: NoteDTO, for songID: String, sent: LineNote) {
        updateLineNotes(songID) { notes in
            guard let i = notes.firstIndex(where: { $0.sits(at: sent.section, sent.line) }) else { return }
            notes[i].noteID = dto.id.uuidString
            notes[i].lineupSongID = dto.lineupSongID?.uuidString
            notes[i].replacesNoteID = nil
            notes[i].taken(as: sent)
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

    private func changeLineNotes(_ songID: String, _ change: ([LineNote]) -> [LineNote]) {
        updateLineNotes(songID) { $0 = change($0).markingChanges(since: $0) }
        queueLineNotes(songID)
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

    /// Notes on a song the server has go to it as song notes; without a group, or on a song only this device knows, they stay here.
    private func queueLineNotes(_ songID: String) {
        if SavedState.isServerID(songID) { enqueue(.lineNote(songID), forSong: songID) }
    }
}
