import Foundation

/// What Edit chart's Save did, for the line beside the Save button.
enum ChartSaveOutcome: Equatable {
    /// The team's chart was saved as this version of the song.
    case saved(version: Int)
    /// Only this person's marks were saved.
    case savedMarks
    /// The team's chart moved on while the person edited: both charts wait on the question of whose to keep, and nothing was sent.
    case asked
    case nothing
}

extension ChurchStore {
    /// The one place Edit chart's Save is carried out (PLS-492, Newer chart). `ChartEditSession.save` decides what it is; this does it.
    /// A chart edited on an old copy goes to the question of whose to keep, as a save the server answered 409 does, so a teammate's newer
    /// chart is never replaced unasked. The person's marks are written either way and found on the library's chart again.
    func saveChart(_ session: inout ChartEditSession) -> ChartSaveOutcome {
        // A first save answered while the session was open renamed the song: the session follows it, or Save would add a second song.
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        let effect = session.save(stored: song(id), version: state.sync?.songVersions[id])
        guard effect != .nothing else { return .nothing }
        if session.marksChanged {
            setMarks(session.marks, for: id)
            setAddedChords(session.added, for: id)
        }
        if effect == .saveSong || effect == .conflict {
            for m in session.segmentMaps { remapInk(id, section: m.section, line: m.line, by: m.map) }
        }
        var outcome = ChartSaveOutcome.savedMarks
        switch effect {
        case .saveSong:
            outcome = .saved(version: saveEdited(session.song))
        case .conflict:
            // With no server copy to ask against, the edit is saved as usual rather than dropped.
            var asked = false
            mutate { asked = $0.askWhoseChart(mine: session.song) }
            outcome = asked ? .asked : .saved(version: saveEdited(session.song))
        case .saveMarks, .nothing:
            // The page's marks sit on the chart the session opened on; the library's may be newer.
            reconcileMarks(id)
        }
        session.markSaved()
        return outcome
    }
}
