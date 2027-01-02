import ChordKit
import Foundation
import PDFKit

#if canImport(UIKit)
    import UIKit
    private typealias PlatformFont = UIFont
#else
    import AppKit
    private typealias PlatformFont = NSFont
#endif

/// What one SongSelect chord-sheet PDF holds, read from its text layer (PRE-9 piece 5): the song's details, its chart with
/// every chord placed over the syllable it was printed above, and whatever stopped a complete reading.
struct SongSelectReading {
    var fileName: String
    var pageCount = 0
    var title: String?
    var writers: [String] = []
    /// The key as the sheet prints it: "E", "Bb", "C#m".
    var writtenKey: String?
    /// The tempo as the sheet prints it: "125", "68.5", "ca. 80".
    var writtenTempo: String?
    var tempo: Int? { writtenTempo.flatMap(Double.init).flatMap { Int(exactly: $0.rounded(.towardZero)) } }
    var time: String?
    /// The header lines the sheet prints by name that have no place of their own above, such as "Subtitle: Evening hymn", by directive.
    var namedHeaders: [String: String] = [:]
    /// The lines under the title that are neither the writers nor printed by name, such as "(based on the recording by …)", in the sheet's order.
    var unnamedHeaders: [String] = []
    /// The copyright line or lines under the song.
    var copyright: [String] = []
    var ccliNumber: String?
    /// The church's licence number, as "CCLI Licence 123456".
    var licence: String?
    /// True when the sheet ends with SongSelect's own terms or licence line, which no other source prints.
    var sawTerms = false
    /// "en" for "CCLI Song #", "nl" for "CCLI Lied #".
    var footerLanguage: String?
    var sections: [ChartSectionModel] = []
    /// Chord lines in the sheet, and how many of them sat over a lyric line.
    var chordLines = 0
    var chordLinesOverLyrics = 0
    /// Chords that landed inside a word the sheet did not split there; a sheet breaks a word where a chord changes ("be - fore").
    var chordsInsideWords = 0
    /// Letter pairs the PDF drew as one glyph without saying which letters ("fi" or "fl"); the reader guesses from the next letter.
    var guessedLigatures = 0
    /// Why the reading is not complete, in plain words; empty when it is.
    var problems: [String] = []
    /// Pages the text gave no chord of the song for, counted from 0: `UnreadPages` looks whether a picture on them holds some.
    var pagesWithoutChords: Set<Int> = []
    /// Pages with chords in their text after the song's footer or in another key, with nothing that starts another sheet: the song goes on there unread.
    var pagesLeftOut: Set<Int> = []
    /// Pages of other sheets after the song: the same song printed again in another key, or another song.
    var pagesOfOthers: Set<Int> = []

    /// The writers under the title, then those the sheet names as composer and lyricist.
    var allWriters: [String] { writers + [namedHeaders["composer"], namedHeaders["lyricist"]].compactMap(\.self) }
    /// The subtitle the sheet names, then its unnamed lines: a second line of writers looks the same as a subtitle, so none is taken for a credit.
    var subtitle: String? {
        let lines = [namedHeaders["subtitle"]].compactMap(\.self) + unnamedHeaders
        return lines.isEmpty ? nil : lines.joined(separator: " | ")
    }
    var chordCount: Int { sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } } }
    var isComplete: Bool { problems.isEmpty }
    /// True when the sheet has a title and chords, whether or not it is SongSelect's.
    var hasChart: Bool { title != nil && chordCount > 0 }
    /// The first chord's root, the key of a sheet that does not say its own.
    var firstChordKey: String? {
        for section in sections {
            for line in section.lines {
                for seg in line.segments {
                    if let c = seg.chord, let chord = Chord.parse(c) { return chord.root.name(ascii: true) + (chord.isMinor ? "m" : "") }
                }
            }
        }
        return nil
    }
    /// True when the sheet has SongSelect's header line and footer.
    var isSongSelectLayout: Bool { writtenKey != nil && ccliNumber != nil }
}

/// Reads SongSelect chord-sheet PDFs. The text layer places each chord as its own run above the lyric syllable it belongs to,
/// so the reader groups runs into lines by their position, tells chords, labels and lyrics apart, and puts each chord over the
/// syllable whose left edge it shares. Pages may hold two columns; the SongSelect footer ends the song.
/// The import problem messages are stored as plain text; one that is matched later is built here so the match follows the language.
enum ImportProblem {
    /// How a missing "Key - …" line starts; a sheet whose chart was read anyway has the message dropped by this prefix.
    static var noKeyLine: String { String(localized: "No key line") }
}

enum SongSelectPDF {
    static func read(url: URL) -> SongSelectReading {
        var reading = SongSelectReading(fileName: url.lastPathComponent)
        guard let document = PDFDocument(url: url) else {
            reading.problems.append(String(localized: "Not a PDF the app can open"))
            return reading
        }
        reading.pageCount = document.pageCount
        var builder = ChartBuilder()
        var footer = FooterState()
        var index = 0
        while index < document.pageCount {
            let page = document.page(at: index)
            let runs = page.map { runs(on: $0) } ?? []
            let printed = footer.closed ? (reading.ccliNumber, reading.copyright) : nil
            if footer.closed {
                guard let page, goesOn(runs, bounds: page.bounds(for: .mediaBox), after: reading) else { break }
                footer.closed = false
            }
            let before = builder.chordLines
            let isSongs = page.map { page in
                readPage(runs: runs, bounds: page.bounds(for: .mediaBox), pageIndex: index, into: &reading, builder: &builder, footer: &footer)
            }
            // The footer printed again adds nothing to the first.
            if let printed { (reading.ccliNumber, reading.copyright) = printed }
            if isSongs == false { break }
            if builder.chordLines == before { reading.pagesWithoutChords.insert(index) }
            index += 1
        }
        sortPagesAfterSong(index..<document.pageCount, of: document, into: &reading)
        reading.sections = builder.finish()
        reading.chordLines = builder.chordLines
        reading.chordLinesOverLyrics = builder.chordLinesOverLyrics
        reading.chordsInsideWords = builder.chordsInsideWords
        reading.guessedLigatures = builder.guessedLigatures
        if reading.title == nil { reading.problems.append(String(localized: "No title")) }
        if reading.writtenKey == nil { reading.problems.append(ImportProblem.noKeyLine + " (Key - …)") }
        // The CCLI number and the copyright line are not required: a sheet from anywhere else has neither, and SongSelect's own always have both.
        if reading.sections.isEmpty {
            reading.problems.append(String(localized: "No chart text; the pages may be pictures"))
        } else if reading.chordCount == 0 {
            reading.problems.append(String(localized: "No chords found"))
        }
        return reading
    }

    /// What the pages after the song's end are: other sheets from the first page that starts one, and before it the song's own.
    private static func sortPagesAfterSong(_ pages: Range<Int>, of document: PDFDocument, into reading: inout SongSelectReading) {
        for index in pages {
            guard let page = document.page(at: index) else {
                reading.pagesLeftOut.insert(index)
                continue
            }
            let runs = runs(on: page)
            if startsSheet(runs, after: reading) {
                reading.pagesOfOthers = Set(index..<pages.upperBound)
                return
            }
            if holdsSong(runs, bounds: page.bounds(for: .mediaBox)) { reading.pagesLeftOut.insert(index) } else { reading.pagesWithoutChords.insert(index) }
        }
    }

    /// Whether a page is the first of another sheet: it has a CCLI number that is not the song's, or a title on top, the song's own or one in
    /// larger letters than the page's others. A key line alone starts none, since a song can change key.
    private static func startsSheet(_ runs: [Run], after reading: SongSelectReading) -> Bool {
        if runs.contains(where: { run in capture(ccliPattern, in: run.text).map { $0 != reading.ccliNumber } ?? false }) { return true }
        let shown = runs.filter {
            let text = $0.text.trimmingCharacters(in: .whitespaces)
            return !isFactsRun(text) && !matches(pageMarkerPattern, text) && !matches(webAddressPattern, text)
        }
        guard let top = visualLines(shown).first, case let text = joined(top) else { return false }
        if let title = reading.title, text.localizedCaseInsensitiveContains(title), !matches(pageHeaderPattern, text) { return true }
        let sizes = shown.map(\.size).sorted()
        return classify(top, bodyHasBold: false) == .lyrics && (top.first?.size ?? 0) > sizes[sizes.count / 2] * 1.15
    }

    /// Whether the song goes on after its footer: some sheets print the footer on every page, so a page with chords over words and no start of
    /// another sheet is read on when its own footer names the song, by its CCLI number or its title.
    private static func goesOn(_ runs: [Run], bounds: CGRect, after reading: SongSelectReading) -> Bool {
        guard !startsSheet(runs, after: reading), holdsSong(runs, bounds: bounds) else { return false }
        let lines = visualLines(runs).map(joined)
        if let number = reading.ccliNumber, lines.contains(where: { capture(ccliPattern, in: $0) == number }) { return true }
        // The title line can hold the artist's name too, so the footer's name for the song is looked for in it: “We Worship You” | Words and music by …
        return lines.contains { line in
            let name = line.components(separatedBy: " | ")[0].trimmingCharacters(in: CharacterSet(charactersIn: " \"“”„'‘’"))
            return reading.copyright.contains(line) && name.count > 2 && reading.title?.localizedCaseInsensitiveContains(name) == true
        }
    }

    /// Whether these runs hold chords over words, read on their own.
    private static func holdsSong(_ runs: [Run], bounds: CGRect) -> Bool {
        var alone = SongSelectReading(fileName: "")
        var builder = ChartBuilder()
        var footer = FooterState()
        _ = readPage(runs: runs, bounds: bounds, pageIndex: 1, into: &alone, builder: &builder, footer: &footer)
        return builder.chordLinesOverLyrics > 0
    }

    // MARK: Text runs

    /// One positioned piece of text as the PDF draws it, with the left and right edge of every character.
    struct Glyph {
        /// Usually one character; a ligature such as "ﬁ" is written out as its letters.
        var text: String
        var minX: CGFloat
        var maxX: CGFloat
        /// The first glyph of a run: a syllable the sheet drew on its own under a chord starts one.
        var startsRun = false
        /// Set by the picture reader for a letter it is not sure of; a PDF's own text is never unsure.
        var isUnsure = false
        var isWhitespace: Bool { text.allSatisfy(\.isWhitespace) }
        /// A glyph the PDF left without letters, usually a "fi" or "fl" ligature in Helvetica.
        var isUnknownLigature: Bool { text == "\0" }
    }

    struct Run {
        var text: String
        var glyphs: [Glyph]
        var minX: CGFloat
        var maxX: CGFloat
        var minY: CGFloat
        var fontName: String
        var size: CGFloat
        var bold: Bool { fontName.lowercased().contains("bold") }
    }

    static func runs(on page: PDFPage) -> [Run] {
        guard let whole = page.selection(for: page.bounds(for: .mediaBox)) else { return [] }
        var runs: [Run] = []
        for selection in whole.selectionsByLine() {
            guard var text = selection.string else { continue }
            while let last = text.last, last.isNewline { text.removeLast() }
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            var locations = Set<Int>()
            for i in 0..<selection.numberOfTextRanges(on: page) {
                let range = selection.range(at: i, on: page)
                for location in range.location..<(range.location + range.length) { locations.insert(location) }
            }
            var glyphs: [Glyph] = []
            for location in locations.sorted() {
                guard glyphs.count < text.count,
                    let one = page.selection(for: NSRange(location: location, length: 1)), let s = one.string, !s.isEmpty
                else { continue }
                let box = one.bounds(for: page)
                let plain = s.precomposedStringWithCompatibilityMapping.replacingOccurrences(of: "\n", with: "")
                // The range's trailing line break maps onto the last glyph again.
                if let last = glyphs.last, last.text == plain, abs(last.minX - box.minX) < 0.01 { continue }
                glyphs.append(Glyph(text: plain, minX: box.minX, maxX: box.maxX, startsRun: glyphs.isEmpty))
            }
            let box = selection.bounds(for: page)
            var fontName = ""
            var size: CGFloat = 0
            if let attributed = selection.attributedString, attributed.length > 0,
                let font = attributed.attribute(.font, at: 0, effectiveRange: nil) as? PlatformFont
            {
                fontName = font.fontName
                size = font.pointSize
            }
            runs.append(Run(text: text, glyphs: glyphs, minX: box.minX, maxX: box.maxX, minY: box.minY, fontName: fontName, size: size))
        }
        return runs
    }

    /// Runs that share a baseline, top of the page first, left to right within a line.
    static func visualLines(_ runs: [Run]) -> [[Run]] {
        let sorted = runs.sorted { $0.minY != $1.minY ? $0.minY > $1.minY : $0.minX < $1.minX }
        var lines: [[Run]] = []
        for run in sorted {
            if let last = lines.last, let first = last.first, abs(first.minY - run.minY) <= max(2.5, first.size * 0.3) {
                lines[lines.count - 1].append(run)
            } else {
                lines.append([run])
            }
        }
        return lines.map { $0.sorted { $0.minX < $1.minX } }
    }

    // MARK: Header and footer

    private struct FooterState {
        var closed = false
        /// Where the sheet's two columns part, once a page has shown it; a page with little in its second column keeps it.
        var boundary: CGFloat?
    }

    /// Where a column of a page stands in the footer: a column ends its own text at the copyright line, the other column goes on.
    private struct ColumnFooter {
        var started = false
        var carry: String?
        /// The CCLI number ends the footer's copyright text.
        var numbered = false
        /// Text that is no part of the footer came after it.
        var ended = false
    }

    /// "\b" would not do for the end of the name: none stands after "F#", which then reads as "F".
    static let keyPattern = try! NSRegularExpression(pattern: #"Key\s*[-:–]\s*([A-G](?:#|b|♯|♭)?m?)(?![\w#♯♭])"#)
    /// An empty tempo ends at the next name on its line: "Tempo: Time: 4/4" says none.
    static let tempoPattern = try! NSRegularExpression(pattern: #"(?:Tempo|BPM)\s*[-:–]\s*((?:(?!Time|Key)[^\d|]){0,12}\d+(?:\.\d+)?)"#)
    static let timePattern = try! NSRegularExpression(pattern: #"Time\s*[-:–]\s*(\d+/\d+)"#)
    static let ccliPattern = try! NSRegularExpression(pattern: #"CCLI[ -](?:Song|Lied)\s*(?:#|No\.?|Nr\.?)\s*(\d+)"#)
    /// A footer line that ends inside the CCLI phrase, which carries on in the next line.
    static let ccliPartialPattern = try! NSRegularExpression(pattern: #"CCLI(?:[ -](?:Song|Lied)(?:\s*(?:#|No\.?|Nr\.?))?)?\s*$"#)
    static let licencePattern = try! NSRegularExpression(pattern: #"CCLI[ -](?:Licen[cs]e|Licentie)\s*(?:#|No\.?|Nr\.?)?\s*(\d+)"#)
    /// The line of facts a sheet prints under its title: "Key - E | Tempo - 79 | Time - 4/4" or "Key: B · Tempo: 104 · Time: 4/4".
    static let factsPattern = try! NSRegularExpression(pattern: #"^(?:Key|Tempo|Time|BPM)\s*[-:–]"#)
    static let pageMarkerPattern = try! NSRegularExpression(pattern: #"^Page\s+\d+(?:\s+of\s+\d+)?$"#, options: .caseInsensitive)
    static let webAddressPattern = try! NSRegularExpression(pattern: #"^(?:https?://|www\.)\S+$"#, options: .caseInsensitive)
    static let diagramNoisePattern = try! NSRegularExpression(pattern: #"^(?:[•●\s]+|[xo0-9\s]+)$"#)

    private static func capture(_ pattern: NSRegularExpression, in text: String) -> String? {
        guard let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let range = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[range])
    }

    private static func matches(_ pattern: NSRegularExpression, _ text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func isTermsLine(_ text: String) -> Bool {
        text.contains("SongSelect") && (text.contains("Terms of Use") || text.contains("gebruiksvoorwaarden")) || text.contains("www.ccli.com")
    }

    /// A header line the sheet prints by name, such as "Subtitle: Evening hymn", that the facts, the writers and the footer have no place for.
    private static func namedHeader(_ text: String) -> (name: String, value: String)? {
        guard let colon = text.firstIndex(of: ":"),
            let name = SongImport.printedHeaders[text[..<colon].lowercased().trimmingCharacters(in: .whitespaces)],
            ["subtitle", "composer", "lyricist", "original_key"].contains(name)
        else { return nil }
        let value = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : (name, value)
    }

    private static func isFactsRun(_ text: String) -> Bool {
        matches(factsPattern, text) || (text.contains("Key") && capture(keyPattern, in: text) != nil && (text.contains("Tempo") || text.contains("Time")))
    }

    /// The dots, fret numbers and "x o" marks of the chord diagrams some sheets print beside the chart; they are small or round, never words.
    private static func isDiagramNoise(_ run: Run) -> Bool {
        let text = run.text.trimmingCharacters(in: .whitespaces)
        guard matches(diagramNoisePattern, text) else { return false }
        return text.contains("•") || text.contains("●") || run.size <= 7.5
    }

    /// What the footer's CCLI line says before the number: the end of the copyright text ("... Publishing). CCLI Song No.").
    private static func textBeforeCCLI(_ text: String) -> String {
        guard let range = text.range(of: "CCLI") else { return "" }
        return String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
    }

    /// False for a page that starts the same song in another key, which is not read.
    private static func readPage(
        runs allRuns: [Run], bounds: CGRect, pageIndex: Int, into reading: inout SongSelectReading,
        builder: inout ChartBuilder, footer: inout FooterState
    ) -> Bool {
        // A later page that opens with another key is the same song printed in that key; the first key is the one kept.
        if pageIndex > 0, let written = reading.writtenKey,
            let other = allRuns.lazy.filter({ isFactsRun($0.text) }).compactMap({ capture(keyPattern, in: $0.text) }).first, other != written
        {
            footer.closed = true
            return false
        }
        // Single runs that are not part of the chart: the facts line, the web address, "Page 1 of 2", chord diagrams.
        var runs: [Run] = []
        var diagram: [Run] = []
        var factsY: CGFloat?
        for run in allRuns {
            let text = run.text.trimmingCharacters(in: .whitespaces)
            if matches(pageMarkerPattern, text) || matches(webAddressPattern, text) { continue }
            // A picture embedded in the page leaves an object mark in the text layer.
            if text.unicodeScalars.allSatisfy({ $0 == "\u{FFFC}" || $0.properties.isWhitespace }) { continue }
            if isFactsRun(text) {
                if reading.writtenKey == nil { reading.writtenKey = capture(keyPattern, in: text) }
                if reading.writtenTempo == nil { reading.writtenTempo = capture(tempoPattern, in: text) }
                if reading.time == nil { reading.time = capture(timePattern, in: text) }
                factsY = max(factsY ?? run.minY, run.minY)
                continue
            }
            if isDiagramNoise(run) {
                diagram.append(run)
                continue
            }
            runs.append(run)
        }
        guard !runs.isEmpty else { return true }
        var boundary = columnBoundary(runs + diagram, pageWidth: bounds.width)
        if boundary == nil, let known = footer.boundary, !runs.contains(where: { $0.minX < known - 3 && $0.maxX > known + 3 }) { boundary = known }
        if let boundary { footer.boundary = boundary }
        let columnRuns: [[Run]] = boundary == nil ? [runs] : [runs.filter { $0.minX < boundary! }, runs.filter { $0.minX >= boundary! }]
        let titleSize = pageIndex == 0 ? (columnRuns[0].map(\.size).max() ?? 0) : 0
        var inHeader = pageIndex == 0 && reading.title == nil
        var titleFamily = ""
        var body: [[Run]] = []
        var columns: [[[Run]]] = []
        for (columnIndex, column) in columnRuns.enumerated() {
            var f = ColumnFooter()
            var lines: [[Run]] = []
            var afterFooter: [Run] = []
            for line in visualLines(column) {
                if f.ended {
                    afterFooter += line
                    continue
                }
                let text = joined(line)
                // The footer wraps anywhere, even inside "CCLI Song No. 123": a line that ends mid-phrase waits for the next one.
                let probe = f.carry.map { $0 + " " + text } ?? text
                f.carry = nil
                if let number = capture(ccliPattern, in: probe) {
                    reading.ccliNumber = number
                    reading.footerLanguage = probe.contains("Lied") ? "nl" : "en"
                    if f.started, !reading.copyright.isEmpty, case let before = textBeforeCCLI(probe), !before.isEmpty {
                        reading.copyright[reading.copyright.count - 1] += " " + before
                    }
                    f.started = true
                    f.numbered = true
                    footer.closed = true
                    continue
                }
                if matches(ccliPartialPattern, text) {
                    f.carry = text
                    f.started = true
                    continue
                }
                if text.hasPrefix("©") || text.hasPrefix("(c) ")
                    || (line.first?.size ?? 12) <= 9.5 && text.range(of: " | Words and music by", options: .caseInsensitive) != nil
                    || text.lowercased().hasPrefix("copyright ")
                {
                    reading.copyright.append(text)
                    f.started = true
                    continue
                }
                if isTermsLine(text) {
                    f.started = true
                    footer.closed = true
                    reading.sawTerms = true
                    continue
                }
                if let licence = capture(licencePattern, in: text) {
                    reading.licence = "CCLI Licence \(licence)"
                    reading.sawTerms = true
                    f.started = true
                    footer.closed = true
                    continue
                }
                if f.started {
                    // A wrapped copyright line continues the footer; anything larger is another document appended after the song.
                    if f.numbered {
                        afterFooter += line
                        continue
                    }
                    if let size = line.first?.size, size <= (reading.copyright.isEmpty ? 0 : 8), !reading.copyright.isEmpty {
                        reading.copyright[reading.copyright.count - 1] += " " + text
                        continue
                    }
                    footer.closed = true
                    f.ended = true
                    afterFooter += line
                    continue
                }
                let named = namedHeader(text)
                if pageIndex > 0, let named, reading.namedHeaders[named.name] == named.value { continue }
                // Only above the page's words, since a song can sing its subtitle.
                if pageIndex > 0, columnIndex == 0, lines.isEmpty, reading.unnamedHeaders.contains(text) { continue }
                if pageIndex > 0,
                    text == reading.title || text == reading.writers.joined(separator: " | ")
                        || (line.first.map { $0.minY > bounds.height - 60 } ?? false) && matches(pageHeaderPattern, text)
                {
                    continue
                }
                if inHeader, columnIndex == 0 {
                    let family = line.first?.fontName.split(separator: "-").first.map(String.init) ?? ""
                    if reading.title == nil, let first = line.first, first.size >= titleSize - 0.5 {
                        reading.title = text
                        titleFamily = family
                        continue
                    }
                    if reading.title != nil, let named {
                        reading.namedHeaders[named.name] = named.value
                        continue
                    }
                    // The artist: the line under the title, above or just under the facts line.
                    if reading.title != nil, family == titleFamily, classify(line, bodyHasBold: false) == .lyrics,
                        reading.writers.isEmpty || (factsY.map { (line.first?.minY ?? 0) > $0 - 1 } ?? false)
                    {
                        if text.hasPrefix("(") || !reading.writers.isEmpty {
                            reading.unnamedHeaders.append(text)
                        } else {
                            // Some sheets print the same name once for each of its credits: "A / A / A".
                            var seen = Set<String>()
                            reading.writers = text.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                                .map { $0.components(separatedBy: " / ").filter { seen.insert($0).inserted }.joined(separator: " / ") }.filter { !$0.isEmpty }
                        }
                        continue
                    }
                    inHeader = false
                }
                lines.append(line)
            }
            if !startsSheet(afterFooter, after: reading), holdsSong(afterFooter, bounds: bounds) { reading.pagesLeftOut.insert(pageIndex) }
            columns.append(lines)
        }
        let bodyRuns = columns.flatMap { $0.flatMap { $0 } }
        let bodyHasBold = bodyRuns.contains(where: \.bold)
        for column in columns {
            for line in column {
                let size = line.first?.size ?? 9
                let y = line.first?.minY ?? 0
                switch classify(line, bodyHasBold: bodyHasBold) {
                case .label(let label): builder.label(label)
                case .chords(let tokens):
                    // A row of chord names right above a row of diagram dots is the sheet's chord legend, not part of the song.
                    let left = line.map(\.minX).min() ?? 0
                    let right = line.map(\.maxX).max() ?? 0
                    if diagram.contains(where: { $0.minX >= left - 6 && $0.minX <= right + 6 && y - $0.minY >= -2 && y - $0.minY <= 16 }) { continue }
                    builder.chords(tokens, size: size, y: y)
                case .lyrics:
                    let text = joined(line)
                    if matches(noteLinePattern, text) {
                        builder.note(String(text.dropFirst().dropLast()))
                    } else {
                        let font = line.first?.fontName.lowercased() ?? ""
                        builder.lyrics(mergedGlyphs(line), size: size, y: y, monospaced: font.contains("courier") || font.contains("mono"))
                    }
                }
            }
        }
        return true
    }

    /// A page's top line on a later page of a SongSelect sheet: "Title - 2", or "Page 2".
    private static let pageHeaderPattern = try! NSRegularExpression(pattern: #" - \d+$|^Page \d+$"#)
    /// A short line in brackets between lyrics, "(Repeat)", is a note to the line above it.
    private static let noteLinePattern = try! NSRegularExpression(pattern: #"^\([^()]{1,24}\)$"#)

    /// The runs of a line as one string, a space between runs that do not touch.
    static func joined(_ line: [Run]) -> String {
        var out = ""
        var lastMaxX: CGFloat = -.infinity
        for run in line {
            if !out.isEmpty, run.minX - lastMaxX > 1 || !out.hasSuffix(" ") { out += " " }
            out += run.text
            lastMaxX = run.maxX
        }
        return out.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Two columns start where at least three runs share a left edge near the middle of the page and no run crosses it.
    static func columnBoundary(_ runs: [Run], pageWidth: CGFloat) -> CGFloat? {
        let mid = pageWidth / 2
        let starts = runs.map(\.minX).filter { $0 > mid - 15 && $0 < mid + 70 }.sorted()
        var clusters: [(x: CGFloat, count: Int)] = []
        for x in starts {
            if let last = clusters.last, x - last.x <= 1.5 { clusters[clusters.count - 1].count += 1 } else { clusters.append((x, 1)) }
        }
        for cluster in clusters where cluster.count >= 3 {
            // A line above the top of the columns (the artist under the title) or under their bottom (a centred footer) may run across the middle.
            let inside = runs.filter { abs($0.minX - cluster.x) <= 1.5 }.map(\.minY)
            let top = inside.max() ?? 0
            let bottom = inside.min() ?? 0
            let crossed = runs.contains { $0.minX < cluster.x - 3 && $0.maxX > cluster.x + 3 && $0.minY <= top + 10 && $0.minY >= bottom - 8 }
            if !crossed { return cluster.x - 1 }
        }
        return nil
    }

    // MARK: Line kinds

    enum LineKind: Equatable {
        case label(String)
        case chords([ChordToken])
        case lyrics
    }

    struct ChordToken: Equatable {
        var text: String
        var x: CGFloat
        /// True when any of its letters is unsure.
        var isUnsure = false
    }

    static let sectionWords: Set<String> = [
        "VERSE", "CHORUS", "BRIDGE", "INTRO", "ENDING", "OUTRO", "INSTRUMENTAL", "PRE-CHORUS", "PRECHORUS", "POST-CHORUS", "TAG",
        "TURNAROUND", "TURN", "END", "INTERLUDE", "VAMP", "MISC", "REFRAIN", "CODA", "COUPLET", "REFREIN", "BRUG", "TUSSENSPEL", "EINDE", "SOLO", "BREAK",
    ]
    static let chordPattern = try! NSRegularExpression(
        pattern: #"^\(?[A-G](?:#|b|♯|♭)?(?:maj|ma|min|mi|dim|aug|sus|add|no|[mM0-9#b+\-°ø()])*(?:/[A-G](?:#|b|♯|♭)?\d*)?\)?\*{0,2}$|^/[A-G](?:#|b|♯|♭)?$"#)

    /// A bar line, a beat mark or a repeat sign: what a bar row is written with between its chords.
    static func isBarMark(_ token: String) -> Bool {
        !token.isEmpty && token.allSatisfy { "/|:%".contains($0) }
    }

    static func isChord(_ token: String) -> Bool {
        chordPattern.firstMatch(in: token, range: NSRange(token.startIndex..., in: token)) != nil
    }

    /// Bars, beats, "N.C." and bracketed directions sit on chord lines beside the chords.
    static func isChordLineAnnotation(_ token: String) -> Bool {
        if token.hasPrefix("(") || token.hasSuffix(")") { return true }
        if ["N.C.", "NC", "x2", "x3", "2x", "3x", "X2", "X3"].contains(token) { return true }
        return token.unicodeScalars.allSatisfy { !CharacterSet.alphanumerics.contains($0) }
    }

    /// Whitespace-separated tokens with the left edge of each, bracketed directions kept together ("(To Chorus)").
    static func tokens(of line: [Run]) -> [ChordToken] {
        var tokens: [ChordToken] = []
        for run in line {
            var current: ChordToken?
            for glyph in run.glyphs {
                if glyph.isWhitespace {
                    if let current { tokens.append(current) }
                    current = nil
                } else {
                    var token = current ?? ChordToken(text: "", x: glyph.minX)
                    token.text += glyph.text
                    token.isUnsure = token.isUnsure || glyph.isUnsure
                    current = token
                }
            }
            if let current { tokens.append(current) }
        }
        var grouped: [ChordToken] = []
        var open: ChordToken?
        for token in tokens {
            if var group = open {
                group.text += " " + token.text
                group.isUnsure = group.isUnsure || token.isUnsure
                if token.text.hasSuffix(")") {
                    grouped.append(group)
                    open = nil
                } else {
                    open = group
                }
            } else if token.text.hasPrefix("("), !token.text.hasSuffix(")") {
                open = token
            } else {
                grouped.append(token)
            }
        }
        if let open { grouped.append(open) }
        return grouped
    }

    static func classify(_ line: [Run], bodyHasBold: Bool) -> LineKind {
        let tokens = tokens(of: line)
        guard let first = tokens.first else { return .lyrics }
        let allBold = line.allSatisfy(\.bold)
        let firstWord = first.text.uppercased().trimmingCharacters(in: CharacterSet(charactersIn: ":.[]"))
        // A bracketed label, "[Chorus 1]", is a label in any weight.
        let text = tokens.map(\.text).joined(separator: " ")
        if first.text.hasPrefix("["), text.hasSuffix("]"), !text.dropFirst().contains("["), sectionWords.contains(firstWord), tokens.count <= 4 {
            return .label(sectionTitle(text))
        }
        // "Turn" is a section word only on a line of its own; "Turn your eyes" is a lyric.
        if sectionWords.contains(firstWord), !["TURN", "END"].contains(firstWord) || tokens.count == 1, allBold || !bodyHasBold, tokens.count <= 8,
            !tokens.dropFirst().contains(where: { isChord($0.text) && $0.text.count > 1 })
        {
            return .label(sectionTitle(tokens.map(\.text).joined(separator: " ")))
        }
        let chordLike = tokens.allSatisfy { isChord($0.text) || isChordLineAnnotation($0.text) }
        let hasChord = tokens.contains { isChord($0.text) || isBarMark($0.text) || $0.text == "N.C." }
        if bodyHasBold ? allBold || chordLike && tokens.filter({ isChord($0.text) }).count >= 2 : (chordLike && hasChord) { return .chords(tokens) }
        return .lyrics
    }

    /// "VERSE 1" as "Verse 1", "PRE-CHORUS" as "Pre-Chorus"; "1A" and bracketed parts stay as printed.
    static func sectionTitle(_ raw: String) -> String {
        let raw = raw.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        return raw.split(separator: " ").map { word -> String in
            let s = String(word)
            if s.uppercased() == "TURN" { return "Turnaround" }
            if s.count <= 4, s.allSatisfy({ "IVX".contains($0) }) { return s }  // "Verse II" keeps its numeral
            return s.count >= 2 && s.allSatisfy({ $0.isLetter || $0 == "-" }) ? s.lowercased().capitalized : s
        }.joined(separator: " ")
    }

    /// Every character of a lyric line in left-to-right order, with a space wherever the sheet left a gap.
    static func mergedGlyphs(_ line: [Run]) -> [Glyph] {
        let size = line.first?.size ?? 9
        let glyphs = line.flatMap(\.glyphs).sorted { $0.minX < $1.minX }
        var out: [Glyph] = []
        for glyph in glyphs {
            if let last = out.last {
                if glyph.isWhitespace, last.isWhitespace { continue }
                // A Helvetica space is 0.28 of the size; letters inside a word sit closer than 0.1.
                if !glyph.isWhitespace, !last.isWhitespace, glyph.minX - last.maxX > size * 0.16 {
                    out.append(Glyph(text: " ", minX: last.maxX, maxX: glyph.minX))
                }
            } else if glyph.isWhitespace {
                continue
            }
            out.append(glyph)
        }
        while let last = out.last, last.isWhitespace { out.removeLast() }
        return out
    }

    // MARK: Chart building

    struct ChartBuilder {
        private(set) var sections: [ChartSectionModel] = []
        private var current = ChartSectionModel()
        private var pending: (tokens: [ChordToken], size: CGFloat, y: CGFloat)?
        private(set) var chordLines = 0
        private(set) var chordLinesOverLyrics = 0
        private(set) var chordsInsideWords = 0
        private(set) var guessedLigatures = 0
        /// Chords the chart keeps, counted in the order they are written; a dash or bar mark among a row's tokens is not one.
        private(set) var chordsKept = 0
        /// The places in that order of the chords the picture reader was unsure of.
        private(set) var unsureKept: Set<Int> = []

        mutating func label(_ label: String) {
            // "Intro > Verse > Chorus (2x)" is the sheet's roadmap, not a part of the song.
            if label.contains(">") { return }
            flush()
            close()
            current = ChartSectionModel(label: label)
        }

        mutating func chords(_ tokens: [ChordToken], size: CGFloat, y: CGFloat) {
            flush()
            chordLines += 1
            let isChord = { (token: ChordToken) in SongSelectPDF.isChord(token.text) || token.text == "N.C." }
            // A bar row writes only its chords; any other row keeps every token but its dashes.
            let isBarRow = tokens.contains(where: { SongSelectPDF.isBarMark($0.text) })
            let kept = isBarRow ? tokens.filter(isChord) : tokens.filter { !["-", "–", "—"].contains($0.text) }
            for token in kept {
                if token.isUnsure { unsureKept.insert(chordsKept) }
                chordsKept += 1
            }
            if isBarRow {
                // A bar row, "C / / / | Dsus / D / |", stands on its own line: its chords on their beats, never over the lyric below.
                let written = tokens.map { isChord($0) ? "[\($0.text)]" : $0.text }.joined(separator: " ")
                current.lines.append(ChartLineModel(written))
                return
            }
            // A dash among the chords, "Bm - A/C#", only says the chord is held.
            pending = (kept, size, y)
        }

        /// A short bracketed line between lyrics, "(Repeat)", is a note on the line above.
        mutating func note(_ text: String) {
            flush()
            if var last = current.lines.popLast() {
                last.note = last.note.map { $0 + ", " + text } ?? text
                current.lines.append(last)
            } else {
                current.lines.append(ChartLineModel(segments: [ChartSegmentModel(chord: nil, text: "(\(text))")]))
            }
        }

        /// A chord line belongs to the lyric line right under it; one further away stands on its own.
        mutating func lyrics(_ raw: [Glyph], size: CGFloat, y: CGFloat, monospaced: Bool = false) {
            guard !raw.isEmpty else { return }
            let glyphs = SongSelectPDF.namingLigatures(raw, size: size)
            guessedLigatures += raw.filter(\.isUnknownLigature).count
            if let pending, pending.y - y < size * 2.4 {
                let placed = SongSelectPDF.place(pending.tokens, over: glyphs, size: size, snapsToWords: monospaced)
                current.lines.append(ChartLineModel(segments: placed.segments))
                chordsInsideWords += placed.insideWords
                chordLinesOverLyrics += 1
                self.pending = nil
            } else {
                flush()
                current.lines.append(ChartLineModel(segments: [ChartSegmentModel(chord: nil, text: glyphs.map(\.text).joined())]))
            }
        }

        /// Chords with no lyric line under them keep their spacing as blanks.
        private mutating func flush() {
            guard let pending else { return }
            current.lines.append(ChartLineModel(segments: SongSelectPDF.chordOnlySegments(pending.tokens, size: pending.size)))
            self.pending = nil
        }

        private mutating func close() {
            // A label with nothing under it that names an earlier section, "Chorus 1 (2x)", plays that section again.
            if current.lines.isEmpty, let label = current.label {
                let base = ChartSectionModel.withoutCount(label)
                if sections.contains(where: { $0.label.map(ChartSectionModel.withoutCount) == base && !$0.lines.isEmpty }) {
                    current = ChartSectionModel(repeatOf: label)
                }
            }
            if !current.lines.isEmpty || current.label != nil || current.repeatOf != nil { sections.append(current) }
            current = ChartSectionModel()
        }

        mutating func finish() -> [ChartSectionModel] {
            flush()
            close()
            return sections
        }
    }

    /// Puts each chord before the first lyric character that starts at or after the chord's left edge (a little before it counts,
    /// the sheet rounds): the syllable drawn at the chord, or the next word when the chord sits in a gap. A chord past the last
    /// word trails the line. `insideWords` counts chords that landed inside a word the sheet did not break there.
    static func place(_ chords: [ChordToken], over glyphs: [Glyph], size: CGFloat, snapsToWords: Bool = false) -> (
        segments: [ChartSegmentModel], insideWords: Int
    ) {
        var inserts: [Int: [String]] = [:]
        var insideWords = 0
        let lastInk = glyphs.last { !$0.isWhitespace }
        // Chords printed left of where the words start (a typewriter sheet that indents its lyrics) keep their spacing as blanks in front.
        var lead: [ChordToken] = []
        var chords = chords
        if let firstInk = glyphs.first(where: { !$0.isWhitespace }) {
            while chords.count > 1, chords[0].x < firstInk.minX - size * 0.35, chords[1].x < firstInk.minX - size * 0.35 { lead.append(chords.removeFirst()) }
        }
        for chord in chords {
            var best = glyphs.count
            if let lastInk, chord.x <= lastInk.maxX - size * 0.2 {
                var bestDistance = CGFloat.infinity
                for (i, glyph) in glyphs.enumerated() where !glyph.isWhitespace && glyph.minX >= chord.x - size * 0.35 {
                    let distance = abs(glyph.minX - chord.x)
                    if distance < bestDistance {
                        bestDistance = distance
                        best = i
                    }
                }
                // A typewriter sheet sets its chords by character cells, so one a letter or two into a word means the word.
                if snapsToWords, best < glyphs.count {
                    var start = best
                    while start > 0, !glyphs[start - 1].isWhitespace, best - start < 3 { start -= 1 }
                    if start < best, best - start <= 2, start == 0 || glyphs[start - 1].isWhitespace { best = start }
                }
                if best > 0, best < glyphs.count, !glyphs[best - 1].isWhitespace, !glyphs[best].startsRun { insideWords += 1 }
            }
            inserts[best, default: []].append(chord.text)
        }
        var segments: [ChartSegmentModel] = []
        var chord: String?
        var text = ""
        func cut() {
            if chord != nil || !text.isEmpty { segments.append(ChartSegmentModel(chord: chord, text: text)) }
            text = ""
        }
        for i in 0...glyphs.count {
            if let here = inserts[i] {
                cut()
                for (n, name) in here.enumerated() {
                    chord = name
                    if n < here.count - 1 { segments.append(ChartSegmentModel(chord: name, text: "")) }
                }
            }
            if i < glyphs.count { text += glyphs[i].text }
        }
        cut()
        if !lead.isEmpty {
            let charWidth = max(1, size * 0.52)
            var front: [ChartSegmentModel] = []
            for (i, token) in lead.enumerated() {
                let next = i + 1 < lead.count ? lead[i + 1].x : chords[0].x
                front.append(
                    ChartSegmentModel(
                        chord: token.text, text: String(repeating: " ", count: max(1, Int(((next - token.x) / charWidth).rounded()) - token.text.count))))
            }
            segments = front + segments
        }
        return (segments, insideWords)
    }

    /// Names the letters of a glyph the PDF left unnamed: Helvetica's "ff", "fi" and "fl" ligatures. "ff" is the wide one
    /// (0.67 of the size against 0.59); "fi" and "fl" are told apart by the letter after them, which fails on "field".
    static func namingLigatures(_ glyphs: [Glyph], size: CGFloat) -> [Glyph] {
        var out = glyphs
        for (i, glyph) in glyphs.enumerated() where glyph.isUnknownLigature {
            if glyph.maxX - glyph.minX > size * 0.63 {
                out[i].text = "ff"
                continue
            }
            let next = glyphs[(i + 1)...].first { !$0.isWhitespace }?.text.lowercased().first
            out[i].text = next.map { "aeiouy".contains($0) } == true ? "fl" : "fi"
        }
        return out
    }

    static func chordOnlySegments(_ tokens: [ChordToken], size: CGFloat) -> [ChartSegmentModel] {
        var segments: [ChartSegmentModel] = []
        for (i, token) in tokens.enumerated() {
            var blanks = ""
            if i < tokens.count - 1 {
                let gapChars = Int(((tokens[i + 1].x - token.x) / max(1, size * 0.52)).rounded()) - token.text.count
                blanks = String(repeating: " ", count: max(1, gapChars))
            }
            segments.append(ChartSegmentModel(chord: token.text, text: blanks))
        }
        return segments
    }
}
