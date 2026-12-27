import Foundation

/// What Edit chart's Save did, for the line beside the Save button.
enum ChartSaveOutcome: Equatable {
    /// The team's chart was saved as this version of the song.
    case saved(version: Int)
    /// Only this person's marks were saved.
    case savedMarks
    /// A teammate changed the song while the person edited: both versions wait on the question of whose to keep, and nothing was sent.
    case asked
    case nothing
}

extension Store {
    /// The one place Edit chart's Save is carried out (PLS-492, Newer chart). `ChartEditSession.save` decides what it is; this does it.
    /// A song edited on an old copy goes to the question of whose to keep, as a save the server answered 409 does, so a teammate's newer
    /// chart, tempo or title is never replaced unasked. The person's marks are written either way and found on the library's chart again.
    func saveChart(_ session: inout ChartEditSession) -> ChartSaveOutcome {
        // A first save answered while the session was open renamed the song: the session follows it, or Save would add a second song.
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        let stored = song(id)
        let effect = session.save(stored: stored, version: state.sync?.songVersions[id])
        guard effect != .nothing else { return .nothing }
        // What was marked on a song the group no longer has is held here for Bring mine back, and never sent for the removed song.
        let removed = stored == nil && effect == .conflict
        if session.marksChanged {
            if removed {
                holdMarks(session.marks, added: session.added, ofRemoved: id)
            } else {
                setMarks(session.marks, for: id)
                setAddedChords(session.added, for: id)
            }
        }
        if effect == .saveSong || effect == .conflict {
            for m in session.segmentMaps { remapInk(id, section: m.section, line: m.line, by: m.map, sends: !removed) }
        }
        var outcome = ChartSaveOutcome.savedMarks
        switch effect {
        case .saveSong:
            outcome = .saved(version: saveUnasked(session.song, openedOn: session.opening))
        case .conflict:
            // With no server copy to ask against, the edit is saved as usual rather than dropped.
            var asked = false
            mutate { asked = $0.askWhoseChart(mine: session.song, openedOn: session.opening) }
            outcome = asked ? .asked : .saved(version: saveUnasked(session.song, openedOn: session.opening))
        case .saveMarks, .nothing:
            // The page's marks sit on the chart the session opened on; the library's may be newer.
            reconcileMarks(id)
        }
        session.markSaved()
        return outcome
    }
}
