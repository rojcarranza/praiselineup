import ChordKit
import Testing

@testable import Domain

/// Intent (PRD 6.1 D, the owner's decision on corrected key names): a song's key gets its right name while its chart keeps its chords, and a
/// date planned in any key then plays the chords it played before. A key changed together with the chords is no correction. Checked for every
/// name a key can have, before and after, and every key a date can be planned in.
struct KeyCorrectionTests {
    static let names = KeyNames.all + KeyNames.minor

    private func song(in key: String, _ chords: String = "[G]Holy [C]holy [D/F#]holy [Em]Lord [/B]God") -> Song {
        Song(id: "holy", title: "Holy", artist: "", key: key, time: "4/4", bpm: 80, chordPro: chords)
    }

    /// The pitch classes a date plays: the chart moved from the name of the song's key to the date's, as the app shows it.
    private func played(_ song: Song, in key: String) -> [Int] {
        let moved = Transposition(from: KeyNames.note(song.key), to: KeyNames.note(KeyNames.inMode(key, of: song.key)))
        return ChordPro.transposed(song.chart, by: moved).sections[0].lines[0].segments.compactMap(\.chord).map { chord in
            (Chord.parse(chord)?.root ?? Chord.bassOnly(chord))!.pitchClass
        }
    }

    @Test(arguments: names)
    func aCorrectedNameMovesNoChordOnAnyDate(old: String) throws {
        for new in Self.names {
            let before = song(in: old)
            let after = song(in: new)
            let steps = try #require(KeyCorrection.steps(from: before, to: after), "\(old) to \(new) keeps the chords, so it is a correction")
            for date in Self.names {
                let corrected = KeyNames.corrected(date, by: steps, in: new)
                #expect(played(after, in: corrected) == played(before, in: date), "\(old) to \(new), a date in \(date) corrected to \(corrected)")
                #expect(KeyNames.isMinor(corrected) == KeyNames.isMinor(new), "\(old) to \(new), a date in \(date) corrected to \(corrected)")
            }
        }
    }

    @Test(arguments: names)
    func aKeyChangedWithItsChordsIsNoCorrection(old: String) {
        for new in Self.names where KeyNames.index(of: new) != KeyNames.index(of: old) {
            var moved = song(in: old)
            moved.chordPro = ChordPro.write(ChordPro.transposed(moved.chart, by: Transposition(from: KeyNames.note(old), to: KeyNames.note(new))))
            moved.key = new
            #expect(KeyCorrection.steps(from: song(in: old), to: moved) == nil, "\(old) to \(new)")
        }
    }

    @Test func theNamesTheOwnerWasShown() {
        #expect(KeyNames.corrected("G", by: 7, in: "D") == "D")
        #expect(KeyNames.corrected("A", by: 7, in: "D") == "E")
        #expect(KeyNames.corrected("G", by: 9, in: "Em") == "Em")
        #expect(KeyNames.corrected("A", by: 9, in: "Em") == "F♯m")
        #expect(KeyNames.corrected("none", by: 9, in: "Em") == "none")
    }

    @Test func theLargerPartOfTheChartDecides() {
        let written = song(in: "G", "[G]a [C]b [D]c [G]d")
        #expect(KeyCorrection.steps(from: written, to: song(in: "D", "[G]a [C]b [D]c [Em]d")) == 7, "a chord put right in the same save")
        #expect(KeyCorrection.steps(from: written, to: song(in: "D", "[D]a [G]b [A]c [Bm]d")) == nil, "the chords moved, and one was put right")
        #expect(KeyCorrection.steps(from: song(in: "G", "Holy"), to: song(in: "D", "[D]a [G]b [A]c")) == 7, "a chart that had no chords to move")
    }
}
