import ChordKit
import Domain
import Foundation

/// A song as it was before something that may put another copy of it in the library, with the drawings on it, this person's and the
/// ones teammates share, which go by the name of a key.
struct SongNamedByKey {
    var song: Song
    var ink: [InkLayer]
    var sharedInk: [InkLayer]
}

extension Store {
    /// Every song with a drawing on it, before something that may replace songs.
    func songsNamedByKey() -> [SongNamedByKey] {
        reading(.songs, .groups, .inkNotes) { state in
            let named = Set(state.ink.keys).union(state.sharedInk.keys)
            return state.renamableSongs(among: named).compactMap { song in
                let old = SongNamedByKey(song: song, ink: state.ink[song.id] ?? [], sharedInk: state.sharedInk[song.id] ?? [])
                return old.ink.isEmpty && old.sharedInk.isEmpty ? nil : old
            }
        }
    }

    /// After songs were replaced, by whoever changed them: where the song's key has another name now, the drawings take the name that
    /// plays the chords they were made on. What came along with the change is left as it came.
    func followKeyNames(from before: [SongNamedByKey]) {
        guard !before.isEmpty else { return }
        let ids = Set(before.flatMap { [$0.song.id, currentSongID($0.song.id)] })
        let now = reading(.songs, .groups) { $0.renamableSongs(among: ids) }
        let songs = Dictionary(now.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for old in before {
            guard let song = songs[old.song.id] ?? songs[currentSongID(old.song.id)], KeyNames.index(of: song.key) != KeyNames.index(of: old.song.key)
            else { continue }
            let id = song.id
            if let layers = followed(state.sharedInk[id] ?? [], held: old.sharedInk, from: old.song, to: song) { setSharedInk(layers, for: id) }
            if let layers = followed(state.ink[id] ?? [], held: old.ink, from: old.song, to: song) {
                mutate { $0.ink[id] = layers.markingChanges(since: $0.ink[id] ?? []) }
                queueInk(id)
            }
        }
    }

    /// The layers a change of the song left as they were, under the name they go by now, or nil when each already reads right. One that
    /// reads right still says the chart its copy on the server says, which is how a copy that a phone without the old chart would read
    /// wrong is found: that layer is renamed here, and the person's own go to the server again.
    private func followed(_ layers: [InkLayer], held: [InkLayer], from old: Song, to song: Song) -> [InkLayer]? {
        var renamed = false
        // An older app's change to a drawing can come along with the song: its note still goes by the name it was held under.
        func wasHeld(_ layer: InkLayer) -> Bool {
            held.contains { $0 == layer || (layer.chart == nil && layer.noteID != nil && $0.noteID == layer.noteID && $0.key == layer.key) }
        }
        let now = layers.map { layer -> InkLayer in
            guard wasHeld(layer) else { return layer }
            let right = layer.kept(on: old).named(on: song)
            if layer.chart != nil, layer.named(on: song).key == right.key { return layer }
            renamed = true
            return right
        }
        return renamed ? now : nil
    }
}

extension SavedState {
    /// The person's own songs, the current group's and its songs from the licensed catalog that are in `ids`, in one pass and without building
    /// the joined list: a library holds thousands of songs, a person has a drawing on few of them, and this runs at every song saved and every
    /// sync.
    fileprivate func renamableSongs(among ids: Set<String>) -> [Song] {
        ids.isEmpty ? [] : [ownSongs, currentRows.songs, sync?.catalog ?? []].flatMap { songs in songs.filter { ids.contains($0.id) } }
    }
}
