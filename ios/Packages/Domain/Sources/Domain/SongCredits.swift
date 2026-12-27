import ChordKit
import Foundation

/// A song's credits in the two places it keeps them: the lines printed under the chart, and the chart's own `{artist}`, `{composer}`,
/// `{lyricist}`, `{copyright}` and `{ccli}` lines. Making one settles the two, so each names every credit the other does. A save sends the
/// server the chart with one field each for the writers, the copyright line and the number, so what the chart does not name is gone from
/// the group's other phones, and from this one after its next read (rule R31, `proofs/Rules/R31.lean`).
struct SongCredits: Equatable, Sendable {
    private(set) var printed: [String]
    private(set) var chart: ChartCredits

    /// `songbook` says the lines are a starter song's: its writers first, then its rights and what is said of its text.
    init(printed lines: [String], chart: ChartCredits, songbook: Bool = false) {
        var said = Self.withPlainNumber(chart)
        let sorted = Sorted(lines, said: said, songbook: songbook)

        let number = said.ccli ?? sorted.numbers.first
        // The server keeps one number, so a combined song's second one stays with the copyright lines.
        let otherNumbers = sorted.numbers.filter { $0 != number }.map(Self.numberLine)

        let writers = Self.settle(sorted.writers, with: Self.writerLines(of: said))
        if !writers.chartSaysAll { (said.artist, said.composer, said.lyricist) = (writers.lines.joined(separator: " · "), nil, nil) }
        let rights = Self.settle(sorted.rights + otherNumbers, with: [said.copyright].compactMap(\.self))
        if !rights.chartSaysAll { said.copyright = rights.lines.joined(separator: " | ") }
        said.ccli = number

        self.chart = said
        // The song's own number comes first of the numbers, as `CCLINumber.find` reads the first.
        printed =
            sorted.combined + writers.lines + rights.lines.filter { Self.number(in: $0) == nil } + (rights.lines.isEmpty ? sorted.notStated : [])
            + [number].compactMap { $0.map(Self.numberLine) } + rights.lines.filter { Self.number(in: $0) != nil } + sorted.church
    }

    /// The credits once another chart is set on the song: what the new chart names is the song's, and what it does not name stays as it was.
    init(printed: [String], chart old: ChartCredits, replacedBy new: ChartCredits) {
        var said = Self.withPlainNumber(new)
        let old = Self.withPlainNumber(old)
        if new.artist == nil, new.composer == nil, new.lyricist == nil {
            (said.artist, said.composer, said.lyricist) = (old.artist, old.composer, old.lyricist)
        }
        said.copyright = new.copyright ?? old.copyright
        said.ccli = said.ccli ?? old.ccli
        if said == old {
            self.init(asWritten: printed, chart: old)
        } else {
            let kept = Sorted(printed, said: old, songbook: false)
            self.init(printed: kept.combined + kept.notStated + kept.church, chart: said)
        }
    }

    private init(asWritten printed: [String], chart: ChartCredits) { (self.printed, self.chart) = (printed, chart) }

    /// The writers on one line; nil when the chart names none. A lone composer or lyricist is only the name.
    static func writersField(of chart: ChartCredits) -> String? {
        let lines = writerLines(of: chart)
        return lines.count > 1 ? lines.joined(separator: " · ") : chart.composer ?? chart.lyricist ?? chart.artist
    }

    // MARK: Sorting the printed lines

    /// The server's own words for a song sent with no credit at all (`SavedState.songBody`). It says nothing, so it is never put in a chart.
    static let notStatedLine = "Copyright not stated"
    private static let combinedTag = "Combined from "
    /// The line that says which songs a song was combined from. It names nobody, so it is printed and never put in a chart.
    static func combinedLine(_ first: String, _ second: String) -> String { "\(combinedTag)\(first) and \(second)" }

    private struct Sorted {
        var writers: [String] = []
        var rights: [String] = []
        var numbers: [String] = []
        var notStated: [String] = []
        var combined: [String] = []
        /// The church's own licence number, which is not the song's and is never sent with it.
        var church: [String] = []

        init(_ lines: [String], said: ChartCredits, songbook: Bool) {
            let namedWriters = names(in: writerLines(of: said))
            let namedRights = names(in: [said.copyright].compactMap(\.self))
            for (index, raw) in lines.enumerated() {
                let line = raw.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                if line.isEmpty || (line.hasPrefix(numberTag) && digits(line).isEmpty) { continue }
                if line.hasPrefix("CCLI Lic") {
                    church.append(line)
                } else if let number = number(in: line) {
                    numbers.append(number)
                } else if line == notStatedLine {
                    notStated = [line]
                } else if line.hasPrefix(combinedTag) {
                    combined.append(line)
                } else if covers(namedWriters, names(in: [line])) {
                    writers.append(line)
                } else if covers(namedRights, names(in: [line])) || (songbook ? index > 0 : isAboutRights(line)) {
                    rights.append(line)
                } else {
                    writers.append(line)
                }
            }
        }
    }

    private static func isAboutRights(_ line: String) -> Bool {
        let words = line.lowercased()
        // A line that starts as a number line and says more goes with the copyright lines, so nothing in it is lost.
        return words.hasPrefix("copyright") || line.hasPrefix(numberTag)
            || ["©", "(c)", "public domain", "all rights", "creativecommons.org/"].contains(where: words.contains) || line.hasSuffix("· Songbook")
    }

    private static func digits(_ text: String) -> String { text.filter(\.isNumber) }
    /// The chart with its number as digits alone.
    private static func withPlainNumber(_ chart: ChartCredits) -> ChartCredits {
        var chart = chart
        chart.ccli = chart.ccli.flatMap(CCLINumber.plain)
        return chart
    }

    private static let numberTag = "CCLI Song #"
    private static func numberLine(_ number: String) -> String { numberTag + number }

    /// The digits of a line that is a song number and nothing more ("CCLI Song #7014 123"); nil for any other line.
    static func number(in line: String) -> String? {
        guard line.hasPrefix(numberTag) else { return nil }
        let rest = line.dropFirst(numberTag.count)
        return rest.allSatisfy(CCLINumber.isInNumber) ? CCLINumber.plain(String(rest)) : nil
    }

    // MARK: Whether one says what the other does

    /// One name or phrase of a credit line, with the part the person had when the line says it as the chart's own directives print it.
    private struct Name: Hashable {
        var role: String?
        var words: String

        init(_ text: String) {
            if let number = number(in: text) {
                (role, words) = (nil, numberLine(number))
                return
            }
            for role in ["Music:", "Words:"] where text.hasPrefix(role) {
                let words = text.dropFirst(role.count).trimmingCharacters(in: .whitespaces)
                if !words.isEmpty {
                    (self.role, self.words) = (role, words)
                    return
                }
            }
            (role, words) = (nil, text)
        }

        func says(_ other: Name) -> Bool { words == other.words && (other.role == nil || role == other.role) }
    }

    /// What the lines name. A comma parts names too, since a SongSelect sheet's writers are printed "A | B" and stand in its chart as "A, B".
    private static func names(in lines: [String]) -> [Name] {
        lines.flatMap { line in
            line.split { $0 == "·" || $0 == "|" || $0 == "," }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(Name.init)
        }
    }

    private static func covers(_ said: [Name], _ asked: [Name]) -> Bool { asked.allSatisfy { name in said.contains { $0.says(name) } } }

    /// The lines without the ones that add nothing to the others.
    private static func tidied(_ lines: [String]) -> [String] {
        lines.reduce(into: []) { kept, line in
            if covers(names(in: kept), names(in: [line])) { return }
            kept.removeAll { covers(names(in: [line]), names(in: [$0])) }
            kept.append(line)
        }
    }

    /// The writers a chart names, as they are printed.
    private static func writerLines(of chart: ChartCredits) -> [String] {
        tidied([chart.composer.map { "Music: \($0)" }, chart.lyricist.map { "Words: \($0)" }, chart.artist].compactMap(\.self))
    }

    /// The lines that name all both do, and whether the chart said it all already. The printed lines stay as they are written when they
    /// name as much as the chart.
    private static func settle(_ printed: [String], with chart: [String]) -> (lines: [String], chartSaysAll: Bool) {
        let lines = tidied(printed)
        guard covers(names(in: chart), names(in: lines)) else { return (tidied(lines + chart), false) }
        return (covers(names(in: lines), names(in: chart)) ? lines : chart, true)
    }
}

extension Song {
    /// The first credit line of a song combined from two.
    public static func combinedLine(_ first: Song, _ second: Song) -> String { SongCredits.combinedLine(first.title, second.title) }

    /// Everyone the chart names as a writer, on one line; nil when it names nobody.
    public var writersLine: String? { SongCredits.writersField(of: ChartCredits(meta: chart.meta)) }
}
