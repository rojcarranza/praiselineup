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
}
