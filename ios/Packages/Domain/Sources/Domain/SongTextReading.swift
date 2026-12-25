import ChordKit
import Foundation

/// What the song editor's one chart box holds, read the same way however the text got there (model rule 2 of the Add song plan):
/// chords above the words, ChordPro in brackets, or a mix, line by line. The box keeps the text as written; the chart always comes from
/// `ChordsAboveWords.convert` and then `ChordPro.parse`, so a sheet typed into the box is never saved with its chords read as words.
public struct SongTextReading: Equatable, Sendable {
    public enum Notation: Equatable, Sendable {
        case aboveWords
        case brackets
        case mixed
    }

    public enum Kind: Equatable, Sendable {
        case empty
        /// The text is one web address and nothing else: not a chord sheet (rule 8), so it is not saved as a song.
        case webAddress
        case wordsOnly
        case chords(count: Int, notation: Notation)
    }

    /// The text as ChordPro, which `ChordPro.parse` reads into the chart.
    public var chordPro: String
    /// What `chordPro` reads as, parsed once here so the editor does not parse the same text again for each key typed.
    public var chart: ChordProSong
    /// Lines that look like chords but have a word the app could not read as one; they stay plain text.
    public var unreadable: [String]
    public var kind: Kind
    /// True when the text holds chords and every one is in brackets, with no line the converter would change into a section. Only then does
    /// a line and section of the chart sit where the same line and section of the text do, which is what Beats per chord writes through.
    public var holdsOnlyBracketChords: Bool

    public var isWebAddress: Bool { kind == .webAddress }

    public static func read(_ text: String) -> SongTextReading {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return SongTextReading(chordPro: "", chart: ChordPro.parse(""), unreadable: [], kind: .empty, holdsOnlyBracketChords: false) }
        let converted = ChordsAboveWords.convert(text)
        if isWebAddress(trimmed) {
            return SongTextReading(
                chordPro: converted.chordPro, chart: ChordPro.parse(converted.chordPro), unreadable: [], kind: .webAddress, holdsOnlyBracketChords: false)
        }
        let chart = ChordPro.parse(converted.chordPro)
        let (above, bracketed, labels) = (converted.chordLines, converted.bracketLines, converted.labelLines)
        let count = chart.sections.filter { $0.repeatOf == nil }.flatMap(\.lines).flatMap(\.segments).filter { $0.chord != nil }.count
        let kind: Kind
        if count == 0 {
            kind = .wordsOnly
        } else {
            kind = .chords(count: count, notation: above > 0 ? (bracketed > 0 ? .mixed : .aboveWords) : .brackets)
        }
        return SongTextReading(
            chordPro: converted.chordPro, chart: chart, unreadable: converted.unreadable, kind: kind,
            holdsOnlyBracketChords: count > 0 && above == 0 && labels == 0)
    }

    /// One http or https address with no word beside it. A link among words is still a song's words.
    public static func isWebAddress(_ trimmed: String) -> Bool {
        guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host?.isEmpty == false
    }
}
