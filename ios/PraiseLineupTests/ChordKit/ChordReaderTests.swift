// the chord reader and fingerings (`ChordReaderTests`: all 152 spellings of the 51 chord kinds in
// `ChordSpellingTable` read as their notes on 12 roots, a slash that is no note stays in the quality, `ma7` is not
// minor; `ChordFingeringTests`: every bundled guitar and ukulele fingering sounds its chord's notes and has finger
// numbers four fingers can play, every spelling on every root shows fingerings that fit it or a simpler chord with a
// line saying so, guitar slash chords put the bass lowest, a slash chord with no such fingering says under each
// fingering whether that shape plays its bass, a 13sus4 keyboard keeps its fourth, and every name has a keyboard)
//
// chord spelling in all 12 keys

import Foundation
import Testing

@testable import ChordKit
@testable import PraiseLineup

/// Intent (PLS-463, the captain: "There are chords in the chart that's incorrect ... let's validate all the chord charts"): a chart can write
/// one chord many ways (Fma7, FΔ7, F(maj7), Gm7♭5, Dsus, C6/9), and every way must read as the chord's own notes, so every chord a chart prints
/// has an accurate diagram. `ChordSpellingTable` is the oracle: each spelling of each kind, on twelve roots, reads as the notes its kind holds.
@Suite struct ChordReaderTests {
    static let roots = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]

    @Test(arguments: ChordSpellingTable.kinds)
    func everySpellingReadsAsItsKindsNotesOnEveryRoot(kind: ChordSpellingTable.Kind) throws {
        for spelling in kind.spellings {
            for root in Self.roots {
                let chord = try #require(Chord.parse(root + spelling), "\(root)\(spelling) is not read as a chord")
                #expect(chord.bass == nil, "\(root)\(spelling) reads a slash inside its quality as a bass note")
                let quality = try #require(ChordQuality.read(chord.quality), "\(root)\(spelling) has no reading")
                #expect(
                    quality.pitchClasses == Set(kind.notes), "\(root)\(spelling) reads as \(quality.pitchClasses.sorted()), not \(kind.notes) (\(kind.name))")
                #expect(quality.optional == Set(kind.mayLeaveOut), "\(root)\(spelling) may leave out \(quality.optional.sorted()), not \(kind.mayLeaveOut)")
                #expect(
                    ChordKinds.kind(of: quality)?.suffix == kind.chordsDbSuffix,
                    "\(root)\(spelling) is filed under \(ChordKinds.kind(of: quality)?.suffix ?? "nothing")")
                #expect(chord.name(ascii: true) == chord.root.name(ascii: true) + spelling, "the chart's text stays as written")
            }
        }
    }

    @Test func aSlashThatIsNotANoteBelongsToTheQuality() throws {
        let sixNine = try #require(Chord.parse("C6/9"))
        let minorMajor = try #require(Chord.parse("Am/maj7"))
        #expect(sixNine.quality == "6/9" && sixNine.bass == nil)
        #expect(minorMajor.quality == "m/maj7" && minorMajor.bass == nil && minorMajor.isMinor)
        let slash = try #require(Chord.parse("G7/B"))
        #expect(slash.quality == "7" && slash.bass?.pitchClass == 11)
        #expect(Chord.parse("C/")?.bass == nil, "a slash with nothing after it was never a bass")
        #expect(Chord.parse("N.C.") == nil && Chord.parse("|") == nil)
    }

    @Test func theRootReadsAsItDidBefore() throws {
        // C#5 is a C sharp power chord, not C with a "#5" alteration, and B♭ is not B with a flat.
        let power = try #require(Chord.parse("C#5"))
        #expect(power.root.pitchClass == 1 && power.quality == "5")
        #expect(try #require(ChordQuality.read(power.quality)).pitchClasses == [0, 7])
        #expect(try #require(Chord.parse("Bb")).root.pitchClass == 10)
        #expect(try #require(Chord.parse("Bbm7")).root.pitchClass == 10)
    }

    @Test func minorComesFromTheNotesNotTheFirstLetter() throws {
        for name in ["Am", "Amin", "A-", "Ami7", "Am7♭5", "Aø", "Am/maj7", "AmMaj7"] { #expect(try #require(Chord.parse(name)).isMinor, "\(name)") }
        for name in ["Ama7", "AMaj7", "Amaj9", "AM7", "A", "Adim", "Asus2", "A7"] { #expect(try !#require(Chord.parse(name)).isMinor, "\(name)") }
        #expect(Chord(root: Note(letter: .a), quality: "mystery").isMinor, "text the reader does not know keeps the old rule")
    }

    @Test func textThatIsNotAChordHasNoReading() {
        #expect(ChordQuality.read("xyz") == nil && ChordQuality.read("m7b") == nil && ChordQuality.read("alt") == nil)
    }

    /// The captain's answer: a 2 chord reads as sus2, the usual reading in chord books (F2 is F G C).
    @Test func aTwoChordIsASus2() throws {
        let quality = try #require(ChordQuality.read("2"))
        #expect(quality.pitchClasses == [0, 2, 7])
    }
}
