import Domain
import Foundation

/// The song as the song editor or Edit chart opened on it, and the server's version of it then; the version is nil for a song the server did
/// not hold yet. `chords` are the person's marks and added chords on their version: by Save, a pull may have matched the song's own to a
/// teammate's chart.
struct SongEditorOpening {
    let song: Song
    let version: Int?
    var chords = MyChords()
    /// The group whose library the song was in; nil for a song of no group.
    var group: UUID?

    /// Whether the team's song is another one than the editor opened on: `stored` is the library's song now and `now` its server version.
    /// A group's song the library no longer holds was removed, and Save would add it again.
    /// A save sends the song whole, so a teammate's new title or tempo counts as much as their chart (SongSync.tla, NoUnseenOverwrite).
    /// The version also moves when this person's own save is answered, and the server's copy of that save can be spelled another way, with
    /// the writers as its artist for one. So only words that are neither what was sent nor what comes back of it are a teammate's.
    /// A removed song brought back under the open editor is a new one, whose versions count from 1: its number says nothing beside `version`.
    func isBehind(stored: Song?, version now: Int?) -> Bool {
        guard let stored else { return SavedState.isServerID(song.id) && song.own != true }
        guard let now, now != version || stored.id != song.id else { return false }
        let held = SavedState.songBody(stored, baseVersion: nil)
        let opened = SavedState.songBody(song, baseVersion: nil)
        return held != opened && held != SavedState.songBody(SavedState.song(from: opened.kept), baseVersion: nil)
    }
}

extension Store {
    func editorOpening(_ song: Song) -> SongEditorOpening {
        SongEditorOpening(
            song: song, version: songVersion(song.id), chords: prefs(song.id).chords, group: song.own == true ? nil : contentState.account?.church?.id)
    }

    /// Where the song editor puts a new song. A song it opened that was removed before Save is saved again in the library it was in, whatever
    /// the plus last picked; a song written here goes to `picked`, or to the store's own target.
    func editorTarget(editing song: Song?, picked: AddTarget?) -> AddTarget {
        guard let song else { return picked ?? addTarget }
        guard song.own != true, let group = contentState.account?.church?.id else { return .mine }
        return .group(group)
    }

    /// Where a song that left the library under its editor is saved again: the library it was in, whatever the plus last picked. Nil for a
    /// group's song once this person cannot add to that group, since its words are saved nowhere else (docs/PRD.md section 6.6, rule 2). Asked
    /// again at Save, because the group or the person's role can go while the page stays open.
    func placeToSaveAgain(_ song: Song, of group: UUID?) -> AddTarget? {
        guard song.own != true, let group else { return .mine }
        return groupsToAddTo.contains { $0.id == group } ? .group(group) : nil
    }

    /// The song editor's Save of a song that is in the library. A draft filled before a teammate's newer version arrived is never sent
    /// over it unasked: it goes to the question a save the server answered 409 asks (SongSync.tla, NoUnseenOverwrite).
    func saveFromEditor(_ song: Song, openedOn opening: SongEditorOpening) {
        guard let stored = self.song(song.id), opening.isBehind(stored: stored, version: songVersion(song.id)) else {
            saveUnasked(song, openedOn: opening)
            return
        }
        // With nothing typed there are no words of this person's to ask about, and saving would put the old ones back.
        let untouched = SongEditorDraft(song: opening.song).song(existing: stored, id: song.id)
        guard SavedState.songBody(song, baseVersion: nil) != SavedState.songBody(untouched, baseVersion: nil) else { return }
        var asked = false
        mutate { asked = $0.askWhoseChart(mine: song, openedOn: opening) }
        if !asked { saveUnasked(song, openedOn: opening) }
    }

    /// The song editor's Save of a song that the server hid with its group, by ending the sign-in while the editor was open.
    /// False, with nothing saved, for any other song, one whose group has left the phone among them.
    func saveHidden(_ draft: SongEditorDraft, openedOn opening: SongEditorOpening) -> Bool {
        guard opening.song.own != true else { return false }
        let saved = inEndedGroup(ofSong: opening.song.id, openedIn: opening.group) { store in
            guard let stored = store.song(store.currentSongID(opening.song.id)) else { return false }
            store.saveFromEditor(draft.song(existing: stored, id: stored.id), openedOn: opening)
            return true
        }
        return saved ?? false
    }

    /// Saves what the song editor held when the server ended the sign-in, once the editor is gone: in the song's hidden group, or on the
    /// person's own song, which stayed. A song that was deleted meanwhile is added there again as a new one, as the question said
    /// (`savesAsNew`).
    func saveHeld(_ draft: SongEditorDraft, openedOn opening: SongEditorOpening) {
        whereOpened(opening.song, in: opening.group) { store in
            if let stored = store.song(store.currentSongID(opening.song.id)) {
                store.saveFromEditor(draft.song(existing: stored, id: stored.id), openedOn: opening)
            } else {
                store.saveHeldAsNew(draft, openedOn: opening)
            }
        }
    }

    private func saveHeldAsNew(_ draft: SongEditorDraft, openedOn opening: SongEditorOpening) {
        guard let place = placeToSaveAgain(opening.song, of: opening.group) else { return }
        // The pick is for the next song the person adds, and this one's group can be hidden.
        let picked = addPick
        defer { addPick = picked }
        addTarget = place
        guard canAddNewSong else { return }
        saveAgain(draft, as: newSongID(ccli: draft.ccli, title: draft.title), openedOn: opening)
    }

    /// Whether the song the editor opened on was deleted and has a library to be added to again, asked where it was opened.
    func savesAsNew(_ opening: SongEditorOpening) -> Bool {
        whereOpened(opening.song, in: opening.group) { store in
            store.song(store.currentSongID(opening.song.id)) == nil && store.placeToSaveAgain(opening.song, of: opening.group) != nil
        }
    }

    /// Saves the person's version with nobody to ask about it. Another chart can still have come into the library since they opened the song:
    /// their other device's, when the song is their own. Matched to that one, the song's chords may have lost some of theirs.
    @discardableResult func saveUnasked(_ song: Song, openedOn opening: SongEditorOpening) -> Int {
        let sameChart = self.song(song.id)?.chordPro == opening.song.chordPro
        let number = saveEdited(song)
        guard !sameChart else { return number }
        mutate { $0.takeBack(opening.chords, on: song.id) }
        reconcileMarks(song.id)
        return number
    }

    /// The song editor's Save as a new song: what the editor holds, with everything it leaves alone as the opened song had it.
    @discardableResult func saveAgain(_ draft: SongEditorDraft, as id: String, openedOn opening: SongEditorOpening) -> Song {
        let song = draft.songAgain(of: opening.song, id: id)
        saveAgain(song, openedOn: opening)
        return song
    }

    /// Saves `song` as the new one, of a song that left the library while the editor was open. A teammate can have changed it before
    /// it left, so the chords this person had on it come from `opening`.
    func saveAgain(_ song: Song, openedOn opening: SongEditorOpening) {
        // Read before the save: a song the editor opened on before its first save was answered had this same local id, which then names the new one.
        let old = state.currentSongID(opening.song.id)
        saveEdited(song)
        if opening.song.own == true {
            // Nothing is left of a song from before Start over.
            guard let mine = deletedMarkup[old] else { return }
            mutate { $0.takeMyPart(mine, to: song.id) }
        } else {
            mutate { $0.takeMyPart(from: old, removed: opening.song, to: song.id) }
        }
        mutate { $0.takeBack(opening.chords, on: song.id) }
        reconcileMarks(song.id)
    }
}

extension SavedState {
    /// A removed song saved again has a new id: this person's settings, chord marks, added chords, typed notes and drawings go along. They are
    /// copied, since an archived song still stands on the dates that played it. A teammate's shared notes and drawings stay behind: they are
    /// shared on the old song only.
    /// `removed` is the old song as this phone last knew it.
    mutating func takeMyPart(from old: String, removed: Song, to new: String) {
        guard old != new else { return }
        takeMyPart(markup(on: old, removed: removed), to: new)
    }

    mutating func takeMyPart(_ mine: SongMarkup, to new: String) {
        // A full library takes no new song, and then there is none to give anything to.
        guard let song = customSong(new) else { return }
        // The new song's first save gives it the server's id, and `renameSong` then counts its marks as unsent.
        if let settings = mine.prefs { prefs[new] = settings }
        if let old = mine.song { correctKeyName(from: old, to: song) }
        let drawn = mine.ink.compactMap(\.onNewSong).map { layer -> InkLayer in
            var layer = layer
            layer.chart = layer.chart ?? mine.song.map(KeyedChart.init)
            return layer
        }
        if !drawn.isEmpty { ink[new] = drawn }
        let noted = mine.lineNotes.compactMap(\.onNewSong)
        if !noted.isEmpty { lineNotes[new] = noted }
    }

    /// The library's song is the person's own version again, so what they had on its chords comes back.
    mutating func takeBack(_ mine: MyChords, on id: String) {
        guard let song = customSong(id) else { return }
        let before = prefs[id] ?? SongPrefs()
        var now = before
        now.takeBack(mine, on: song.chart.sections)
        if now != before { prefs[id] = now }
    }
}
