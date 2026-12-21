import Foundation

/// What the song editor's one chart box holds, read the same way however the text got there (model rule 2 of the Add song plan):
/// chords above the words, ChordPro in brackets, or a mix, line by line. The box keeps the text as written; the chart always comes from
/// `ChordsAboveWords.convert` and then `ChordPro.parse`, so a sheet typed into the box is never saved with its chords read as words.
struct SongTextReading: Equatable {
    enum Notation: Equatable {
        case aboveWords
        case brackets
        case mixed
    }

    enum Kind: Equatable {
        case empty
        /// The text is one web address and nothing else: not a chord sheet (rule 8), so it is not saved as a song.
        case webAddress
        case wordsOnly
        case chords(count: Int, notation: Notation)
    }

    /// The text as ChordPro, which `ChordPro.parse` reads into the chart.
    var chordPro: String
    /// Lines that look like chords but have a word the app could not read as one; they stay plain text.
    var unreadable: [String]
    var kind: Kind
    /// True when the text holds chords and every one is in brackets, with no line the converter would change into a section. Only then does
    /// a line and section of the chart sit where the same line and section of the text do, which is what Beats per chord writes through.
    var holdsOnlyBracketChords: Bool

    var isWebAddress: Bool { kind == .webAddress }

    static func read(_ text: String) -> SongTextReading {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return SongTextReading(chordPro: "", unreadable: [], kind: .empty, holdsOnlyBracketChords: false) }
        let converted = ChordsAboveWords.convert(text)
        if isWebAddress(trimmed) {
            return SongTextReading(chordPro: converted.chordPro, unreadable: [], kind: .webAddress, holdsOnlyBracketChords: false)
        }
        var above = 0
        var bracketed = 0
        var labels = 0
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("{") { continue }
            if ChordsAboveWords.isLabel(line) {
                labels += 1
            } else if ChordPro.parseLine(line).contains(where: { $0.chord != nil }) {
                bracketed += 1
            } else if ChordsAboveWords.isChordLine(line) {
                above += 1
            }
        }
        let chart = ChordPro.parse(converted.chordPro)
        let count = chart.sections.filter { $0.repeatOf == nil }.flatMap(\.lines).flatMap(\.segments).filter { $0.chord != nil }.count
        let kind: Kind
        if count == 0 {
            kind = .wordsOnly
        } else {
            kind = .chords(count: count, notation: above > 0 ? (bracketed > 0 ? .mixed : .aboveWords) : .brackets)
        }
        return SongTextReading(
            chordPro: converted.chordPro, unreadable: converted.unreadable, kind: kind,
            holdsOnlyBracketChords: count > 0 && above == 0 && labels == 0)
    }

    /// One http or https address with no word beside it. A link among words is still a song's words.
    static func isWebAddress(_ trimmed: String) -> Bool {
        guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host?.isEmpty == false
    }
}
