// Also described together with `ChordReaderTests`: see the comment at the top of `ChordReaderTests.swift`.

import Foundation
import Testing

@testable import PraiseLineup

/// Intent (PLS-463, the captain: "There are chords in the chart that's incorrect and it's confusing in what fret i should play the chords ...
/// let's validate all the chord charts"): a diagram never shows another chord. Every bundled fingering sounds the notes its chord holds and can be
/// held with four fingers, and every name a chart can print shows a fingering that fits it, on guitar, ukulele and piano. The captain's two
/// answers are pinned: a chord with no fingering shows a simpler one inside it with a line saying so, and a 2 chord reads as sus2.
@Suite struct ChordFingeringTests {
    private struct File: Decodable { var keys: [String: [String: [ChordShape]]] }
    static let strings: [DiagramInstrument: [Int]] = [.guitar: [4, 9, 2, 7, 11, 4], .ukulele: [7, 0, 4, 9]]
    static let low: [DiagramInstrument: [Int]] = [.guitar: [40, 45, 50, 55, 59, 64], .ukulele: [67, 60, 64, 69]]
    static let keyNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    static let flats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]

    static func bundled(_ instrument: DiagramInstrument) throws -> [String: [String: [ChordShape]]] {
        let name = instrument == .guitar ? "ChordShapes" : "UkuleleShapes"
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).keys
    }

    static func sounds(_ shape: ChordShape, _ instrument: DiagramInstrument) -> Set<Int> {
        Set(zip(shape.absoluteFrets, strings[instrument]!).filter { $0.0 >= 0 }.map { ($0.1 + $0.0) % 12 })
    }

    static func lowestNote(_ shape: ChordShape, _ instrument: DiagramInstrument) -> Int? {
        zip(shape.absoluteFrets, low[instrument]!).filter { $0.0 >= 0 }.map { $0.1 + $0.0 }.min().map { $0 % 12 }
    }

    /// Why a fingering's finger numbers cannot be played: nothing on an open or muted string, a finger from 1 to 4 on every pressed one, a
    /// finger on one fret only and the fingers rising with the frets.
    static func fingerProblems(_ shape: ChordShape) -> [String] {
        let frets = shape.absoluteFrets
        guard shape.fingers.count == frets.count else { return ["the fingers do not match the strings"] }
        var problems: [String] = []
        var byFinger: [Int: Set<Int>] = [:]
        for (fret, finger) in zip(frets, shape.fingers) {
            if fret <= 0 && finger != 0 { problems.append("a finger on an open or muted string") }
            if fret > 0 && !(1...4).contains(finger) { problems.append("a pressed string with no finger from 1 to 4") }
            if fret > 0 && finger > 0 { byFinger[finger, default: []].insert(fret) }
        }
        for (finger, held) in byFinger where held.count > 1 { problems.append("finger \(finger) on frets \(held.sorted())") }
        let placed = byFinger.flatMap { finger, held in held.map { ($0, finger) } }.sorted { $0 < $1 }
        for (a, b) in zip(placed, placed.dropFirst()) where a.0 < b.0 && a.1 >= b.1 {
            problems.append("finger \(a.1) on fret \(a.0) is not below finger \(b.1) on fret \(b.0)")
        }
        return problems
    }

    /// The notes a kind must sound and may sound, counted from a root, for a chord-file suffix. A slash suffix is a major or minor chord over a bass.
    static func formula(_ suffix: String) -> (notes: Set<Int>, leaveOut: Set<Int>)? {
        let base = suffix.contains("/") ? (suffix.hasPrefix("m") ? "minor" : "major") : suffix
        guard let kind = ChordSpellingTable.kinds.first(where: { $0.chordsDbSuffix == base }) else { return nil }
        return (Set(kind.notes), Set(kind.mayLeaveOut))
    }

    @Test(arguments: [DiagramInstrument.guitar, .ukulele])
    func everyBundledFingeringSoundsItsChordAndCanBeHeld(instrument: DiagramInstrument) throws {
        var checked = 0
        for (root, bySuffix) in try Self.bundled(instrument) {
            let rootPC = try #require(Self.keyNames.firstIndex(of: root))
            for (suffix, shapes) in bySuffix {
                for (i, shape) in shapes.enumerated() {
                    let name = "\(instrument.rawValue) \(root)\(suffix) fingering \(i + 1)"
                    #expect(Self.fingerProblems(shape).isEmpty, "\(name): \(Self.fingerProblems(shape))")
                    checked += 1
                    guard let (notes, leaveOut) = Self.formula(suffix) else { continue }
                    var all = Set(notes.map { ($0 + rootPC) % 12 })
                    var need = all.subtracting(leaveOut.map { ($0 + rootPC) % 12 })
                    let sounded = Self.sounds(shape, instrument)
                    if suffix.contains("/"), let bass = Note.parse(String(suffix.split(separator: "/").last!))?.note.pitchClass {
                        all.insert(bass)
                        #expect(Self.lowestNote(shape, instrument) == bass, "\(name) does not have its bass lowest")
                    }
                    need = need.intersection(all)
                    #expect(sounded.isSubset(of: all), "\(name) sounds \(sounded.subtracting(all).sorted()), which is not in the chord")
                    #expect(need.isSubset(of: sounded), "\(name) leaves out \(need.subtracting(sounded).sorted())")
                }
            }
        }
        #expect(checked > 1000)
    }

    /// What a diagram may show for a chord: it sounds every required note and nothing outside the chord.
    static func exactlyTheChord(_ shape: ChordShape, _ instrument: DiagramInstrument, _ quality: ChordQuality, root: Int) -> Bool {
        let all = Set(quality.pitchClasses.map { ($0 + root) % 12 })
        let need = Set(quality.required.map { ($0 + root) % 12 })
        let s = Self.sounds(shape, instrument)
        guard s.isSubset(of: all) else { return false }
        if instrument == .ukulele && need.count > 4 { return s.count == 4 && s.intersection(need).count >= 3 }
        return need.isSubset(of: s)
    }

    @Test(arguments: [DiagramInstrument.guitar, .ukulele])
    func everyChordNameShowsAFingeringThatFitsIt(instrument: DiagramInstrument) throws {
        let shapes = try #require(instrument.shapes)
        var simpler = 0
        for kind in ChordSpellingTable.kinds {
            for spelling in kind.spellings {
                for (rootPC, root) in Self.flats.enumerated() {
                    let name = root + spelling
                    let chord = try #require(Chord.parse(name))
                    let lookup = shapes.lookup(for: chord)
                    #expect(!lookup.shapes.isEmpty, "\(instrument.rawValue) shows no diagram for \(name)")
                    #expect(lookup.notes.count == lookup.shapes.count && Set(lookup.notes).count <= 1, "\(name) has one line for all its shapes")
                    if let note = lookup.notes.first ?? nil {
                        simpler += 1
                        #expect(note.hasPrefix("Showing") && note.contains(name), "\(name) says \(note)")
                        // The simpler chord is inside the asked one and keeps its third or suspended note.
                        let shown = try #require(Chord.parse(String(note.dropFirst("Showing ".count).prefix { $0 != ":" })))
                        let inside = try #require(ChordQuality.read(shown.quality))
                        let asked = try #require(ChordQuality.read(chord.quality))
                        #expect(inside.pitchClasses.isSubset(of: asked.pitchClasses) && inside.thirdSlot == asked.thirdSlot, "\(name) shows \(shown.name())")
                        for shape in lookup.shapes {
                            #expect(Self.exactlyTheChord(shape, instrument, inside, root: rootPC), "\(name) shows \(shown.name()) with the wrong notes")
                        }
                    } else {
                        let quality = try #require(ChordQuality.read(chord.quality))
                        for shape in lookup.shapes {
                            #expect(
                                Self.exactlyTheChord(shape, instrument, quality, root: rootPC),
                                "\(instrument.rawValue) \(name) shows another chord \(shape.absoluteFrets)")
                        }
                    }
                }
            }
        }
        #expect(simpler > 0, "some chord has no fingering of its own, and the line says so")
    }

    /// The captain's own chords: Gm7 (a barre across the third fret), Fma7 (which showed "No diagram"), F2 and Csus.
    @Test func theCaptainsChordsShowDiagrams() throws {
        for name in ["Gm7", "Fma7", "F2", "Csus", "F/A", "C/D", "Bb", "Dm7", "Gm7"] {
            for instrument in [DiagramInstrument.guitar, .ukulele] {
                #expect(!(instrument.shapes?.shapes(forName: name).isEmpty ?? true), "\(instrument.rawValue) \(name)")
            }
            #expect(PianoChord(name: name) != nil, "piano \(name)")
        }
        let gm7 = try #require(ChordShapes.shared.shapes(forName: "Gm7").first)
        #expect(Self.sounds(gm7, .guitar) == [7, 10, 2, 5])
        #expect(Set(try #require(PianoChord(name: "F2")).notes.map { $0.pitchClass }) == [5, 7, 0], "F2 reads as F G C")
        #expect(Set(try #require(PianoChord(name: "Fma7")).notes.map { $0.pitchClass }) == [5, 9, 0, 4])
        // C/D: the bass D is the lowest note of the shape shown, never plain C.
        let cOverD = try #require(ChordShapes.shared.shapes(forName: "C/D").first)
        #expect(Self.lowestNote(cOverD, .guitar) == 2)
    }

    @Test func theWrongFingeringsThePlanFoundAreGone() throws {
        func frets(_ name: String, _ instrument: DiagramInstrument = .guitar) throws -> [[Int]] {
            try #require(instrument.shapes).shapes(forName: name).map(\.absoluteFrets)
        }
        // chords-db's C9, C♯aug, Em(add9) and F/A sounded notes outside the chord; each first fingering now sounds the chord.
        #expect(try frets("C9").first == [-1, 3, 2, 3, 3, -1])
        #expect(try frets("C#aug").first == [-1, 4, 3, 2, 2, -1])
        #expect(try frets("Em(add9)").first == [0, 2, 4, 0, 0, 0])
        #expect(try frets("F/A").allSatisfy { !$0.elementsEqual([5, 3, 3, 5, 6, 0]) })
        #expect(try frets("Bmadd9", .ukulele).first == [4, 2, 2, 4])
        #expect(try frets("Gm11").allSatisfy { !$0.elementsEqual([-1, -1, 5, 5, 7, 7]) })
    }

    /// The captain's pick: a chord with no fingering shows the largest simpler chord inside it, with a line saying so.
    @Test func aChordWithNoFingeringShowsASimplerOneAndSaysSo() throws {
        let am13 = ChordShapes.shared.lookup(forName: "Am13")
        #expect(!am13.shapes.isEmpty)
        #expect(am13.notes.allSatisfy { $0?.contains("Am11") == true && $0?.contains("Am13") == true }, "\(am13.notes)")
        #expect(ChordShapes.shared.lookup(forName: "Am11").notes.allSatisfy { $0 == nil }, "a chord with its own fingering shows no line")
        #expect(ChordShapes.shared.lookup(forName: "G").notes.allSatisfy { $0 == nil })
        #expect(ChordShapes.shared.lookup(forName: "Cxyz").shapes.isEmpty, "text that is not a chord keeps its No diagram")
    }

    /// Guitar slash chords show a fingering whose lowest note is the bass; G7/B no longer shows G/B, which has no F.
    @Test func guitarSlashChordsPutTheBassLowest() throws {
        for root in 0..<12 {
            for bass in 0..<12 where bass != root {
                for quality in ["", "m"] {
                    let name = Self.flats[root] + quality + "/" + Self.flats[bass]
                    let lookup = ChordShapes.shared.lookup(forName: name)
                    let first = try #require(lookup.shapes.first, "\(name)")
                    #expect(Self.lowestNote(first, .guitar) == bass && lookup.notes.allSatisfy { $0 == nil }, "\(name) has no shape with its bass lowest")
                }
            }
        }
        let g7b = try #require(ChordShapes.shared.shapes(forName: "G7/B").first)
        #expect(Self.sounds(g7b, .guitar).contains(5), "G7/B has its F")
    }

    /// A slash chord with no fingering that has its bass lowest says why under each fingering, judged by the notes that fingering's frets sound:
    /// a bass the shape plays is there but not lowest, any other bass is missing from it. Db7/Ab's first C#7 shape leaves out its A♭ and its
    /// second plays it; Eb9/Bb's shapes go without, with, without and with B♭.
    @Test func theBassLineSaysWhetherTheBassIsInTheShape() throws {
        var played = 0
        var missing = 0
        var chordToneMissing = 0
        for kind in ChordSpellingTable.kinds where ["7", "maj7", "m7", "sus4", "add9", "9"].contains(kind.name) {
            let spelling = try #require(kind.spellings.first)
            for root in 0..<12 {
                for bass in 0..<12 where bass != root {
                    let name = Self.flats[root] + spelling + "/" + Self.flats[bass]
                    let lookup = ChordShapes.shared.lookup(forName: name)
                    #expect(lookup.notes.count == lookup.shapes.count, "\(name) has a line for each shape")
                    for (shape, note) in zip(lookup.shapes, lookup.notes) {
                        guard let note, note.hasPrefix("Bass note") else { continue }
                        if Self.sounds(shape, .guitar).contains(bass) {
                            played += 1
                            #expect(note.hasSuffix("is not the lowest note in this shape."), "\(name) \(shape.absoluteFrets) says \(note)")
                        } else {
                            missing += 1
                            if kind.notes.map({ ($0 + root) % 12 }).contains(bass) { chordToneMissing += 1 }
                            #expect(note.hasSuffix("is not in this shape."), "\(name) \(shape.absoluteFrets) says \(note)")
                        }
                    }
                }
            }
        }
        #expect(played > 0 && missing > 0 && chordToneMissing > 0, "\(played) played, \(missing) missing (\(chordToneMissing) chord tones)")
        let notIn = "is not in this shape."
        let playedLine = "is not the lowest note in this shape."
        let db7 = ChordShapes.shared.lookup(forName: "D♭7/A♭").notes
        let eb9 = ChordShapes.shared.lookup(forName: "E♭9/B♭").notes
        #expect(db7.count >= 2 && db7[0]?.hasSuffix(notIn) == true && db7[1]?.hasSuffix(playedLine) == true, "\(db7)")
        #expect(eb9.count >= 2 && eb9[0]?.hasSuffix(notIn) == true && eb9[1]?.hasSuffix(playedLine) == true, "\(eb9)")
    }

    /// A 13sus4 keyboard keeps its suspended fourth and drops only the eleventh above the octave: C F G B♭ D A.
    @Test func aThirteenthSus4KeyboardKeepsItsFourth() throws {
        for name in ["C13sus4", "C13sus"] {
            let keys = Set(try #require(PianoChord(name: name), "\(name)").keys.map { $0 % 12 })
            #expect(keys == [0, 5, 7, 10, 2, 9], "\(name) holds \(keys.sorted())")
        }
    }

    @Test func ukulelePowerChordsSoundOnlyTheRootAndFifth() throws {
        for (rootPC, root) in Self.flats.enumerated() {
            let shape = try #require(ChordShapes.ukulele.shapes(forName: root + "5").first, "\(root)5")
            #expect(Self.sounds(shape, .ukulele) == [rootPC, (rootPC + 7) % 12])
        }
    }

    @Test func everyChordNameHasAKeyboard() throws {
        for kind in ChordSpellingTable.kinds {
            for spelling in kind.spellings {
                for root in ChordReaderTests.roots {
                    let piano = try #require(PianoChord(name: root + spelling), "no keyboard for \(root)\(spelling)")
                    let keys = Set(piano.keys.map { $0 % 12 })
                    let rootPC = try #require(Chord.parse(root)).root.pitchClass
                    let notes = Set(kind.notes.map { ($0 + rootPC) % 12 })
                    let need = notes.subtracting(kind.mayLeaveOut.map { ($0 + rootPC) % 12 })
                    #expect(keys.isSubset(of: notes) && need.isSubset(of: keys), "keyboard \(root)\(spelling) holds \(keys.sorted()), not \(notes.sorted())")
                }
            }
        }
    }
}
