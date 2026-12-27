import Domain
import Foundation

/// The song as the song editor or Edit chart opened on it, and the server's version of it then; the version is nil for a song the server did
/// not hold yet.
struct SongEditorOpening {
    let song: Song
    let version: Int?

    /// Whether the team's song is another one than the editor opened on: `stored` is the library's song now and `now` its server version.
    /// A group's song the library no longer holds was removed, and Save would add it again.
    /// A save sends the song whole, so a teammate's new title or tempo counts as much as their chart (SongSync.tla, NoUnseenOverwrite).
    /// The version also moves when this person's own save is answered, and the server's copy of that save can be spelled another way, with
    /// the writers as its artist for one. So only words that are neither what was sent nor what comes back of it are a teammate's.
    func isBehind(stored: Song?, version now: Int?) -> Bool {
        guard let stored else { return SavedState.isServerID(song.id) && song.own != true }
        guard let now, now != version else { return false }
        let held = SavedState.songBody(stored, baseVersion: nil)
        let opened = SavedState.songBody(song, baseVersion: nil)
        return held != opened && held != SavedState.songBody(SavedState.song(from: opened.kept), baseVersion: nil)
    }
}

extension Store {
    func editorOpening(_ song: Song) -> SongEditorOpening {
        SongEditorOpening(song: song, version: songVersion(song.id))
    }

    /// Where the song editor puts a new song. A song it opened that was removed before Save is saved again in the library it was in, whatever
    /// the plus last picked; a song written here goes to `picked`, or to the store's own target.
    func editorTarget(editing song: Song?, picked: AddTarget?) -> AddTarget {
        guard let song else { return picked ?? addTarget }
        guard song.own != true, let group = contentState.account?.church?.id else { return .mine }
        return .group(group)
    }

    /// The song editor's Save of a song that is in the library. A draft filled before a teammate's newer version arrived is never sent
    /// over it unasked: it goes to the question a save the server answered 409 asks (SongSync.tla, NoUnseenOverwrite).
    func saveFromEditor(_ song: Song, openedOn opening: SongEditorOpening) {
        guard let stored = self.song(song.id), opening.isBehind(stored: stored, version: songVersion(song.id)) else {
            saveEdited(song)
            return
        }
        // With nothing typed there are no words of this person's to ask about, and saving would put the old ones back.
        let untouched = SongEditorDraft(song: opening.song).song(existing: stored, id: song.id)
        guard SavedState.songBody(song, baseVersion: nil) != SavedState.songBody(untouched, baseVersion: nil) else { return }
        var asked = false
        mutate { asked = $0.askWhoseChart(mine: song, openedOn: opening) }
        if !asked { saveEdited(song) }
    }

    /// The song editor's Save as a new song, of a song that left the library while the editor was open.
    func saveAgain(_ song: Song, openedOn opening: SongEditorOpening) {
        // Read before the save: a song the editor opened on before its first save was answered had this same local id, which then names the new one.
        let old = state.currentSongID(opening.song.id)
        saveEdited(song)
        if opening.song.own == true {
            if let mine = deletedMarkup[old] { mutate { $0.takeMyPart(mine, to: song.id) } }
        } else {
            mutate { $0.takeMyPart(from: old, to: song.id) }
        }
        reconcileMarks(song.id)
    }
}

extension SavedState {
    /// A removed song saved again has a new id: this person's settings, chord marks, added chords, typed notes and drawings go along. They are
    /// copied, since an archived song still stands on the dates that played it. A teammate's shared notes and drawings stay behind: they are
    /// shared on the old song only.
    mutating func takeMyPart(from old: String, to new: String) {
        guard old != new else { return }
        takeMyPart(markup(on: old), to: new)
    }

    mutating func takeMyPart(_ mine: SongMarkup, to new: String) {
        // A full library takes no new song, and then there is none to give anything to.
        guard customSong(new) != nil else { return }
        // The new song's first save gives it the server's id, and `renameSong` then counts its marks as unsent.
        if let settings = mine.prefs { prefs[new] = settings }
        let drawn = mine.ink.compactMap(\.onNewSong)
        if !drawn.isEmpty { ink[new] = drawn }
        let noted = mine.lineNotes.compactMap(\.onNewSong)
        if !noted.isEmpty { lineNotes[new] = noted }
    }
}
