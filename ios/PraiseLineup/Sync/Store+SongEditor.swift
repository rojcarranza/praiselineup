import Domain
import Foundation

/// The song as the song editor opened on it, and the server's version of it then; the version is nil for a song the server did not hold yet.
struct SongEditorOpening {
    let song: Song
    let version: Int?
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
        // The version also moves when this person's own save is answered, which leaves the words as they were: both must differ.
        guard let stored = self.song(song.id), let version = songVersion(song.id), version != opening.version,
            shared(stored) != shared(opening.song)
        else {
            saveEdited(song)
            return
        }
        // With nothing typed there are no words of this person's to ask about, and saving would put the old ones back.
        let untouched = SongEditorDraft(song: opening.song).song(existing: stored, id: song.id)
        guard shared(song) != shared(untouched) else { return }
        var asked = false
        mutate { asked = $0.askWhoseChart(mine: song) }
        if !asked { saveEdited(song) }
    }

    /// What a save of `song` sends the server: all of it a teammate can have changed.
    private func shared(_ song: Song) -> SongBody { state.songBody(song, baseVersion: nil) }
}
