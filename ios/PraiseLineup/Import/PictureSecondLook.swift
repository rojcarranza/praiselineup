import ChordKit
import CoreGraphics
import Foundation

/// The marks the text reader could not name on the page, looked at again by themselves. The reader names words, not letters: a lone "A"
/// over a lyric comes back as nothing, and a handwritten "D/F#" as something else each time. The same mark written three times side by
/// side makes a word of it, and three readings of one mark can be held against each other.
extension PictureSheet {
    /// How many times a mark is written on its row.
    private static let copies = 3
    /// How many marks share one picture: the reader answers for a sheet of them about as fast as for one.
    private static let rowsPerSheet = 12

    /// How far apart the copies stand, in heights of the mark, one look for each. Three letters close together read as one word, "AAA";
    /// three chords need the space between words to come apart.
    private static let gaps: [CGFloat] = [0.6, 1.5]

    /// What each mark was read as in each look: the words the reader found on its row from left to right. `marks` are boxes in the page's
    /// pixels.
    private static func readings(of marks: [CGRect], in image: CGImage, ink: Ink) async throws -> [[[String]]] {
        var out = [[[String]]](repeating: gaps.map { _ in [] }, count: marks.count)
        let drawings = marks.map(ink.drawing)
        let sheets = gaps.indices.flatMap { look in
            stride(from: 0, to: marks.count, by: rowsPerSheet).map { (look: look, marks: $0..<min($0 + rowsPerSheet, marks.count)) }
        }
        let drawn = sheets.map { sheet(Array(drawings[$0.marks]), gap: gaps[$0.look], of: image) }
        for ((sheet, drawn), lines) in zip(zip(sheets, drawn), try await recognise(drawn.map { $0?.image })) {
            guard let drawn else { continue }
            for line in lines.sorted(by: { $0.minX < $1.minX }) {
                let middle = (line.minY + line.maxY) / 2
                guard let row = drawn.rows.firstIndex(where: { $0.contains(middle) }) else { continue }
                out[sheet.marks.lowerBound + row][sheet.look] += line.text.split(separator: " ").map(String.init)
            }
        }
        return out
    }

    /// The height every mark is drawn at, in pixels: the reader finds most in writing of one size.
    private static let drawnHeight: CGFloat = 60

    /// The marks one under the other on white, each three times on its row, and the rows' extents.
    private static func sheet(_ marks: [Ink.Drawing], gap: CGFloat, of image: CGImage) -> (image: CGImage, rows: [ClosedRange<CGFloat>])? {
        let height = drawnHeight
        let widths = marks.map { $0.size.width * height / $0.size.height + height * gap }
        guard
            let widest = widths.max(),
            let context = CGContext(
                data: nil, width: Int(widest * CGFloat(copies) + 2 * height), height: Int(height) * (2 * marks.count + 1), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        var rows: [ClosedRange<CGFloat>] = []
        for (number, mark) in marks.enumerated() {
            let top = height * CGFloat(2 * number + 1)
            let scale = height / mark.size.height
            for (from, to) in mark.pieces {
                guard let piece = image.cropping(to: from) else { continue }
                for copy in 0..<copies {
                    let x = height + CGFloat(copy) * widths[number] + to.minX * scale
                    let y = CGFloat(context.height) - top - to.maxY * scale
                    context.draw(piece, in: CGRect(x: x, y: y, width: to.width * scale, height: to.height * scale))
                }
            }
            rows.append((top - height / 2)...(top + height * 1.5))
        }
        return context.makeImage().map { ($0, rows) }
    }

    /// The chords every look that could read the mark read it as, or nil when none could or two looks differ.
    private static func agreed(looks: [[String]]) -> [String]? {
        let read = looks.compactMap(agreed)
        return read.allSatisfy { $0 == read[0] } ? read.first : nil
    }

    /// The chords one copy of a mark was read as, when the word it was cut from holds them too.
    private static func agreed(looks: [[String]], with word: String) -> [String]? {
        looks.joined().lazy.map(repairedToken).first { $0.allSatisfy(isRead) && word.contains($0.joined()) }
    }

    /// The chords, dashes and counts two or more copies of a mark were read as in one look, or nil.
    static func agreed(_ readings: [String]) -> [String]? {
        func twice(_ words: [String]) -> [String]? {
            let read = words.map { repairedToken($0).map { isCount($0) ? $0.lowercased() : $0 } }.filter { $0.allSatisfy(isRead) }
            return read.first { one in read.filter { $0 == one }.count >= 2 }
        }
        if readings.count <= copies, let read = twice(readings) { return read }
        // Copies come back joined or cut anywhere, "AAA" or "A AA" for three times "A": together they are three equal parts.
        let all = Array(readings.joined())
        guard all.count >= copies, all.count % copies == 0 else { return nil }
        let size = all.count / copies
        return twice(stride(from: 0, to: all.count, by: size).map { String(all[$0..<$0 + size]) })
    }

    /// What a mark can be: a whole chord, a dash or a count. "/G" is only the end of a chord whose letter was not read.
    private static func isRead(_ token: String) -> Bool { SongSelectPDF.isChord(token) && !token.hasPrefix("/") || token == "-" || isCount(token) }

    /// The unread marks that are chords, as lines of one word each.
    static func namedMarks(_ marks: [CGRect], in image: CGImage, ink: Ink) async throws -> [Line] {
        zip(marks, try await readings(of: marks, in: image, ink: ink)).compactMap { mark, readings in
            guard let chords = agreed(looks: readings) else { return nil }
            let line = Line(text: "", letters: [], minX: mark.minX, maxX: mark.maxX, minY: mark.minY, maxY: mark.maxY, confidence: 0.5)
            return Line(words(chords, over: mark), of: line)
        }
    }

    /// Words spread over one box by their lengths. `reread` says which were read again or repaired; without it all were.
    private static func words(_ words: [String], over box: CGRect, reread: [Bool]? = nil) -> [Word] {
        let step = box.width / CGFloat(words.reduce(0) { $0 + $1.count })
        var x = box.minX
        return zip(words, reread ?? words.map { _ in true }).map { word, reread in
            defer { x += step * CGFloat(word.count) }
            return Word(text: word, rect: CGRect(x: x, y: box.minY, width: step * CGFloat(word.count), height: box.height), reread: reread)
        }
    }

    // MARK: Misread words

    /// A word to look at again: the marks between its bar lines, and the bar lines.
    private enum Piece {
        case mark(CGRect)
        case bar(CGRect, String)
    }

    /// The page's lines with each word that stands on a row of chords and is no chord looked at again, and each that has a bar line or a
    /// raised figure its text says nothing of. A word is changed only when the new readings agree on chords; words of the song are left alone,
    /// and so is a word the new readings say the same of, which is surer than before and not marked for it.
    static func lookedAgain(_ lines: [Line], in image: CGImage, ink: Ink) async throws -> [Line] {
        var doubts: [(line: Int, word: Int, pieces: [Piece])] = []
        for (number, line) in lines.enumerated() where !isWords(line) {
            // The small letters of a section's name before the chords would make the bar lines' neighbours look low.
            let played = line.words.dropFirst(isPlayedSection(line.words.first?.text ?? "") ? 1 : 0)
            let bars = ink.bars(on: played.reduce(CGRect.null) { $0.union($1.rect) })
            for (index, word) in line.words.enumerated() {
                let pieces = pieces(of: word.rect.insetBy(dx: -4, dy: -4).integral, bars: word.text.count >= 3 ? bars : [], ink: ink)
                let isSplit = pieces.count > 1 && !SongSelectPDF.isBarMark(word.text)
                if isSplit || isDoubtful(word.text) || isPlainChord(word.text) && ink.drawing(of: word.rect).hasRaised {
                    doubts.append((number, index, pieces))
                }
            }
        }
        let marks = doubts.flatMap(\.pieces).compactMap { if case .mark(let box) = $0 { box } else { nil } }
        var read = try await readings(of: marks, in: image, ink: ink)[...]
        var changed: [Int: [Int: [Word]]] = [:]
        for (number, index, pieces) in doubts {
            var own = texts(of: lines[number].words[index].text, between: pieces)[...]
            let texts = pieces.map { piece -> [Word]? in
                switch piece {
                case .bar(let box, let text): return [Word(text: text, rect: box)]
                case .mark(let box):
                    let said = read.removeFirst()
                    // A dash that runs into a bar line joins nothing.
                    guard pieces.count > 1 else { return agreed(looks: said).map { words($0, over: box) } }
                    if let own = own.popFirst() { return words(own.pieces, over: box, reread: areRepaired(own.pieces, from: own.text)) }
                    let trimmed = said.map { $0.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-")) } }
                    return (agreed(looks: trimmed) ?? agreed(looks: trimmed, with: lines[number].words[index].text)).map { words($0, over: box) }
                }
            }
            let read = texts.compactMap { $0 }
            if read.count == texts.count, read.joined().map(\.text) != [lines[number].words[index].text] {
                changed[number, default: [:]][index] = Array(read.joined())
            }
        }
        return lines.enumerated().map { number, line in
            guard let changed = changed[number] else { return line }
            return Line(line.words.enumerated().flatMap { changed[$0] ?? [$1] }, of: line)
        }
    }

    /// The marks between the bar lines that cross a word, and those bar lines, two side by side as one double bar.
    private static func pieces(of word: CGRect, bars: [ClosedRange<CGFloat>], ink: Ink) -> [Piece] {
        var pieces: [Piece] = []
        var left = word.minX
        func mark(to right: CGFloat) {
            let box = CGRect(x: left, y: word.minY, width: right - left, height: word.height).integral
            if right > left, ink.parts(in: box).contains(where: { $0.height > word.height * 0.3 && $0.width > word.height * 0.15 }) {
                pieces.append(.mark(box))
            }
        }
        for bar in bars where bar.lowerBound > word.minX && bar.upperBound < word.maxX {
            mark(to: bar.lowerBound)
            let box = CGRect(x: bar.lowerBound, y: word.minY, width: max(1, bar.upperBound - bar.lowerBound), height: word.height)
            if case .bar(let first, "|") = pieces.last { pieces[pieces.count - 1] = .bar(first.union(box), "||") } else { pieces.append(.bar(box, "|")) }
            left = bar.upperBound
        }
        guard left > word.minX else { return [.mark(word)] }
        mark(to: word.maxX)
        return pieces
    }

    /// The text of a word at each of its marks and the chords it stands for, when the text names every bar line by a letter it looks like:
    /// "D", "C-G" and "2X" of "DIC-GH2X", where the H is a double bar. Empty when it does not.
    private static func texts(of word: String, between pieces: [Piece]) -> [(text: String, pieces: [String])] {
        let marks = pieces.filter { if case .mark = $0 { true } else { false } }.count
        let hasDouble = pieces.contains { if case .bar(_, "||") = $0 { true } else { false } }
        let texts = word.split(whereSeparator: { (hasDouble ? "|Il1f!H" : "|Il1f!").contains($0) }).map(String.init).map { text in
            (text: text, pieces: repairedToken(text).map { isCount($0) ? $0.lowercased() : $0 })
        }
        guard texts.count == marks, texts.flatMap(\.pieces).allSatisfy(isRead) else { return [] }
        return texts
    }

    /// Whether a line is words of the song or a section's name, not a row of chords: it holds a word of four small letters or more.
    static func isWords(_ line: Line) -> Bool {
        if ChordsAboveWords.isLabel(line.text) || isFooterLine(line.text) { return true }
        let words = line.words.map(\.text)
        return words.dropFirst(isPlayedSection(words.first ?? "") ? 1 : 0).contains { matches($0, #"[a-z]{4}|[a-z]{2}[,.!?;]$"#) }
    }

    private static func isDoubtful(_ word: String) -> Bool {
        guard !matches(word, #"^[-|/:%]+$"#), !isCount(word), !matches(word, #"^\d+$|^\d*(?i:s[eo])[a-zA-Z]{0,2}\.?$"#) else { return false }
        let read = repairedToken(word)
        // Letters that are chords only when cut apart, "ACF", can be one chord misread.
        let isCut = read.count > 1 && read.allSatisfy(SongSelectPDF.isChord)
        return isCut || !read.allSatisfy { SongSelectPDF.isChord($0) || $0 == "-" || SongSelectPDF.isBarMark($0) }
    }

    /// A chord with nothing in its name that is ever written raised.
    private static func isPlainChord(_ word: String) -> Bool { SongSelectPDF.isChord(word) && !matches(word, #"[0-9#b]|sus"#) }
}

extension PictureSheet.Line {
    /// `line` with these words in place of its own, their letters spread evenly over them.
    init(_ words: [PictureSheet.Word], of line: Self) {
        self = line
        self.words = words
        text = words.map(\.text).joined(separator: " ")
        minX = words.map(\.rect.minX).min() ?? line.minX
        maxX = words.map(\.rect.maxX).max() ?? line.maxX
        letters = []
        for word in words {
            if !letters.isEmpty { letters.append(.init(char: " ", minX: -1, maxX: -1)) }
            let step = word.rect.width / CGFloat(word.text.count)
            letters += word.text.enumerated().map {
                .init(char: $1, minX: word.rect.minX + step * CGFloat($0), maxX: word.rect.minX + step * CGFloat($0 + 1), reread: word.reread)
            }
        }
    }
}
