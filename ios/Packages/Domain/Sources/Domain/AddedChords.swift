import ChordKit
import Foundation

// A chord a person added over a word on their own chart (PLS-171, the captain's ask to add F#m where the chart has none). It is theirs alone,
// like a mark on the team's chord, and travels with the song's prefs. It is addressed by section, line and the word's place in the line, and
// remembers the word. When the team changes the chart, it goes where its word now is (`MyChords.found`). It sits inside a segment: drawing it adds no segment and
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

    func isAt(_ other: AddedChord) -> Bool {
        sectionIndex == other.sectionIndex && lineIndex == other.lineIndex && offset == other.offset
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
        let t = Transposition(playing: from, in: to)
        return added.map { a in
            var m = a
            m.chord = ChordPro.transposed(chord: a.chord, by: t)
            return m
        }
    }

    /// Whether a chord's word is at its place, with no chord of the team's over it.
    static func stands(_ added: AddedChord, on sections: [ChartSectionModel]) -> Bool { piece(of: added, in: sections) != nil }

    private static func piece(of added: AddedChord, in sections: [ChartSectionModel]) -> ChartLinePiece? {
        guard sections.indices.contains(added.sectionIndex), sections[added.sectionIndex].lines.indices.contains(added.lineIndex) else { return nil }
        let pieces = sections[added.sectionIndex].lines[added.lineIndex].pieces(showingChords: true)
        return pieces.first { $0.offset == added.offset && isFree($0, for: added) }
    }

    /// Whether a piece is a chord's word, with no chord of the team's over it.
    private static func isFree(_ piece: ChartLinePiece, for added: AddedChord) -> Bool { piece.chord == nil && hasWord(piece, of: added) }

    private static func hasWord(_ piece: ChartLinePiece, of added: AddedChord) -> Bool {
        piece.text.trimmingCharacters(in: .whitespaces).prefix(wordLimit) == GodRule.text(added.word).prefix(wordLimit)
    }

    /// Finds each chord's word again after the chart changed. `change` is the change since the chart the chords are on: a chord goes with its
    /// word wherever that went, and onto the word written instead of it. With no `change` to read, or for a chord that is not on that chart,
    /// its word and its old place are all there is: the same word on its line, else the nearest in the song.
    /// A chord whose word is gone, or now has a chord of the team's, is dropped. One chord to a place.
    public static func reconcile(_ added: [AddedChord], with sections: [ChartSectionModel], since change: ChartChange? = nil) -> [AddedChord] {
        var kept: [(chord: AddedChord, isSame: Bool)] = []
        for a in added {
            let old = change.flatMap { piece(of: a, in: $0.sections) }
            guard let now = old.map({ found(a, by: $0, in: sections, since: change) }) ?? found(a, in: sections).map({ ($0, true) }) else { continue }
            if let i = kept.firstIndex(where: { $0.chord.isAt(now.chord) }) {
                // The chord of the word itself stays before that of a word which is gone.
                if kept[i].isSame && !now.isSame { continue }
                kept.remove(at: i)
            }
            kept.append(now)
        }
        return kept.map(\.chord)
    }

    /// Where a chord goes with its word, `old` being the word on the chart before the change.
    private static func found(_ added: AddedChord, by old: ChartLinePiece, in sections: [ChartSectionModel], since change: ChartChange?) -> (
        chord: AddedChord, isSame: Bool
    )? {
        let letter = old.offset + old.text.prefix { $0.isWhitespace }.count
        let line = InkAnchor(section: added.sectionIndex, line: added.lineIndex, segment: 0)
        guard let word = change?.words.word(at: letter, of: line) else { return nil }
        let pieces = sections[word.line.section].lines[word.line.line].pieces(showingChords: true)
        guard let piece = pieces.last(where: { $0.offset <= word.offset }), piece.chord == nil else { return nil }
        var now = added
        (now.sectionIndex, now.lineIndex, now.offset) = (word.line.section, word.line.line, piece.offset)
        now.word = String(piece.text.trimmingCharacters(in: .whitespaces).prefix(wordLimit))
        return (now, word.isSame)
    }

    /// Where a chord's word is by the word alone.
    private static func found(_ added: AddedChord, in sections: [ChartSectionModel]) -> AddedChord? {
        var words: [(section: Int, line: Int, piece: ChartLinePiece)] = []
        for (s, section) in sections.enumerated() {
            for (l, line) in section.lines.enumerated() {
                words += line.pieces(showingChords: true).filter { hasWord($0, of: added) }.map { (s, l, $0) }
            }
        }
        let onLine = words.filter { $0.section == added.sectionIndex && $0.line == added.lineIndex }
        // A word still on its line is not looked for elsewhere: with a chord of the team's over it, this one goes.
        let near = (onLine.isEmpty ? words : onLine).filter { $0.piece.chord == nil }.min { a, b in
            (abs(a.section - added.sectionIndex), abs(a.line - added.lineIndex), abs(a.piece.offset - added.offset))
                < (abs(b.section - added.sectionIndex), abs(b.line - added.lineIndex), abs(b.piece.offset - added.offset))
        }
        guard let near else { return nil }
        var now = added
        (now.sectionIndex, now.lineIndex, now.offset) = (near.section, near.line, near.piece.offset)
        return now
    }
}
