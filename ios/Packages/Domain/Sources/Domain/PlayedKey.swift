import ChordKit

extension Song {
    /// The song as a date plays it in `key`: every chord moved there and the song in the library left alone.
    public func played(in key: String) -> Song {
        // A minor song's team key saved as a major name ("G") moves its chords to Gm, and the setlist, stage mode and its Key sheet name it so.
        let key = KeyNames.inMode(key, of: self.key)
        guard key != self.key else { return self }
        var song = self
        let t = Transposition(playing: self.key, in: key)
        song.chordPro = ChordPro.write(ChordPro.transposed(chart, by: t))
        song.key = key
        return song
    }
}
