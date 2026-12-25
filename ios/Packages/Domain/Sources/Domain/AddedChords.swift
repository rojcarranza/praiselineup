import ChordKit
import Foundation

// A chord a person added over a word on their own chart (PLS-171, the captain's ask to add F#m where the chart has none). It is theirs alone,
// like a mark on the team's chord, and travels with the song's prefs. It is addressed by section, line and the word's place in the line, and
// remembers the word, so the chart can find it again when the team changes the line. It sits inside a segment: drawing it adds no segment and
// renumbers none, because ink and marks are addressed by segment. Chords are kept in the song's key and move with the key and the capo.

public struct AddedChord: Hashable, Codable, Sendable {
    public var sectionIndex: Int
    public var lineIndex: Int
    /// Where the word starts in the line's words, in characters.
    public var offset: Int
    public var chord: String
    /// The word under the chord, without the spaces around it.
    public var word: String

    public init(sectionIndex: Int, lineIndex: Int, offset: Int, chord: String, word: String) {
        self.sectionIndex = sectionIndex
        self.lineIndex = lineIndex
        self.offset = offset
        self.chord = chord
        self.word = word
    }
}

public enum AddedChords: Sendable {
    /// The server keeps a word of 200 characters at most, as for marks.
    public static let wordLimit = ChordMarks.wordLimit

    /// The word that starts at `offset` in a line, as a chord may stand over it: nil when no word or syllable starts there.
    public static func word(at offset: Int, in line: ChartLineModel) -> String? {
        guard let piece = line.pieces(showingChords: true).first(where: { $0.offset == offset }) else { return nil }
        let text = piece.text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : String(text.prefix(wordLimit))
    }

    /// The chart with the person's added chords on its lines. One whose word is not at its place any more is left out; `reconcile` finds it again.
    public static func apply(_ added: [AddedChord], to sections: [ChartSectionModel]) -> [ChartSectionModel] {
        guard !added.isEmpty else { return sections }
        var out = sections
        for a in added {
            guard out.indices.contains(a.sectionIndex), out[a.sectionIndex].lines.indices.contains(a.lineIndex) else { continue }
            let line = out[a.sectionIndex].lines[a.lineIndex]
            guard word(at: a.offset, in: line) == GodRule.text(a.word) else { continue }
            out[a.sectionIndex].lines[a.lineIndex].added[a.offset] = a.chord
        }
        return out
    }

    /// The same chords for the chart written in another key.
    public static func transposed(_ added: [AddedChord], from: String, to: String) -> [AddedChord] {
        guard KeyNames.normalized(from) != KeyNames.normalized(to) else { return added }
        let t = Transposition(from: KeyNames.note(from), to: KeyNames.note(to))
        return added.map { a in
            var m = a
            m.chord = ChordPro.transposed(chord: a.chord, by: t)
            return m
        }
    }

    /// Finds each chord's word again after the chart changed: the same word on its line, nearest its old place, with no chord of the team's over
    /// it. A chord whose word is gone, or now has a chord of the team's, is dropped. One chord to a place.
    public static func reconcile(_ added: [AddedChord], with sections: [ChartSectionModel]) -> [AddedChord] {
        var kept: [AddedChord] = []
        for a in added {
            guard sections.indices.contains(a.sectionIndex), sections[a.sectionIndex].lines.indices.contains(a.lineIndex) else { continue }
            let free = sections[a.sectionIndex].lines[a.lineIndex].pieces(showingChords: true).filter { piece in
                piece.chord == nil && piece.text.trimmingCharacters(in: .whitespaces).prefix(wordLimit) == GodRule.text(a.word).prefix(wordLimit)
            }
            guard let near = free.min(by: { abs($0.offset - a.offset) < abs($1.offset - a.offset) }) else { continue }
            var m = a
            m.offset = near.offset
            kept.removeAll { $0.sectionIndex == m.sectionIndex && $0.lineIndex == m.lineIndex && $0.offset == m.offset }
            kept.append(m)
        }
        return kept
    }
}
