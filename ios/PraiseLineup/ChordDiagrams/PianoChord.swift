import Foundation

/// The instrument a chord's diagram is drawn for (PLS-332). Chosen in the chord sheet and remembered on the device; the diagram strip follows it.
enum DiagramInstrument: String, CaseIterable, Identifiable {
    case guitar = "Guitar", ukulele = "Ukulele", piano = "Piano"
    var id: String { rawValue }

    /// The bundled fingerings; nil for the piano, whose keys are worked out from the chord.
    var shapes: ChordShapes? {
        switch self {
        case .guitar: .shared
        case .ukulele: .ukulele
        case .piano: nil
        }
    }
}

/// A chord on a keyboard of two octaves from C, worked out from the chord itself, so it needs no data and works offline (PLS-332).
/// It names the same chords as the guitar diagrams: a quality chords-db has no guitar shape for has no keyboard either.
struct PianoChord: Equatable {
    static let keyCount = 24

    /// The keys to press, low to high, from the keyboard's first C (0) to its last B (23).
    var keys: [Int]
    /// Each key's note, spelled for the chord: B♭ in C7, never A♯.
    var notes: [Note]
    /// True when the lowest key is a slash chord's bass rather than its root.
    var hasBass: Bool

    /// Semitones and letter steps above the root for each chords-db suffix that `ChordShapes.suffixes(for:)` gives. An 11 chord leaves out its
    /// third, as players do; ninths, elevenths and thirteenths sit an octave up where the keyboard has room.
    static func intervals(for suffix: String) -> [(semitones: Int, letters: Int)]? {
        let root = (0, 0), min3 = (3, 2), maj3 = (4, 2), fifth = (7, 4), min7 = (10, 6), maj7 = (11, 6), ninth = (14, 1), sixth = (9, 5)
        return switch suffix {
        case "major": [root, maj3, fifth]
        case "minor": [root, min3, fifth]
        case "7": [root, maj3, fifth, min7]
        case "m7": [root, min3, fifth, min7]
        case "maj7": [root, maj3, fifth, maj7]
        case "sus4": [root, (5, 3), fifth]
        case "sus2": [root, (2, 1), fifth]
        case "7sus4": [root, (5, 3), fifth, min7]
        case "dim": [root, min3, (6, 4)]
        case "dim7": [root, min3, (6, 4), (9, 6)]
        case "aug": [root, maj3, (8, 4)]
        case "6": [root, maj3, fifth, sixth]
        case "m6": [root, min3, fifth, sixth]
        case "9": [root, maj3, fifth, min7, ninth]
        case "add9": [root, maj3, fifth, ninth]
        case "madd9": [root, min3, fifth, ninth]
        case "m7b5": [root, min3, (6, 4), min7]
        case "69": [root, maj3, fifth, sixth, ninth]
        case "11": [root, fifth, min7, ninth, (17, 3)]
        case "13": [root, maj3, fifth, min7, ninth, (21, 5)]
        case "maj9": [root, maj3, fifth, maj7, ninth]
        case "m9": [root, min3, fifth, min7, ninth]
        case "mmaj7": [root, min3, fifth, maj7]
        case "5": [root, fifth]
        default: nil
        }
    }

    /// The root sits in the first octave with the chord above it. A slash chord puts its bass lowest and each chord note at the first key
    /// above the bass, which is how a keys player plays an inversion such as C/E.
    init?(chord: Chord) {
        guard let steps = ChordShapes.suffixes(for: chord.quality).lazy.compactMap(Self.intervals(for:)).first else { return nil }
        let spelled = steps.map { (note: Self.spell(chord.root, letters: $0.letters, semitones: $0.semitones), semitones: $0.semitones) }
        var placed: [(key: Int, note: Note)]
        if let bass = chord.bass {
            let low = bass.pitchClass
            placed = [(low, bass)] + spelled.map { s in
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
    static func spell(_ root: Note, letters: Int, semitones: Int) -> Note {
        let letter = root.letter.advanced(by: letters)
        let accidental = ((root.pitchClass + semitones - letter.naturalPitchClass) % 12 + 18) % 12 - 6
        let note = Note(letter: letter, accidental: accidental)
        return abs(accidental) > 1 ? note.simplified : note
    }

    init?(name: String) {
        guard let chord = Chord.parse(name) else { return nil }
        self.init(chord: chord)
    }

    /// True for a key in the keyboard's black row (C♯, D♯, F♯, G♯, A♯).
    static func isBlack(_ key: Int) -> Bool { [1, 3, 6, 8, 10].contains(key % 12) }
}
