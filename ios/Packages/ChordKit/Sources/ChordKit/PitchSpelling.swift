import Foundation

// ChordKit: note spelling and transposition (tech spec section 9). Pure Swift, no dependencies.

/// A note letter with the pitch class of its natural.
public enum NoteLetter: Int, CaseIterable, Hashable, Sendable {
    case c, d, e, f, g, a, b

    public var naturalPitchClass: Int { [0, 2, 4, 5, 7, 9, 11][rawValue] }
    public var name: String { ["C", "D", "E", "F", "G", "A", "B"][rawValue] }

    init?(_ character: Character) {
        guard let i = ["C", "D", "E", "F", "G", "A", "B"].firstIndex(of: String(character).uppercased()) else { return nil }
        self.init(rawValue: i)
    }

    public func advanced(by steps: Int) -> NoteLetter {
        NoteLetter(rawValue: ((rawValue + steps) % 7 + 7) % 7)!
    }
}

/// A spelled note: a letter and an accidental (-2 double flat to 2 double sharp).
public struct Note: Hashable, Sendable {
    public var letter: NoteLetter
    public var accidental: Int = 0

    public init(letter: NoteLetter, accidental: Int = 0) {
        self.letter = letter
        self.accidental = accidental
    }

    public var pitchClass: Int { ((letter.naturalPitchClass + accidental) % 12 + 12) % 12 }

    /// "F♯" or "B♭"; `ascii` gives the ChordPro form "F#" and "Bb".
    public func name(ascii: Bool = false) -> String {
        let sharp = ascii ? "#" : "♯"
        let flat = ascii ? "b" : "♭"
        return letter.name + String(repeating: accidental > 0 ? sharp : flat, count: abs(accidental))
    }

    /// Reads a note at the start of `text` ("F#m7" gives F♯ and "m7"). Accepts #, b, ♯ and ♭.
    public static func parse<S: StringProtocol>(_ text: S) -> (note: Note, rest: S.SubSequence)? {
        guard let first = text.first, let letter = NoteLetter(first) else { return nil }
        var rest = text.dropFirst()
        var accidental = 0
        while let a = rest.first, accidental.magnitude < 2 {
            if a == "#" || a == "♯" { accidental += 1 } else if a == "b" || a == "♭" { accidental -= 1 } else { break }
            rest = rest.dropFirst()
        }
        return (Note(letter: letter, accidental: accidental), rest)
    }

    /// The same pitch spelled the way charts write it: no E♯, B♯, F♭ or C♭ and no double accidentals.
    public var simplified: Note {
        if accidental == 0 { return self }
        if accidental == 1, letter == .e || letter == .b { return Note(letter: letter.advanced(by: 1)) }
        if accidental == -1, letter == .f || letter == .c { return Note(letter: letter.advanced(by: -1)) }
        if abs(accidental) == 1 { return self }
        let next = letter.advanced(by: accidental > 0 ? 1 : -1)
        var diff = pitchClass - next.naturalPitchClass
        diff = ((diff + 6) % 12 + 12) % 12 - 6
        return Note(letter: next, accidental: diff).simplified
    }
}

/// Moves notes from one key to another by letter steps and semitones, so every chord keeps a sensible spelling
/// (G in C becomes A in D, not B♭♭; Em in G becomes F♯m in A).
public struct Transposition: Hashable, Sendable {
    var letterSteps: Int
    public var semitones: Int

    public static let identity = Transposition(letterSteps: 0, semitones: 0)

    public init(letterSteps: Int, semitones: Int) {
        self.letterSteps = ((letterSteps % 7) + 7) % 7
        self.semitones = ((semitones % 12) + 12) % 12
    }

    public init(from: Note, to: Note) {
        self.init(letterSteps: to.letter.rawValue - from.letter.rawValue, semitones: to.pitchClass - from.pitchClass)
    }

    var isIdentity: Bool { letterSteps == 0 && semitones == 0 }

    /// The way back: what this moved up, the inverse moves down again.
    public var inverse: Transposition { Transposition(letterSteps: -letterSteps, semitones: -semitones) }

    public func apply(_ note: Note) -> Note {
        let letter = note.letter.advanced(by: letterSteps)
        let pitchClass = (note.pitchClass + semitones) % 12
        var accidental = pitchClass - letter.naturalPitchClass
        accidental = ((accidental + 6) % 12 + 12) % 12 - 6
        return Note(letter: letter, accidental: accidental).simplified
    }
}

/// The 12 keys the design shows (KeyPicker): C D♭ D E♭ E F F♯ G A♭ A B♭ B, and the 12 minor keys as players write them.
public enum KeyNames: Sendable {
    public static let all = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    /// The minor keys by the key signature charts are written in: C♯m (four sharps) and G♯m (five), never D♭m or A♭m, which would need eight and
    /// seven flats; E♭m and B♭m keep their flats like E♭ and B♭ (issue #1001).
    public static let minor = ["Cm", "C♯m", "Dm", "E♭m", "Em", "Fm", "F♯m", "Gm", "G♯m", "Am", "B♭m", "Bm"]
    static let flatKeys: Set<String> = ["F", "B♭", "E♭", "A♭", "D♭"]

    public static func name(pitchClass: Int) -> String { all[((pitchClass % 12) + 12) % 12] }

    /// The design's name for any key spelling: "Gb" and "F#" both give "F♯"; a minor key keeps its "m", so "Dbm" and "C#m" both give "C♯m".
    public static func normalized(_ key: String) -> String {
        guard let (note, rest) = Note.parse(key.trimmingCharacters(in: .whitespaces)) else { return key }
        let minor = rest.hasPrefix("m") && !rest.hasPrefix("maj")
        return (minor ? self.minor : all)[note.pitchClass]
    }

    /// The tonic a key name stands for, spelled as the key is named: C♯ for "C♯m" and "Dbm", D♭ for "D♭" and "C#". Text that is not a key gives C.
    public static func note(_ key: String) -> Note {
        Note.parse(normalized(key))?.note ?? Note(letter: .c)
    }

    public static func isMinor(_ key: String) -> Bool { normalized(key).hasSuffix("m") }

    /// The 12 keys a picker offers for a chart in `key`: minor keys for a minor key, so the key chosen names the chords the chart shows.
    public static func names(like key: String) -> [String] { isMinor(key) ? minor : all }

    /// Where the key's tonic sits in `all` and `minor`, so "Em" and "E" both give 4. Text that is not a key gives 0.
    public static func index(of key: String) -> Int {
        guard let (note, _) = Note.parse(key.trimmingCharacters(in: .whitespaces)) else { return 0 }
        return note.pitchClass
    }

    /// The key `semitones` away in the same mode (the picker's half steps and the capo's shape key): "Em" down 2 is "Dm".
    public static func shifted(_ key: String, by semitones: Int) -> String { names(like: key)[(((index(of: key) + semitones) % 12) + 12) % 12] }

    /// `key` as a chart written in `songKey` plays it: the chords move to the key's tonic and keep the song's mode, so "G" on a song in Em
    /// plays as "Gm". Before the Key sheet offered minor keys, a key chosen for a minor song was saved as a major name, and such keys still come
    /// from the person's other devices and a team's setlist, so a saved key is read through this rather than rewritten. Text that is not a key
    /// comes back as it is.
    public static func inMode(_ key: String, of songKey: String) -> String {
        guard Note.parse(key.trimmingCharacters(in: .whitespaces)) != nil else { return key }
        return names(like: songKey)[index(of: key)]
    }

    static func usesFlats(_ key: String) -> Bool { flatKeys.contains(normalized(key)) }

    /// The key as a ChordPro line writes it, in ASCII and keeping a minor key's "m": "E♭" gives "Eb", "F♯m" gives "F#m".
    public static func chordPro(_ key: String) -> String { note(key).name(ascii: true) + (isMinor(key) ? "m" : "") }
}
