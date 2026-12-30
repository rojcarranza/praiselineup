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

/// A spelled note: a letter and an accidental (-2 double flat to 2 double sharp, and more only on a chart a date's key moved).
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

    /// Reads a note at the start of `text` ("F#m7" gives F♯ and "m7"). Accepts #, b, ♯ and ♭, all of one kind: in "C#b5" the flat is the fifth's.
    public static func parse<S: StringProtocol>(_ text: S) -> (note: Note, rest: S.SubSequence)? {
        guard let first = text.first, let letter = NoteLetter(first) else { return nil }
        var rest = text.dropFirst()
        var accidental = 0
        while let a = rest.first {
            if a == "#" || a == "♯", accidental >= 0 {
                accidental += 1
            } else if a == "b" || a == "♭", accidental <= 0 {
                accidental -= 1
            } else {
                break
            }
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

    /// The name of a pitch counted up from this note: the letter its step takes, with the notes between a scale's as ♭2, ♭3, ♯4, ♭6 and ♭7, the
    /// way Nashville numbers write them. From E, the note four half steps up is G♯, never A♭.
    func counted(to pitchClass: Int) -> Note {
        let step = ((pitchClass - self.pitchClass) % 12 + 12) % 12
        return Transposition(letterSteps: [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6][step], semitones: step).apply(self)
    }
}

/// The key a song is written in, which names the notes of a chord that comes back to its chart from a reader's key.
struct SongKey: Hashable, Sendable {
    var tonic: Note
    var minor: Bool

    init(_ key: String) {
        tonic = KeyNames.note(key)
        minor = KeyNames.isMinor(key)
    }

    /// Whether the key's scale has the note; a minor key's is the natural minor.
    func holds(_ pitchClass: Int) -> Bool {
        (minor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]).contains(((pitchClass - tonic.pitchClass) % 12 + 12) % 12)
    }
}

/// Moves notes from one key to another by letter steps and semitones, so every chord keeps a sensible spelling
/// (G in C becomes A in D, not B♭♭; Em in G becomes F♯m in A).
public struct Transposition: Hashable, Sendable {
    /// Letters alone cannot name the way back: C♯/F in F♯ stands for C♯/E♯, whose E♯ charts write as F, and F's letter gives D/G♭ for the D/F♯ of
    /// a song in G. So the move from a song's own key remembers that key, and its inverse names notes as that key does.
    private enum Way: Hashable {
        case letters
        case keepingLetters
        case from(SongKey)
        case backTo(SongKey)
    }

    var letterSteps: Int
    public var semitones: Int
    private var way = Way.letters

    public static let identity = Transposition(letterSteps: 0, semitones: 0)

    public init(letterSteps: Int, semitones: Int) {
        self.letterSteps = ((letterSteps % 7) + 7) % 7
        self.semitones = ((semitones % 12) + 12) % 12
    }

    public init(from: Note, to: Note) {
        self.init(letterSteps: to.letter.rawValue - from.letter.rawValue, semitones: to.pitchClass - from.pitchClass)
    }

    /// The move of a song's chart to the key a date plays it in. The chart is then shown in any key a reader picks, so a note keeps the letter its
    /// step takes, F𝄪 for the third of D♯, where a chart prints G: from a G the next move could not tell E/G♯ from E/A♭. `ChordDisplay` prints
    /// the plain name.
    public init(playing key: String, in other: String) {
        self.init(from: KeyNames.note(key), to: KeyNames.note(other))
        way = .keepingLetters
    }

    /// The move from the key a song is written in to the one it is shown in. Shown in its own key, a name typed there stays as typed.
    init(from song: SongKey, to shown: Note) {
        self.init(from: song.tonic, to: shown)
        if !isIdentity { way = .from(song) }
    }

    var isIdentity: Bool { letterSteps == 0 && semitones == 0 }

    /// The way back: what this moved up, the inverse moves down again, under the names of the song's own key where this started from one.
    public var inverse: Transposition {
        var back = Transposition(letterSteps: -letterSteps, semitones: -semitones)
        switch way {
        case .letters: break
        case .keepingLetters: back.way = .keepingLetters
        case .from(let song): back.way = .backTo(song)
        case .backTo(let song): back.way = .from(song)
        }
        return back
    }

    /// A note by itself, such as the "/F♯" a sheet prints where only the bass moves.
    public func apply(_ note: Note) -> Note { named(note) { song, pitchClass in song.tonic.counted(to: pitchClass) } }

    /// A chord's root. A diminished chord leads up to the one a half step above, so its root takes the letter below that one's: G♯dim before Am.
    func root(_ note: Note, diminished: @autoclosure () -> Bool) -> Note {
        named(note) { song, pitchClass in
            guard diminished() else { return song.tonic.counted(to: pitchClass) }
            return Transposition(letterSteps: -1, semitones: -1).apply(song.tonic.counted(to: pitchClass + 1))
        }
    }

    /// A chord's bass, usually its third or its seventh, so it is counted from the root: E/G♯, C/B♭.
    func bass(_ note: Note, over root: Note) -> Note { named(note) { _, pitchClass in root.counted(to: pitchClass) } }

    /// On the way back a note of the song's scale takes the scale's name, and one outside it keeps the letter it was shown with. `outside` names
    /// the note where that letter is no guide: a plain note shown for a black one, as F for E♯.
    private func named(_ note: Note, outside: (SongKey, Int) -> Note) -> Note {
        let moved = moved(note)
        guard case .backTo(let song) = way else { return moved }
        if song.holds(moved.pitchClass) { return song.tonic.counted(to: moved.pitchClass) }
        return moved.accidental == 0 || note.accidental != 0 ? moved : outside(song, moved.pitchClass)
    }

    private func moved(_ note: Note) -> Note {
        let letter = note.letter.advanced(by: letterSteps)
        let pitchClass = (note.pitchClass + semitones) % 12
        var accidental = pitchClass - letter.naturalPitchClass
        accidental = ((accidental + 6) % 12 + 12) % 12 - 6
        let moved = Note(letter: letter, accidental: accidental)
        return way == .keepingLetters ? moved : moved.simplified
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

    /// `key` as far from its song's key as it was before that key's name was corrected by `semitones`, in the mode of `songKey`, the name now: "A"
    /// on a song in G is "E" once the song is named D and "F♯m" once it is named Em. Text that is not a key comes back as it is.
    public static func corrected(_ key: String, by semitones: Int, in songKey: String) -> String {
        guard Note.parse(key.trimmingCharacters(in: .whitespaces)) != nil else { return key }
        return inMode(shifted(key, by: semitones), of: songKey)
    }

    static func usesFlats(_ key: String) -> Bool { flatKeys.contains(normalized(key)) }

    /// The key as a ChordPro line writes it, in ASCII and keeping a minor key's "m": "E♭" gives "Eb", "F♯m" gives "F#m".
    public static func chordPro(_ key: String) -> String { note(key).name(ascii: true) + (isMinor(key) ? "m" : "") }
}
