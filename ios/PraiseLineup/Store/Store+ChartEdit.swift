import Domain
import Foundation

/// What Edit chart's Save did, for the line beside the Save button.
enum ChartSaveOutcome: Equatable {
    /// The team's chart was saved as this version of the song.
    case saved(version: Int)
    /// Only this person's marks were saved.
    case savedMarks
    /// A teammate changed the song while the person edited: both versions wait on the question of whose to keep, and nothing was sent.
    case asked
    /// The song was deleted while the person edited it, and nothing was written: the page asks whether to save the change as a new song.
    case removed
    case nothing
}

extension Store {
    /// The one place Edit chart's Save is carried out (PLS-492, Newer chart). `ChartEditSession.save` decides what it is; this does it.
    /// A song edited on an old copy goes to the question of whose to keep, as a save the server answered 409 does, so a teammate's newer
    /// chart, tempo or title is never replaced unasked. The person's marks are written either way and found on the library's chart again.
    /// A save made after the server ended the sign-in goes to the song's group, which is hidden then, and so does its question. `group` is the
    /// one that was open when the session began: a song a teammate removed is in no group's list any more to find it by.
    func saveChart(_ session: inout ChartEditSession, openedIn group: UUID? = nil) -> ChartSaveOutcome {
        let ended = inEndedGroup(ofSong: session.song.id, openedIn: group) { $0.saveChart(&session, openedIn: group) }
        if let ended { return ended }
        // A first save answered while the session was open renamed the song: the session follows it, or Save would add a second song.
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        let stored = song(id)
        let effect = session.save(stored: stored, version: state.sync?.songVersions[id])
        guard effect != .nothing else { return .nothing }
        // A song whose group has left the phone has no question to wait in: another group's people would be asked about it, and a phone with no
        // group keeps none.
        let open = state.account?.church?.id
        let left = stored == nil && effect == .conflict && (state.sync == nil || (group ?? open) != open)
        guard effect != .askAsNew, !left else { return .removed }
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
        case .saveMarks, .askAsNew, .nothing:
            // The page's marks sit on the chart the session opened on; the library's may be newer.
            reconcileMarks(id)
        }
        session.markSaved()
        return outcome
    }

    /// Save as a new song, once Save answered `removed`. The song goes to the library it was in, with what the person had on it at its delete
    /// and what this session changed since. It takes its old id, which the delete left free: a setlist still finds it by that one. An id the
    /// server gave is a group's song to the server for good, so a song of one gets a new id.
    /// False when nothing was saved: the library takes no more songs, or Start over erased the song.
    func saveAsNew(_ session: inout ChartEditSession) -> Bool {
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        let own = session.saved.song.own == true
        // Nor does it go to the group open now, which never held it: a song that group's server deleted goes to the question instead.
        let elsewhere = session.isBehind(stored: nil, version: nil)
        guard song(id) == nil, elsewhere || session.isGone(stored: nil) else { return false }
        guard var mine = own ? deletedMarkup[id] : state.markup(on: id) else { return false }
        addTarget = elsewhere ? .mine : editorTarget(editing: session.saved.song, picked: nil)
        guard canAddNewSong else { return false }
        var settings = mine.prefs ?? SongPrefs()
        settings.marks = session.marks.isEmpty ? nil : session.marks
        settings.addedChords = session.added.isEmpty ? nil : session.added
        mine.prefs = settings
        for m in session.segmentMaps { mine.ink = mine.ink.following(m.map, section: m.section, line: m.line) }
        if elsewhere { session.follow(id: newSongID(ccli: nil, title: session.song.title)) }
        saveEdited(session.song)
        mutate { $0.takeMyPart(mine, to: session.song.id) }
        session.markSaved()
        return true
    }
}
