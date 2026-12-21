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

    /// The same line's segment at `index`.
    public func segment(_ index: Int) -> InkAnchor { InkAnchor(section: section, line: line, segment: index) }
}
