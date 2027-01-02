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
        let own = session.saved.song.own == true
        if !own, let ended = inEndedGroup(ofSong: session.song.id, openedIn: group, { $0.saveChart(&session, openedIn: group) }) { return ended }
        // A first save answered while the session was open renamed the song: the session follows it, or Save would add a second song.
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        let stored = song(id)
        let effect = session.save(stored: stored, version: state.sync?.songVersions[id])
        guard effect != .nothing else { return .nothing }
        guard effect != .askAsNew else { return .removed }
        // A group's words are saved nowhere but in their group: once it has left the phone, as after Sign out, the open group's people would be
        // asked about a song that is not theirs, and a phone with no group keeps no question.
        let open = state.account?.church?.id
        if stored == nil, effect == .conflict, state.sync == nil || (group ?? open) != open { return .nothing }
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
            for m in session.segmentMaps { remapInk(id, section: m.section, line: m.line, by: m.map, words: m.words, sends: !removed) }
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

    /// Save as a new song, once Save answered `removed` or the question about a page that is gone said so (`savesAsNew`). The song goes to the
    /// library it was in, with what the person had on it at its delete and what this session changed since. It takes its old id, which the delete
    /// left free: a setlist still finds it by that one. Only a song another library got under that id meanwhile gives it a new one.
    /// False when nothing was saved: the library takes no more songs, Start over erased the song, or it was a song of `group`, the one open when
    /// the session began, which this person cannot add to now.
    func saveAsNew(_ session: inout ChartEditSession, openedIn group: UUID?) -> Bool {
        let own = session.saved.song.own == true
        if !own, let ended = inEndedGroup(ofSong: session.song.id, openedIn: group, { $0.saveAsNew(&session, openedIn: group) }) { return ended }
        let id = state.currentSongID(session.song.id)
        session.follow(id: id)
        guard session.isGone(stored: song(id)), var mine = own ? deletedMarkup[id] : state.markup(on: id) else { return false }
        guard let place = placeToSaveAgain(session.saved.song, of: group) else { return false }
        // The pick is for the next song the person adds, and this one's group can be hidden.
        let picked = addPick
        defer { addPick = picked }
        addTarget = place
        guard canAddNewSong else { return false }
        var settings = mine.prefs ?? SongPrefs()
        settings.marks = session.marks.isEmpty ? nil : session.marks
        settings.addedChords = session.added.isEmpty ? nil : session.added
        mine.prefs = settings
        for m in session.segmentMaps { mine.ink = mine.ink.following(m.map, words: m.words, section: m.section, line: m.line) }
        session.follow(id: state.freeSongID(id))
        saveEdited(session.song)
        mutate { $0.takeMyPart(mine, to: session.song.id) }
        session.markSaved()
        return true
    }

    /// Whether the session's song was deleted and Save as a new song has a library to put it in, asked where the song was opened.
    func savesAsNew(_ session: ChartEditSession, openedIn group: UUID?) -> Bool {
        whereOpened(session.saved.song, in: group) { store in
            var session = session
            let id = store.currentSongID(session.song.id)
            session.follow(id: id)
            return session.isGone(stored: store.song(id)) && store.placeToSaveAgain(session.saved.song, of: group) != nil
        }
    }
}
