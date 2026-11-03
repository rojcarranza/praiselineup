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
    var tempo: Int?
    var time: String?
    /// The copyright line or lines under the song.
    var copyright: [String] = []
    var ccliNumber: String?
    /// The church's licence number, as "CCLI Licence 123456".
    var licence: String?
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

    var chordCount: Int { sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } } }
    var isComplete: Bool { problems.isEmpty }
    /// True when the sheet has SongSelect's header line and footer.
    var isSongSelectLayout: Bool { writtenKey != nil && ccliNumber != nil }
}

/// Reads SongSelect chord-sheet PDFs. The text layer places each chord as its own run above the lyric syllable it belongs to,
/// so the reader groups runs into lines by their position, tells chords, labels and lyrics apart, and puts each chord over the
/// syllable whose left edge it shares. Pages may hold two columns; the SongSelect footer ends the song.
enum SongSelectPDF {
    static let fileExtensions: Set<String> = ["pdf"]

    static func read(url: URL) -> SongSelectReading {
        var reading = SongSelectReading(fileName: url.lastPathComponent)
        guard let document = PDFDocument(url: url) else {
            reading.problems.append("Not a PDF the app can open")
            return reading
        }
        reading.pageCount = document.pageCount
        var builder = ChartBuilder()
        var footer = FooterState()
        for index in 0..<document.pageCount where !footer.closed {
            guard let page = document.page(at: index) else { continue }
            readPage(runs: runs(on: page), bounds: page.bounds(for: .mediaBox), pageIndex: index, into: &reading, builder: &builder, footer: &footer)
        }
        reading.sections = builder.finish()
        reading.chordLines = builder.chordLines
        reading.chordLinesOverLyrics = builder.chordLinesOverLyrics
        reading.chordsInsideWords = builder.chordsInsideWords
        reading.guessedLigatures = builder.guessedLigatures
        if reading.title == nil { reading.problems.append("No title") }
        if reading.writtenKey == nil { reading.problems.append("No key line (Key - …)") }
        // The CCLI number and the copyright line are not required: a sheet from anywhere else has neither, and SongSelect's own always have both.
        if reading.sections.isEmpty { reading.problems.append("No chart text; the pages may be pictures") }
        else if reading.chordCount == 0 { reading.problems.append("No chords found") }
        return reading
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
        /// Set by the picture reader for text it is not sure of; a PDF's own text is never unsure.
        var isUnsure = false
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
                      let one = page.selection(for: NSRange(location: location, length: 1)), let s = one.string, !s.isEmpty else { continue }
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
               let font = attributed.attribute(.font, at: 0, effectiveRange: nil) as? PlatformFont {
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
        var started = false
        var closed = false
    }

    static let keyPattern = try! NSRegularExpression(pattern: #"Key\s*[-:–]\s*([A-G](?:#|b|♯|♭)?m?)\b"#)
    static let tempoPattern = try! NSRegularExpression(pattern: #"Tempo\s*[-:–]\s*(\d+)"#)
    static let timePattern = try! NSRegularExpression(pattern: #"Time\s*[-:–]\s*(\d+/\d+)"#)
    static let ccliPattern = try! NSRegularExpression(pattern: #"CCLI[ -](?:Song|Lied)\s*(?:#|No\.?|Nr\.?)\s*(\d+)"#)
    static let licencePattern = try! NSRegularExpression(pattern: #"CCLI[ -](?:Licen[cs]e|Licentie)\s*(?:#|No\.?|Nr\.?)?\s*(\d+)"#)

    private static func capture(_ pattern: NSRegularExpression, in text: String) -> String? {
        guard let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func isTermsLine(_ text: String) -> Bool {
        text.contains("SongSelect") && (text.contains("Terms of Use") || text.contains("gebruiksvoorwaarden")) || text.contains("www.ccli.com")
    }

    private static func readPage(runs: [Run], bounds: CGRect, pageIndex: Int, into reading: inout SongSelectReading,
                                 builder: inout ChartBuilder, footer: inout FooterState) {
        let lines = visualLines(runs)
        let titleSize = pageIndex == 0 ? (runs.map(\.size).max() ?? 0) : 0
        var inHeader = pageIndex == 0
        var titleFamily = ""
        var body: [[Run]] = []
        for line in lines {
            let text = joined(line)
            if let key = capture(keyPattern, in: text), text.range(of: "Key", options: .anchored) != nil || text.contains("Key -") || text.contains("Key:") {
                reading.writtenKey = key
                if let tempo = capture(tempoPattern, in: text).flatMap(Int.init) { reading.tempo = tempo }
                if let time = capture(timePattern, in: text) { reading.time = time }
                inHeader = false
                continue
            }
            if let number = capture(ccliPattern, in: text) {
                reading.ccliNumber = number
                reading.footerLanguage = text.contains("Lied") ? "nl" : "en"
                footer.started = true
                continue
            }
            if text.hasPrefix("©") || text.hasPrefix("(c) ") || text.lowercased().hasPrefix("copyright ") {
                reading.copyright.append(text)
                footer.started = true
                continue
            }
            if isTermsLine(text) { footer.started = true; footer.closed = true; continue }
            if let licence = capture(licencePattern, in: text) {
                reading.licence = "CCLI Licence \(licence)"
                footer.started = true
                footer.closed = true
                continue
            }
            if footer.started {
                // A wrapped copyright line continues the footer; anything larger is another document appended after the song.
                if !footer.closed, let size = line.first?.size, size <= (reading.copyright.isEmpty ? 0 : 8), !reading.copyright.isEmpty {
                    reading.copyright[reading.copyright.count - 1] += " " + text
                    continue
                }
                footer.closed = true
                break
            }
            if pageIndex > 0, let first = line.first, first.minY > bounds.height - 60,
               text.range(of: #" - \d+$"#, options: .regularExpression) != nil || text.range(of: #"^Page \d+$"#, options: .regularExpression) != nil
               || text == reading.title { continue } // the page header: "Title - 2", or "Page 2" and the title again
            if inHeader {
                let family = line.first?.fontName.split(separator: "-").first.map(String.init) ?? ""
                if reading.title == nil, let first = line.first, first.size >= titleSize - 0.5 {
                    reading.title = text
                    titleFamily = family
                    continue
                }
                if reading.title != nil, family == titleFamily, classify(line, bodyHasBold: false) == .lyrics {
                    if text.hasPrefix("(") { continue } // "(based on the recording by …)"
                    if reading.writers.isEmpty {
                        reading.writers = text.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    }
                    continue // a second writers line or a subtitle
                }
                inHeader = false
            }
            body.append(line)
        }
        guard !body.isEmpty else { return }
        let bodyRuns = body.flatMap { $0 }
        let bodyHasBold = bodyRuns.contains(where: \.bold)
        let boundary = columnBoundary(bodyRuns, pageWidth: bounds.width)
        var columns: [[[Run]]] = boundary == nil ? [body] : [[], []]
        if let boundary {
            for line in body {
                let left = line.filter { $0.minX < boundary }
                let right = line.filter { $0.minX >= boundary }
                if !left.isEmpty { columns[0].append(left) }
                if !right.isEmpty { columns[1].append(right) }
            }
        }
        for column in columns {
            for line in column {
                switch classify(line, bodyHasBold: bodyHasBold) {
                case .label(let label): builder.label(label)
                case .chords(let tokens): builder.chords(tokens, size: line.first?.size ?? 9, y: line.first?.minY ?? 0)
                case .lyrics: builder.lyrics(mergedGlyphs(line), size: line.first?.size ?? 9, y: line.first?.minY ?? 0)
                }
            }
        }
    }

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
            let crossed = runs.contains { $0.minX < cluster.x - 3 && $0.maxX > cluster.x + 3 }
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

    struct ChordToken: Equatable { var text: String; var x: CGFloat }

    static let sectionWords: Set<String> = [
        "VERSE", "CHORUS", "BRIDGE", "INTRO", "ENDING", "OUTRO", "INSTRUMENTAL", "PRE-CHORUS", "PRECHORUS", "POST-CHORUS", "TAG",
        "TURNAROUND", "INTERLUDE", "VAMP", "MISC", "REFRAIN", "CODA", "COUPLET", "REFREIN", "BRUG", "TUSSENSPEL", "EINDE", "SOLO", "BREAK",
    ]
    static let chordPattern = try! NSRegularExpression(
        pattern: #"^\(?[A-G](?:#|b|♯|♭)?(?:maj|min|dim|aug|sus|add|no|[mM0-9#b+\-°ø()])*(?:/[A-G](?:#|b|♯|♭)?\d*)?\)?\*{0,2}$"#)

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
            var current = ""
            var x: CGFloat = run.minX
            for glyph in run.glyphs {
                if glyph.isWhitespace {
                    if !current.isEmpty { tokens.append(ChordToken(text: current, x: x)); current = "" }
                } else {
                    if current.isEmpty { x = glyph.minX }
                    current += glyph.text
                }
            }
            if !current.isEmpty { tokens.append(ChordToken(text: current, x: x)) }
        }
        var grouped: [ChordToken] = []
        var open: ChordToken?
        for token in tokens {
            if var group = open {
                group.text += " " + token.text
                if token.text.hasSuffix(")") { grouped.append(group); open = nil } else { open = group }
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
        let firstWord = first.text.uppercased().trimmingCharacters(in: CharacterSet(charactersIn: ":."))
        if sectionWords.contains(firstWord), allBold || !bodyHasBold, tokens.count <= 8,
           !tokens.dropFirst().contains(where: { isChord($0.text) && $0.text.count > 1 }) {
            return .label(sectionTitle(tokens.map(\.text).joined(separator: " ")))
        }
        let chordLike = tokens.allSatisfy { isChord($0.text) || isChordLineAnnotation($0.text) }
        let hasChord = tokens.contains { isChord($0.text) }
        if bodyHasBold ? allBold : (chordLike && hasChord) { return .chords(tokens) }
        return .lyrics
    }

    /// "VERSE 1" as "Verse 1", "PRE-CHORUS" as "Pre-Chorus"; "1A" and bracketed parts stay as printed.
    static func sectionTitle(_ raw: String) -> String {
        raw.split(separator: " ").map { word -> String in
            let s = String(word)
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

        mutating func label(_ label: String) {
            flush()
            close()
            current = ChartSectionModel(label: label)
        }

        mutating func chords(_ tokens: [ChordToken], size: CGFloat, y: CGFloat) {
            flush()
            pending = (tokens, size, y)
            chordLines += 1
        }

        /// A chord line belongs to the lyric line right under it; one further away stands on its own.
        mutating func lyrics(_ raw: [Glyph], size: CGFloat, y: CGFloat) {
            guard !raw.isEmpty else { return }
            let glyphs = SongSelectPDF.namingLigatures(raw, size: size)
            guessedLigatures += raw.filter(\.isUnknownLigature).count
            if let pending, pending.y - y < size * 2.4 {
                let placed = SongSelectPDF.place(pending.tokens, over: glyphs, size: size)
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
            if !current.lines.isEmpty || current.label != nil { sections.append(current) }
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
    static func place(_ chords: [ChordToken], over glyphs: [Glyph], size: CGFloat) -> (segments: [ChartSegmentModel], insideWords: Int) {
        var inserts: [Int: [String]] = [:]
        var insideWords = 0
        let lastInk = glyphs.last { !$0.isWhitespace }
        for chord in chords {
            var best = glyphs.count
            if let lastInk, chord.x <= lastInk.maxX - size * 0.2 {
                var bestDistance = CGFloat.infinity
                for (i, glyph) in glyphs.enumerated() where !glyph.isWhitespace && glyph.minX >= chord.x - size * 0.35 {
                    let distance = abs(glyph.minX - chord.x)
                    if distance < bestDistance { bestDistance = distance; best = i }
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
        return (segments, insideWords)
    }

    /// Names the letters of a glyph the PDF left unnamed: Helvetica's "ff", "fi" and "fl" ligatures. "ff" is the wide one
    /// (0.67 of the size against 0.59); "fi" and "fl" are told apart by the letter after them, which fails on "field".
    static func namingLigatures(_ glyphs: [Glyph], size: CGFloat) -> [Glyph] {
        var out = glyphs
        for (i, glyph) in glyphs.enumerated() where glyph.isUnknownLigature {
            if glyph.maxX - glyph.minX > size * 0.63 { out[i].text = "ff"; continue }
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
