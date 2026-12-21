import ChordKit
import Foundation

/// The instrument a chord's diagram is drawn for (PLS-332). Chosen in the chord sheet and remembered on the device; the diagram strip follows it.
public enum DiagramInstrument: String, CaseIterable, Identifiable, Sendable {
    case guitar = "Guitar"
    case ukulele = "Ukulele"
    case piano = "Piano"
    public var id: String { rawValue }

    /// The bundled fingerings; nil for the piano, whose keys are worked out from the chord.
    public var shapes: ChordShapes? {
        switch self {
        case .guitar: .shared
        case .ukulele: .ukulele
        case .piano: nil
        }
    }
}

/// A chord on a keyboard of two octaves from C, worked out from the chord itself, so it needs no data and works offline (PLS-332).
/// It reads the chord's notes with the same reader as the guitar diagrams, so every chord name a chart can print has a keyboard; an 11 chord leaves
/// out its third and a 13 its eleventh, as players do.
public struct PianoChord: Equatable, Sendable {
    public static let keyCount = 24

    /// The keys to press, low to high, from the keyboard's first C (0) to its last B (23).
    public var keys: [Int]
    /// Each key's note, spelled for the chord: B♭ in C7, never A♯.
    public var notes: [Note]
    /// True when the lowest key is a slash chord's bass rather than its root.
    public var hasBass: Bool

    /// The root sits in the first octave with the chord above it. A slash chord puts its bass lowest and each chord note at the first key
    /// above the bass, which is how a keys player plays an inversion such as C/E.
    public init?(chord: Chord) {
        guard let quality = ChordQuality.read(chord.quality) else { return nil }
        let spelled = quality.keyboardTones.map { (note: Self.spell(chord.root, letters: $0.letters, semitones: $0.semitones), semitones: $0.semitones) }
        var placed: [(key: Int, note: Note)]
        if let bass = chord.bass {
            let low = bass.pitchClass
            placed =
                [(low, bass)]
                + spelled.map { s in
                    let up = (s.note.pitchClass - low + 12) % 12
                    return (low + (up == 0 ? 12 : up), s.note)
                }
        } else {
            let low = chord.root.pitchClass
            placed = spelled.map { s in
                let key = low + s.semitones
                return (key < Self.keyCount ? key : key - 12, s.note)
            }
        }
        placed.sort { $0.key < $1.key }
        keys = placed.map(\.key)
        notes = placed.map(\.note)
        hasBass = chord.bass != nil
    }

    /// The note `letters` letter steps and `semitones` above the root, keeping the chord's letter even on E♯, B♯, C♭ or F♭: C♯ is C♯ E♯ G♯.
    /// Only a double sharp or double flat is written as its plain note.
    public static func spell(_ root: Note, letters: Int, semitones: Int) -> Note {
        let letter = root.letter.advanced(by: letters)
        let accidental = ((root.pitchClass + semitones - letter.naturalPitchClass) % 12 + 18) % 12 - 6
        let note = Note(letter: letter, accidental: accidental)
        return abs(accidental) > 1 ? note.simplified : note
    }

    public init?(name: String) {
        guard let chord = Chord.parse(name) else { return nil }
        self.init(chord: chord)
    }

    /// True for a key in the keyboard's black row (C♯, D♯, F♯, G♯, A♯).
    public static func isBlack(_ key: Int) -> Bool { [1, 3, 6, 8, 10].contains(key % 12) }
}
