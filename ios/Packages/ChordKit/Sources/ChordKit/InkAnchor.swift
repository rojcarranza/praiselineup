import Foundation

/// One chord-and-syllable piece of a chart line: the unit a stroke attaches to.
public struct InkAnchor: Hashable, Codable, Sendable {
    /// The section in the song's chart, counted after repeats are folded away ("Chorus again"), which no layout changes.
    public var section: Int
    /// The line in that section.
    public var line: Int
    /// The segment of the line: a chord with the words up to the next chord.
    public var segment: Int

    public init(section: Int, line: Int, segment: Int) {
        self.section = section
        self.line = line
        self.segment = segment
    }

    /// Where ink waits whose section the chart no longer has: no page shows it.
    public static let gone = InkAnchor(section: -1, line: 0, segment: 0)

    /// The same line's segment at `index`.
    public func segment(_ index: Int) -> InkAnchor { InkAnchor(section: section, line: line, segment: index) }
}

/// A word of a line, by the segment it is in and its place there: what ink drawn by a word is kept at (`ChartLinePiece.word`).
public struct InkSegmentWord: Hashable, Sendable {
    public var segment: Int
    public var word: Int

    public init(segment: Int, word: Int) {
        self.segment = segment
        self.word = word
    }
}
