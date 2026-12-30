import Foundation

/// A chord symbol as written on a chart: root, quality text and an optional bass note.
public struct Chord: Hashable, Sendable {
    public var root: Note
    /// The text after the root: "", "m", "7", "sus4", "maj7", "add9" ...
    public var quality: String
    public var bass: Note?

    /// Reads "F#m7/A", "Bb", "Dsus4". Returns nil for text that is not a chord ("N.C.", "|").
    public static func parse(_ text: String) -> Chord? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let (root, rest) = Note.parse(trimmed) else { return nil }
        let parts = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        var quality = parts.isEmpty ? "" : String(parts[0])
        var bass: Note?
        if parts.count > 1 {
            if let (b, _) = Note.parse(parts[1]) {
                bass = b
            } else if !quality.isEmpty {
                // What follows the slash is not a note, so it belongs to the quality: 6/9, m/maj7.
                quality = String(rest)
                guard ChordQuality.read(quality) != nil else { return nil }
            } else {
                return nil
            }
        }
        guard quality.allSatisfy({ !$0.isWhitespace }) else { return nil }
        return Chord(root: root, quality: quality, bass: bass)
    }

    /// The bass note of a bass-only mark such as "/C#", which a sheet prints where the bass moves under the same chord; nil for anything else.
    public static func bassOnly(_ text: String) -> Note? {
        guard text.hasPrefix("/"), let (note, rest) = Note.parse(text.dropFirst()), rest.isEmpty else { return nil }
        return note
    }

    public func name(ascii: Bool = false) -> String {
        // The flat fifth read from "C#b5" is written in brackets: moved to C it would read as C♭5 without them.
        let isAccidental = quality.first.map { "#♯b♭".contains($0) } ?? false
        let quality = isAccidental ? "(\(quality))" : quality
        return root.name(ascii: ascii) + quality + (bass.map { "/" + $0.name(ascii: ascii) } ?? "")
    }

    /// A written chord moved, for every place that rewrites or shows one: a chord, a bass-only "/F#", either of them in brackets as a SongSelect
    /// sheet prints an optional one, "(D/F#)". Text that is not a chord ("N.C.", "|") stays as it is.
    static func moved(_ written: String, by t: Transposition, ascii: Bool) -> String {
        if written.hasPrefix("("), written.hasSuffix(")"), written.count > 2 {
            return "(" + moved(String(written.dropFirst().dropLast()), by: t, ascii: ascii) + ")"
        }
        if let bass = bassOnly(written) { return "/" + t.apply(bass).name(ascii: ascii) }
        return parse(written)?.transposed(t).name(ascii: ascii) ?? written
    }

    public func transposed(_ t: Transposition) -> Chord {
        let root = t.root(root, diminished: isDiminished)
        return Chord(root: root, quality: quality, bass: bass.map { t.bass($0, over: root) })
    }

    /// A minor third and a flat fifth: "dim", "°7", "m7b5" and "ø", but not "7b5#9", whose ♯9 sounds as a minor third.
    private var isDiminished: Bool {
        let tones = ChordQuality.read(quality)?.tones ?? []
        return tones.contains(ChordTone(semitones: 3, letters: 2)) && tones.contains(ChordTone(semitones: 6, letters: 4))
    }

    /// What the quality's notes say: "m", "min", "m7b5" and "ø" are minor; "ma7" and "maj7" are not. Text the reader does not know keeps the old rule.
    public var isMinor: Bool { ChordQuality.read(quality)?.isMinor ?? (quality.hasPrefix("m") && !quality.hasPrefix("maj")) }

    public init(root: Note, quality: String, bass: Note? = nil) {
        self.root = root
        self.quality = quality
        self.bass = bass
    }
}

/// Spells a chart's chords for the key a person plays in, with a capo if any (PRD 6.1 C).
public struct ChordDisplay: Hashable, Sendable {
    public var transposition: Transposition
    /// The song's key when chords show as Nashville numbers; nil shows their names. Numbers do not move with the key or the capo.
    var numbersIn: Note?

    public static let identity = ChordDisplay(transposition: .identity)

    /// `writtenKey` is the song's key, `key` the one chosen, `capo` the fret: with a capo the chart shows shapes.
    public init(writtenKey: String, key: String, capo: Int = 0, nashville: Bool = false) {
        numbersIn = nashville ? KeyNames.note(writtenKey) : nil
        let shapeKey = KeyNames.shifted(key, by: -capo)
        transposition = Transposition(from: SongKey(writtenKey), to: KeyNames.note(shapeKey))
    }

    public init(transposition: Transposition) { self.transposition = transposition }

    /// What the chart prints for a written chord: its name, or its number in the key when Nashville numbers are on.
    /// Taps, marks and sheets keep using `name(for:)`, the chord itself.
    public func shown(for written: String) -> String {
        guard let tonic = numbersIn else { return name(for: written) }
        return Nashville.name(for: written, in: tonic)
    }

    public func name(for written: String) -> String { Chord.moved(written, by: transposition, ascii: false) }

    public func chord(for written: String) -> Chord? {
        Chord.parse(written)?.transposed(transposition)
    }
}

/// What each capo shape sounds as, for an instrument with no capo (PLS-332): in A with capo 2 the G shape sounds as A. It finds the chart's own
/// chord for the shape and spells it as the chart does with no capo, so a song in E♭ shows D♭, never C♯. A shape it cannot find, such as one
/// opened from a link, is moved back up by the capo.
public struct CapoSound: Hashable, Sendable {
    public var capo: Int
    public var shapes: ChordDisplay, sounds: ChordDisplay
    /// The chart's chords as written, in the song's own key.
    public var written: [String]

    public init(writtenKey: String, key: String, capo: Int, written: [String] = []) {
        self.capo = capo
        shapes = ChordDisplay(writtenKey: writtenKey, key: key, capo: capo)
        sounds = ChordDisplay(writtenKey: writtenKey, key: key)
        self.written = written
    }

    public func name(for shape: String) -> String {
        guard capo > 0 else { return shape }
        if let chord = written.first(where: { shapes.name(for: $0) == shape }) { return sounds.name(for: chord) }
        return sounds.name(for: ChordDisplay(transposition: shapes.transposition.inverse).name(for: shape))
    }
}

/// "Capo 2: play G shapes, sounds in A" (PRD 6.1 C).
public func capoDescription(key: String, capo: Int) -> String {
    capo > 0
        ? String(localized: "Capo \(capo): play \(KeyNames.shifted(key, by: -capo)) shapes, sounds in \(key)")
        : String(localized: "No capo. Chords show as they sound.")
}

/// Nashville numbers: a chord as the number of its root in the key (1 to 7, with ♭ or ♯ for notes outside the major scale), then its quality
/// and bass: "4", "6m", "1sus4", "5/7". Every key gives the same numbers, so a song reads alike in any key or capo.
public enum Nashville: Sendable {
    private static let degrees = ["1", "♭2", "2", "♭3", "3", "4", "♯4", "5", "♭6", "6", "♭7", "7"]

    public static func number(of note: Note, in tonic: Note) -> String {
        degrees[((note.pitchClass - tonic.pitchClass) % 12 + 12) % 12]
    }

    /// Digits of a quality rise ("1⁷", "1sus⁴"), so a G7 does not read as the number 17.
    private static func superscript(_ quality: String) -> String {
        let up: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹"]
        return String(quality.map { up[$0] ?? $0 })
    }

    public static func name(for written: String, in tonic: Note) -> String {
        if written.hasPrefix("("), written.hasSuffix(")"), written.count > 2 {
            return "(" + name(for: String(written.dropFirst().dropLast()), in: tonic) + ")"
        }
        if let bass = Chord.bassOnly(written) { return "/" + number(of: bass, in: tonic) }
        guard let chord = Chord.parse(written) else { return written }
        return name(chord, in: tonic)
    }

    private static func name(_ chord: Chord, in tonic: Note) -> String {
        number(of: chord.root, in: tonic) + superscript(chord.quality) + (chord.bass.map { "/" + number(of: $0, in: tonic) } ?? "")
    }
}
