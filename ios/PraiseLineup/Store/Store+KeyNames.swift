import ChordKit
import Domain
import Foundation

/// A song as it was before something that may put another copy of it in the library, with the drawings on it, this person's and the
/// ones teammates share, which go by the name of a key and by places on the chart.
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

    /// After songs were replaced, by whoever changed them: a drawing finds its chords' key name and its words by the chart it carries
    /// (`InkLayer.named(on:)`), and one from an app that gave it no chart, or none with its text, gets the chart it was on here, while this
    /// phone still knows it. What came along with the change is left as it came.
    func followKeyNames(from before: [SongNamedByKey]) {
        guard !before.isEmpty else { return }
        let ids = Set(before.flatMap { [$0.song.id, currentSongID($0.song.id)] })
        let now = reading(.songs, .groups) { $0.renamableSongs(among: ids) }
        let songs = Dictionary(now.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for old in before {
            guard let song = songs[old.song.id] ?? songs[currentSongID(old.song.id)],
                song.chordPro != old.song.chordPro || KeyNames.index(of: song.key) != KeyNames.index(of: old.song.key)
            else { continue }
            let id = song.id
            if let layers = followed(state.sharedInk[id] ?? [], held: old.sharedInk, from: old.song, to: song, mine: false) { setSharedInk(layers, for: id) }
            if let layers = followed(state.ink[id] ?? [], held: old.ink, from: old.song, to: song, mine: true) {
                mutate { $0.ink[id] = layers.markingChanges(since: $0.ink[id] ?? []) }
                queueInk(id)
            }
        }
    }

    /// The layers a change of the song left without the chart's text, with it, or nil when each already reads right. The person's own take the
    /// name and the places they have now and go to the server again, where a phone without the old chart finds them; a teammate's keep those
    /// of its note, which is how the same note is known when it comes again.
    private func followed(_ layers: [InkLayer], held: [InkLayer], from old: Song, to song: Song, mine: Bool) -> [InkLayer]? {
        let renamed = KeyNames.index(of: song.key) != KeyNames.index(of: old.key)
        var changed = false
        let now = layers.map { layer -> InkLayer in
            // An older app's change to a drawing can come along with the song: its note still goes by the name it was held under.
            func isCopy(_ held: InkLayer) -> Bool { layer.noteID != nil && held.noteID == layer.noteID && (layer.chart != nil || held.key == layer.key) }
            guard layer.chart?.chordPro == nil, let copy = held.first(where: { $0 == layer }) ?? held.first(where: isCopy) else { return layer }
            let right = layer.placed(by: copy.kept(on: old), on: song)
            // One that reads right still says the chart its note on the server says, and is not sent again.
            if layer.chart != nil || !renamed, layer.named(on: song).says(right) { return layer }
            changed = true
            return mine || copy != layer ? right : layer.kept(on: old)
        }
        return changed ? now : nil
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
