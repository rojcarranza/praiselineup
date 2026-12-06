import Foundation
import Testing
@testable import PraiseLineup

/// Intent (PLS-332, the captain's pick from the market research): "Tapping a chord shows the keyboard or ukulele shape as well as guitar,
/// offline. Builds on PLS-297." The ukulele shapes are bundled from chords-db and the keyboard is worked out on the device, so these read
/// what the chord sheet draws for the starter songs' own chords, in every key and with a capo, with nothing from the network.
@Suite struct InstrumentDiagramTests {
    static let songs = StarterLibrary.songs + SampleChurch.songs

    /// Each open string's pitch class, low string to high, as chords-db lists the frets: guitar E A D G B E, ukulele G C E A.
    static let openStrings: [DiagramInstrument: [Int]] = [.guitar: [4, 9, 2, 7, 11, 4], .ukulele: [7, 0, 4, 9]]

    /// Every chord the starter songs show in every key at capo 0, once each.
    static var chordNames: [String] {
        var seen: [String] = []
        for song in songs {
            for key in KeyNames.all {
                let display = ChordDisplay(writtenKey: song.key, key: key)
                for name in song.chart.chords.map(display.name(for:)) where !seen.contains(name) { seen.append(name) }
            }
        }
        return seen
    }

    /// Songs with the same key and the same chords show the same names, so each such pair is read once; the failures are collected and
    /// reported together because a message built for every one of the several hundred thousand checks took longer than the test's time limit.
    @Test func everyStarterChordInEveryKeyAndCapoHasAUkuleleShapeAndAKeyboard() {
        #expect(ChordShapes.ukulele.isLoaded, "UkuleleShapes.json is bundled")
        var seen = Set<String>()
        var failures: [String] = []
        for song in Self.songs {
            let chords = song.chart.chords
            guard seen.insert(song.key + "|" + chords.sorted().joined(separator: ",")).inserted else { continue }
            for key in KeyNames.all {
                for capo in [0, 1, 2, 3, 5, 7] {
                    let display = ChordDisplay(writtenKey: song.key, key: key, capo: capo)
                    let capoSound = CapoSound(writtenKey: song.key, key: key, capo: capo, written: chords)
                    for name in chords.map(display.name(for:)) {
                        if ChordShapes.ukulele.shapes(forName: name).isEmpty {
                            failures.append("\(song.id) shows \(name) in \(key) capo \(capo) with no ukulele shape")
                        }
                        let sounding = capoSound.name(for: name)
                        if PianoChord(name: sounding) == nil {
                            failures.append("\(song.id) shows \(name) in \(key) capo \(capo) with no keyboard for \(sounding)")
                        }
                    }
                }
            }
        }
        #expect(failures.isEmpty, "\(failures.prefix(10))")
    }

    /// The ukulele's strings are read in the right order and the keyboard holds the right notes: every note chords-db's first guitar or ukulele
    /// shape sounds is one of the keyboard's, and a three-note chord sounds all three. Bigger chords may leave notes out on four or six strings,
    /// and a slash chord with no slash shape plays the chord over the bass.
    @Test(arguments: [DiagramInstrument.guitar, .ukulele])
    func eachShapeSoundsTheKeyboardsChord(instrument: DiagramInstrument) throws {
        let strings = try #require(Self.openStrings[instrument]), shapes = try #require(instrument.shapes)
        for name in Self.chordNames {
            let chord = try #require(Chord.parse(name))
            let shape = try #require(shapes.shapes(for: chord).first, "\(instrument.rawValue) has no \(name)")
            let sounded = Set(zip(shape.absoluteFrets, strings).filter { $0.0 >= 0 }.map { ($0.1 + $0.0) % 12 })
            let keyboard = Set(try #require(PianoChord(chord: chord)).keys.map { $0 % 12 })
            #expect(sounded.isSubset(of: keyboard), "\(instrument.rawValue) \(name) sounds a note the keyboard does not hold")
            let plain = Set(try #require(PianoChord(chord: Chord(root: chord.root, quality: chord.quality))).keys.map { $0 % 12 })
            if plain.count == 3 { #expect(plain.isSubset(of: sounded), "\(instrument.rawValue) \(name) leaves a note of its triad out") }
        }
    }

    @Test func theKeyboardSpellsEachNoteForItsChord() throws {
        func names(_ chord: String) throws -> [String] { try #require(PianoChord(name: chord)).notes.map { $0.name() } }
        #expect(try names("C7") == ["C", "E", "G", "B♭"])
        #expect(try names("F♯m") == ["F♯", "A", "C♯"])
        #expect(try names("E♭") == ["E♭", "G", "B♭"])
        #expect(try names("Bdim") == ["B", "D", "F"])
        // The third of C♯ (the V in F♯) is E♯ and the third of A♭m (the borrowed iv in E♭) is C♭: each note keeps its chord's letter.
        #expect(try names("C♯") == ["C♯", "E♯", "G♯"])
        #expect(try names("A♭m") == ["A♭", "C♭", "E♭"])
        // A slash chord's bass is the lowest key, and the chord sits on the keys above it: D/F♯ is played F♯ A D F♯.
        let slash = try #require(PianoChord(name: "D/F♯"))
        #expect(slash.hasBass)
        #expect(slash.notes.map { $0.name() } == ["F♯", "A", "D", "F♯"])
        #expect(slash.keys == slash.keys.sorted() && slash.keys.allSatisfy { (0..<PianoChord.keyCount).contains($0) })
        #expect(PianoChord(name: "Cxyz") == nil, "an unknown quality has no keyboard, as it has no guitar diagram")
    }

    /// A piano has no capo: with one on, the keyboard shows the chord the shape sounds as, which is the chord the chart shows at capo 0.
    @Test func withACapoTheKeyboardShowsTheChordAsItSounds() {
        // A song in E♭ played in E♭ with capo 1 shows D shapes: the written D♭ is played as a C shape and sounds as D♭, never C♯.
        let eFlat = CapoSound(writtenKey: "E♭", key: "E♭", capo: 1, written: ["E♭", "A♭", "B♭", "Cm", "D♭"])
        #expect(["D", "G", "A", "Bm", "C"].map(eFlat.name(for:)) == ["E♭", "A♭", "B♭", "Cm", "D♭"])
        // Love Divine, All Loves Excelling is written in A♭: with capo 1 it is played in G shapes, with capo 4 in E shapes.
        let loveDivine = ["A♭", "D♭", "E♭", "Fm"]
        let capo1 = CapoSound(writtenKey: "A♭", key: "A♭", capo: 1, written: loveDivine)
        #expect(["G", "C", "D", "Em"].map(capo1.name(for:)) == loveDivine)
        let capo4 = CapoSound(writtenKey: "A♭", key: "A♭", capo: 4, written: loveDivine)
        #expect(["E", "A", "B", "C♯m"].map(capo4.name(for:)) == loveDivine)
        // Moved up to A with capo 2, the same chart is played in G shapes and sounds in A.
        let inA = CapoSound(writtenKey: "A♭", key: "A", capo: 2, written: loveDivine)
        #expect(["G", "C", "D", "Em"].map(inA.name(for:)) == ["A", "D", "E", "F♯m"])
        #expect(CapoSound(writtenKey: "G", key: "G", capo: 0).name(for: "G") == "G", "with no capo the shape is the chord")
        // A chord that is not on the chart, such as one a link opens, moves back up by the capo: in A with capo 2 the G shape sounds as A.
        #expect(CapoSound(writtenKey: "G", key: "A", capo: 2).name(for: "G") == "A")
        #expect(CapoSound(writtenKey: "G", key: "A", capo: 2).name(for: "D/F♯") == "E/G♯")
    }

    @MainActor @Test func thePickedInstrumentIsRememberedOnTheDevice() throws {
        let suite = try #require(UserDefaults(suiteName: "pl-test-\(UUID().uuidString)"))
        #expect(DisplaySettings(defaults: suite).diagramInstrument == .guitar, "guitar until another is picked")
        DisplaySettings(defaults: suite).diagramInstrument = .ukulele
        #expect(DisplaySettings(defaults: suite).diagramInstrument == .ukulele)
    }
}
