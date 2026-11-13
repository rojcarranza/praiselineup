import Foundation

/// A chord symbol as written on a chart: root, quality text and an optional bass note.
struct Chord: Hashable {
    var root: Note
    /// The text after the root: "", "m", "7", "sus4", "maj7", "add9" ...
    var quality: String
    var bass: Note?

    /// Reads "F#m7/A", "Bb", "Dsus4". Returns nil for text that is not a chord ("N.C.", "|").
    static func parse(_ text: String) -> Chord? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let (root, rest) = Note.parse(trimmed) else { return nil }
        let parts = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let quality = parts.isEmpty ? "" : String(parts[0])
        guard quality.allSatisfy({ !$0.isWhitespace }) else { return nil }
        var bass: Note?
        if parts.count > 1 {
            guard let (b, _) = Note.parse(parts[1]) else { return nil }
            bass = b
        }
        return Chord(root: root, quality: quality, bass: bass)
    }

    /// The bass note of a bass-only mark such as "/C#", which a sheet prints where the bass moves under the same chord; nil for anything else.
    static func bassOnly(_ text: String) -> Note? {
        guard text.hasPrefix("/"), let (note, rest) = Note.parse(text.dropFirst()), rest.isEmpty else { return nil }
        return note
    }

    func name(ascii: Bool = false) -> String {
        root.name(ascii: ascii) + quality + (bass.map { "/" + $0.name(ascii: ascii) } ?? "")
    }

    func transposed(_ t: Transposition) -> Chord {
        Chord(root: t.apply(root), quality: quality, bass: bass.map(t.apply))
    }

    var isMinor: Bool { quality.hasPrefix("m") && !quality.hasPrefix("maj") }
}

/// Spells a chart's chords for the key a person plays in, with a capo if any (PRD 6.1 C).
struct ChordDisplay: Hashable {
    var transposition: Transposition

    static let identity = ChordDisplay(transposition: .identity)

    /// `writtenKey` is the song's key, `key` the one chosen, `capo` the fret: with a capo the chart shows shapes.
    init(writtenKey: String, key: String, capo: Int = 0) {
        let shapeKey = KeyNames.shifted(key, by: -capo)
        transposition = Transposition(from: KeyNames.note(writtenKey), to: KeyNames.note(shapeKey))
    }

    init(transposition: Transposition) { self.transposition = transposition }

    func name(for written: String) -> String {
        // SongSelect sheets put an optional chord in brackets, "(D/F#)"; it moves with the key like the others.
        if written.hasPrefix("("), written.hasSuffix(")"), written.count > 2,
           let chord = Chord.parse(String(written.dropFirst().dropLast())) {
            return "(" + chord.transposed(transposition).name() + ")"
        }
        if let bass = Chord.bassOnly(written) { return "/" + transposition.apply(bass).name() }
        guard let chord = Chord.parse(written) else { return written }
        return chord.transposed(transposition).name()
    }

    func chord(for written: String) -> Chord? {
        Chord.parse(written)?.transposed(transposition)
    }
}

/// What each capo shape sounds as, for an instrument with no capo (PLS-332): in A with capo 2 the G shape sounds as A. It finds the chart's own
/// chord for the shape and spells it as the chart does with no capo, so a song in E♭ shows D♭, never C♯. A shape it cannot find, such as one
/// opened from a link, is moved back up by the capo.
struct CapoSound: Hashable {
    var capo: Int
    var shapes: ChordDisplay, sounds: ChordDisplay
    /// The chart's chords as written, in the song's own key.
    var written: [String]

    init(writtenKey: String, key: String, capo: Int, written: [String] = []) {
        self.capo = capo
        shapes = ChordDisplay(writtenKey: writtenKey, key: key, capo: capo)
        sounds = ChordDisplay(writtenKey: writtenKey, key: key)
        self.written = written
    }

    func name(for shape: String) -> String {
        guard capo > 0 else { return shape }
        if let chord = written.first(where: { shapes.name(for: $0) == shape }) { return sounds.name(for: chord) }
        return sounds.name(for: ChordDisplay(transposition: shapes.transposition.inverse).name(for: shape))
    }
}

/// "Capo 2: play G shapes, sounds in A" (PRD 6.1 C).
func capoDescription(key: String, capo: Int) -> String {
    capo > 0 ? "Capo \(capo): play \(KeyNames.shifted(key, by: -capo)) shapes, sounds in \(key)" : "No capo. Chords show as they sound."
}
