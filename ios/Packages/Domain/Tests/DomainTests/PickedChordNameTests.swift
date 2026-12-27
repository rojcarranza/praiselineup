// what a chord picked in another key is called in the team's chart (`PickedChordNameTests`: every chord of every Songbook
// song read in every key, and worship chords named by hand)

import ChordKit
import StarterSongs
import Testing

/// Intent (issue #1493, `docs/PRD.md` 6.6 rule 6): a chord a leader picks in Edit chart while reading in another key reaches the team's chart
/// under the name the song's own key uses, D/F♯ and never D/G♭ in a song in G. The earlier test tried one pair of keys, D and E, where no
/// note loses its letter, so it passed while E♭ in G minor came back as D♯.
struct PickedChordNameTests {
    /// The way `SongPageSheets.picked` writes a pick into the song.
    private func written(_ picked: String, reading display: ChordDisplay) -> String {
        ChordPro.transposed(chord: picked, by: display.transposition.inverse)
    }

    @Test func aSongbookChordPickedInAnyKeyIsWrittenAsItsChartWritesIt() {
        var songs: [String: [String: String]] = [:]  // By key, each chord its charts write and one song that has it.
        for song in StarterLibrary.songs {
            for chord in song.chart.chords { songs[song.key, default: [:]][chord] = song.id }
        }
        var tried = 0
        var wrong: [String] = []
        for (key, chords) in songs {
            for reader in KeyNames.names(like: key) {
                let display = ChordDisplay(writtenKey: key, key: reader)
                for (chord, song) in chords {
                    tried += 1
                    let back = written(display.name(for: chord), reading: display)
                    if back != chord { wrong.append("\(song) in \(key) read in \(reader): \(chord) came back as \(back)") }
                }
            }
        }
        #expect(tried > 1_000, "the Songbook's chords were not read")
        #expect(wrong.isEmpty, "\(wrong.count) of \(tried): \(wrong.sorted().prefix(20).joined(separator: "; "))")
    }

    @Test(arguments: [
        // The song's scale: the key's own name, whatever the reader's chart had to call it.
        (song: "G", reader: "F♯", capo: 0, picked: "C♯/F", saved: "D/F#"),
        ("Gm", "E♭m", 0, "B", "Eb"),
        ("G", "A", 0, "E/A♭", "D/F#"),
        ("G", "A", 3, "D♭/F", "D/F#"),
        // A bass note outside the scale: the chord's own third or seventh.
        ("G", "F♯", 0, "D♯/G", "E/G#"),
        ("C", "F♯", 0, "F7/A", "B7/D#"),
        ("G", "B", 0, "E/D", "C/Bb"),
        // A diminished chord leads up by a half step, so it is written sharp; other chords outside the scale are flat.
        ("G", "F♯", 0, "Gdim7", "G#dim7"),
        ("G", "E", 0, "C", "Eb"),
        ("G", "F♯", 0, "Gm7b5", "G#m7b5"),
        ("G", "F♯", 0, "G7b5#9", "Ab7b5#9"),
        // A name that says which note is meant stays that note.
        ("G", "A", 0, "Cm/E♭", "Bbm/Db"),
        ("G", "C", 0, "E♭dim7", "Bbdim7"),
        // Read in the song's own key, the name typed is the name saved.
        ("G", "G", 0, "D/G♭", "D/Gb"),
        // A bass note alone, and words that are no chord.
        ("G", "F♯", 0, "/F", "/F#"),
        ("G", "F♯", 0, "N.C.", "N.C."),
    ])
    func aPickedChordIsWrittenByTheNameTheSongsKeyUses(song: String, reader: String, capo: Int, picked: String, saved: String) {
        #expect(written(picked, reading: ChordDisplay(writtenKey: song, key: reader, capo: capo)) == saved)
    }
}
