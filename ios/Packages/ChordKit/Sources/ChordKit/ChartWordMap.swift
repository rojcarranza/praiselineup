import Foundation

/// Where each word of a song's chart is after somebody changed the chart. Ink and a person's own chords are kept by the place of their word on
/// the chart they were put on, and the place on the chart as it is now is read from the two texts alone, so every phone finds the same one in
/// whatever order it hears of the chart and of what was put on it.
///
/// Lines find each other by all their words in order first; next by the words they share, wherever they stand, so a line that was moved,
/// changed, cut in two or joined to another is followed word by word; last, a line written over whole keeps its place. In a row of bars each
/// bar counts as a word, as it does for its ink. A section the chart folds away as a repeat shows its ink on the section it repeats; a
/// person's own chords are put on the song's sections before any is folded away.
public struct ChartWordMap: Sendable {
    private struct Place: Sendable {
        var anchor: InkAnchor
        /// nil where a line of words is now a row of bars, or the other way round: ink keeps its size there by the piece alone.
        var word: Int?
    }

    private struct Line: Sendable {
        var words: [InkSegmentWord: Place] = [:]
        var segments: [Int: InkAnchor] = [:]
        /// The pieces that still start with the word they did.
        var ownPieces: Set<Int> = []
        /// By the character each word of the line starts at; none for a row of bars.
        var written: [Int: Word] = [:]
    }

    /// A word of the chart as it is now, by the first piece of its line and the character it starts at.
    public struct Word: Hashable, Sendable {
        public var line: InkAnchor
        public var offset: Int
        /// Whether it is the word asked about, whatever its capitals and punctuation, and not the one written instead of it.
        public var isSame: Bool
    }

    /// The old chart's lines that are somewhere in the new one, by their first piece.
    private var lines: [InkAnchor: Line] = [:]
    /// The section of the new chart that each of its sections is shown as.
    private var shown: [Int] = []
    /// The first piece of the section each old section is now, and whether it is a row of bars.
    private var starts: [Int: (anchor: InkAnchor, isBars: Bool)] = [:]
    /// The old chart's rows of bars, by their first piece.
    private var bars: Set<InkAnchor> = []

    /// Where a piece, or a word or bar of it, is now; nil when its line is gone. A word gone from a line that stayed is where the line now has others.
    public func place(of anchor: InkAnchor, word: Int?) -> (anchor: InkAnchor, word: Int?)? {
        guard let line = lines[anchor.segment(0)] else { return nil }
        func folded(_ place: InkAnchor) -> InkAnchor { InkAnchor(section: shown[place.section], line: place.line, segment: place.segment) }
        if let word, let to = line.words[InkSegmentWord(segment: anchor.segment, word: word)] { return (folded(to.anchor), to.word) }
        return (line.segments[anchor.segment] ?? line.segments[0]).map { (folded($0), word) }
    }

    /// Where the piece a chord is written on is now among the song's own sections, none of them folded away; nil when its line is gone. A chord
    /// taken away is where its words now are, so two can be at one piece: `isOwn` is whether that one still starts with the word this one did.
    /// A row of bars is followed whole, so a chord in it keeps its number there.
    public func piece(of anchor: InkAnchor) -> (anchor: InkAnchor, isOwn: Bool)? {
        guard let line = lines[anchor.segment(0)], let to = line.segments[anchor.segment] ?? line.segments[0]?.segment(anchor.segment) else { return nil }
        return (to, line.ownPieces.contains(anchor.segment))
    }

    /// The word of a line that starts at `offset` in its words, among the song's own sections, none of them folded away; nil when the word is
    /// gone and no other was written instead of it. Words written over keep their order among those written between the same two words.
    public func word(at offset: Int, of line: InkAnchor) -> Word? { lines[line.segment(0)]?.written[offset] }

    /// Where the section a piece is in starts now, for ink whose line is gone; nil when the section is gone too.
    public func start(of anchor: InkAnchor, word: Int?) -> (anchor: InkAnchor, word: Int?)? {
        starts[anchor.section].map { ($0.anchor, word != nil && $0.isBars == bars.contains(anchor.segment(0)) ? 0 : nil) }
    }

    /// `beatsPerBar` cuts a row of bars that has no bar lines, as it does where the chart is drawn.
    public init(from old: [ChartSectionModel], to new: [ChartSectionModel], beatsPerBar: Int) {
        let (before, after) = (Self.rows(old, beatsPerBar), Self.rows(new, beatsPerBar))
        let shown = zip(new, new.collapsingRepeats).enumerated().map { index, section in
            guard section.0.repeatOf == nil, section.1.repeatOf != nil else { return index }
            return new.firstIndex { $0.label == section.0.label && $0.repeatOf == nil && !$0.lines.isEmpty } ?? index
        }
        self.shown = shown
        var pairs = RowPairs(before, after)
        pairs.findWholeLines()
        pairs.findSharedWords()
        let sections = Self.sections(old, in: new, before, after, pairs)
        pairs.findWrittenOver(in: sections)

        bars = Set(before.filter(\.isBars).map(\.start))
        starts = sections.compactMapValues { now in
            after.first { $0.start == InkAnchor(section: shown[now], line: 0, segment: 0) }.map { ($0.start, $0.isBars) }
        }
        let taken = pairs.taken
        for (row, moves) in zip(before, pairs.moves) where !moves.isEmpty {
            let found = moves.map { Found(row: after[$0.row], shared: $0.shared, taken: taken[$0.row] ?? []) }
            lines[row.start] = row.isBars || found[0].row.isBars ? Self.bars(of: row, in: found) : Self.words(of: row, in: found)
        }
    }

    /// A line an old one is in now, with the words they share; nil where all of both is compared.
    private struct Found {
        var row: ChartRow
        var shared: [(old: Int, new: Int)]?
        /// Which of the line's words and spaces some old line has.
        var taken: Set<Int>
        var at: InkAnchor { row.start }

        func has(_ token: Int?) -> Bool { shared?.contains { $0.old == token } ?? true }
    }

    private static func words(of row: ChartRow, in found: [Found]) -> Line {
        let maps = found.map { to in
            (words: to.row.model.wordMap(from: row.model, sharing: to.shared), segments: to.row.model.segmentMap(from: row.model, sharing: to.shared))
        }
        var line = Line(written: written(row, in: found))
        for piece in row.model.placedWords {
            let token = row.token(of: piece)
            let i = found.firstIndex { $0.has(token) } ?? 0
            if piece.place.word == 0 {
                let to = InkSegmentWord(segment: maps[i].segments[piece.place.segment] ?? 0, word: 0)
                line.segments[piece.place.segment] = found[i].at.segment(to.segment)
                if let word = token.flatMap({ line.written[row.tokens[$0].range.lowerBound] }), word.isSame, word.line == found[i].at,
                    let first = found[i].row.model.placedWords.first(where: { $0.place == to }).flatMap(found[i].row.token),
                    found[i].row.tokens[first].range.lowerBound == word.offset
                {
                    line.ownPieces.insert(piece.place.segment)
                }
            }
            if let word = maps[i].words[piece.place] { line.words[piece.place] = Place(anchor: found[i].at.segment(word.segment), word: word.word) }
        }
        return line
    }

    /// Each word of a line by the character it starts at: first where it is itself, also out of its order, and else the word written instead of it.
    private static func written(_ row: ChartRow, in found: [Found]) -> [Int: Word] {
        let words = row.tokens.indices.filter { row.tokens[$0].word != nil }
        // By each line found, its words that the old line has, and those that no old line has.
        let shared = found.map { to in
            (to.shared ?? wordsInOrder(row.tokens.map(\.word), to.row.tokens.map(\.word))).filter { row.tokens[$0.old].word != nil }
        }
        var free = zip(found, shared).map { to, shared in
            to.row.tokens.indices.filter { new in to.row.tokens[new].word != nil && !to.taken.contains(new) && !shared.contains { $0.new == new } }
        }
        var now: [Int: (line: Int, word: Int, isSame: Bool)] = [:]
        for (line, pairs) in shared.enumerated() { for pair in pairs { now[pair.old] = (line, pair.new, true) } }
        for word in words where now[word] == nil {
            for line in found.indices where now[word] == nil {
                guard let same = free[line].firstIndex(where: { found[line].row.tokens[$0].word == row.tokens[word].word }) else { continue }
                now[word] = (line, free[line].remove(at: same), true)
            }
        }
        let gone = words.filter { now[$0] == nil }
        for word in gone {
            for (line, pairs) in shared.enumerated() where now[word] == nil {
                let (before, after) = (pairs.last { $0.old < word }, pairs.first { $0.old > word })
                let instead = free[line].filter { $0 > before?.new ?? -1 && $0 < after?.new ?? .max }
                let place = gone.count { $0 > before?.old ?? -1 && $0 < word }
                if !instead.isEmpty { now[word] = (line, instead[min(place, instead.count - 1)], false) }
            }
        }
        return Dictionary(
            uniqueKeysWithValues: now.map { old, new in
                let to = found[new.line]
                return (row.tokens[old].range.lowerBound, Word(line: to.at, offset: to.row.tokens[new.word].range.lowerBound, isSame: new.isSame))
            })
    }

    /// A row of bars is one piece, and its ink says which bar.
    private static func bars(of row: ChartRow, in found: [Found]) -> Line {
        var line = Line(segments: [0: found[0].at])
        guard row.isBars, found[0].row.isBars else {
            let places = row.isBars ? row.tokens.indices.map { InkSegmentWord(segment: 0, word: $0) } : row.model.placedWords.map(\.place)
            for place in places { line.words[place] = Place(anchor: found[0].at, word: nil) }
            return line
        }
        let writtenOver = writtenOver(row.words[...], by: found[0].row.words[...])
        for bar in row.tokens.indices {
            let to = found.first { $0.has(bar) } ?? found[0]
            let now = to.shared?.first { $0.old == bar }?.new ?? min(writtenOver[bar], found[0].row.tokens.count - 1)
            line.words[InkSegmentWord(segment: 0, word: bar)] = Place(anchor: to.at, word: now)
        }
        return line
    }

    /// The section each old section is now: the one that has most of its lines, or with none of them left the one of its name, the second
    /// "Verse" being the second.
    private static func sections(
        _ old: [ChartSectionModel], in new: [ChartSectionModel], _ before: [ChartRow], _ after: [ChartRow], _ pairs: RowPairs
    ) -> [Int: Int] {
        var lines: [Int: [Int: Int]] = [:]
        for (row, moves) in zip(before, pairs.moves) {
            if let move = moves.first { lines[row.section, default: [:]][after[move.row].section, default: 0] += 1 }
        }
        var sections = lines.compactMapValues { $0.min { ($1.value, $0.key) < ($0.value, $1.key) }?.key }
        func named(_ label: String?, in chart: [ChartSectionModel]) -> [Int] { chart.indices.filter { chart[$0].label == label && chart[$0].repeatOf == nil } }
        for section in old.indices where sections[section] == nil {
            guard let place = named(old[section].label, in: old).firstIndex(of: section) else { continue }
            let same = named(old[section].label, in: new)
            if same.indices.contains(place), !sections.values.contains(same[place]) { sections[section] = same[place] }
        }
        return sections
    }

    private static func rows(_ sections: [ChartSectionModel], _ beatsPerBar: Int) -> [ChartRow] {
        sections.enumerated().flatMap { s, section in
            section.lines.enumerated().map { l, line in
                let bars = BarRow(line, beatsPerBar: beatsPerBar)
                return ChartRow(section: s, line: l, label: section.label ?? "", model: line, isBars: bars != nil, tokens: bars?.tokens ?? line.tokens)
            }
        }
    }
}

/// One line of a chart as two charts are compared.
private struct ChartRow {
    var section: Int, line: Int
    var label: String
    var model: ChartLineModel
    /// Whether the chart shows the line as bars, which are its words then.
    var isBars: Bool
    var tokens: [ChartLineToken]
    var words: [String] { tokens.compactMap(\.word) }
    /// What the whole line is known by: its words, or the chords of a line that has none.
    var text: [String] { words.isEmpty ? model.segments.compactMap(\.chord) : words }
    var start: InkAnchor { InkAnchor(section: section, line: line, segment: 0) }

    /// The word a piece of the line starts with; nil past the line's last letter.
    func token(of piece: (place: InkSegmentWord, start: Int, text: String)) -> Int? {
        let letter = piece.start + piece.text.prefix { $0.isWhitespace }.count
        return tokens.firstIndex { $0.range.contains(letter) }
    }
}

/// The lines of the old chart with the lines of the new one that have their words.
private struct RowPairs {
    /// A line of the new chart, and which of the old line's words and spaces it has; nil where all of both lines is compared.
    struct Move {
        var row: Int
        var shared: [(old: Int, new: Int)]?
    }

    let before: [ChartRow], after: [ChartRow]
    /// For each old line, where its words are, the line most like it first.
    private(set) var moves: [[Move]]
    /// The lines of each chart no other line has been found for.
    private var left: [Int], free: [Int]

    init(_ before: [ChartRow], _ after: [ChartRow]) {
        (self.before, self.after) = (before, after)
        moves = before.map { _ in [] }
        (left, free) = (Array(before.indices), Array(after.indices))
    }

    /// The words and spaces of each line of the new chart that some old line has, where the two were not compared whole.
    var taken: [Int: Set<Int>] {
        moves.joined().reduce(into: [:]) { taken, move in taken[move.row, default: []].formUnion((move.shared ?? []).map(\.new)) }
    }

    /// A line that has all its words, in its own section before any other, so each of several equal lines finds its own.
    mutating func findWholeLines() {
        func named(_ row: ChartRow) -> [String] { [row.label] + row.text }
        for key in [named, \.text] as [(ChartRow) -> [String]] {
            let found = inOrder(left.map { key(before[$0]) }, free.map { key(after[$0]) })
            for (old, new) in found { moves[left[old]] = [Move(row: free[new])] }
            let (old, new) = (Set(found.map(\.old)), Set(found.map(\.new)))
            left = left.indices.filter { !old.contains($0) }.map { left[$0] }
            free = free.indices.filter { !new.contains($0) }.map { free[$0] }
        }
    }

    /// Lines that share half the words of the shorter one, the most alike first. A word is found once, so a line that is gone takes no place
    /// by words that belong to a line much like it.
    mutating func findSharedWords() {
        guard left.count * free.count <= 250_000 else { return }
        // Where each line would be, had nothing changed since the last line before it that is whole.
        var ahead = 0
        let expected = moves.enumerated().map { old, found in
            if let now = found.first?.row { ahead = now - old }
            return old + ahead
        }
        var likely: [(likeness: Double, elsewhere: Int, away: Int, old: Int, new: Int)] = []
        for old in left {
            let words = Set(before[old].words)
            for new in free where 2 * after[new].words.count(where: words.contains) >= min(before[old].words.count, after[new].words.count) {
                let shared = shared(old, new, apartFrom: [], [])
                guard !shared.isEmpty else { continue }
                let likeness = 2 * Double(count(shared, in: old)) / Double(before[old].words.count + after[new].words.count)
                likely.append((likeness, before[old].label == after[new].label ? 0 : 1, abs(new - expected[old]), old, new))
            }
        }
        var found: [Int: Set<Int>] = [:]
        var taken: [Int: Set<Int>] = [:]
        for pair in likely.sorted(by: { ($1.likeness, $0.elsewhere, $0.away, $0.old, $0.new) < ($0.likeness, $1.elsewhere, $1.away, $1.old, $1.new) }) {
            let shared = shared(pair.old, pair.new, apartFrom: found[pair.old] ?? [], taken[pair.new] ?? [])
            guard !shared.isEmpty else { continue }
            moves[pair.old].append(Move(row: pair.new, shared: shared))
            found[pair.old, default: []].formUnion(shared.map(\.old))
            taken[pair.new, default: []].formUnion(shared.map(\.new))
        }
        left.removeAll { found[$0] != nil }
        free.removeAll { taken[$0] != nil }
    }

    /// A line with few or none of its words left, written over where it stood: between the same lines there are as many new ones.
    mutating func findWrittenOver(in sections: [Int: Int]) {
        // The lines still open, by the line before them in their section that is found, or else by their section.
        func gaps(_ open: [Int], _ chart: [ChartRow], section: (Int) -> Int?, line: (Int) -> Int?) -> [[Int]: [Int]] {
            let open = Set(open)
            var gaps: [[Int]: [Int]] = [:]
            var gap: [Int]?
            for row in chart.indices {
                if chart[row].line == 0 { gap = section(chart[row].section).map { [-1, $0] } }
                if !open.contains(row) { gap = line(row).map { [$0] } } else if let gap { gaps[gap, default: []].append(row) }
            }
            return gaps
        }
        let gone = gaps(left, before, section: { sections[$0] }, line: { moves[$0].map(\.row).max() })
        let new = gaps(free, after, section: { $0 }, line: { $0 })
        for (gap, rows) in gone where new[gap]?.count == rows.count {
            for (old, new) in zip(rows, new[gap] ?? []) { moves[old] = [Move(row: new)] }
        }
    }

    /// The words and spaces two lines have in the same order, when they are half the words of the shorter one.
    private func shared(_ old: Int, _ new: Int, apartFrom found: Set<Int>, _ taken: Set<Int>) -> [(old: Int, new: Int)] {
        let (mine, theirs) = (before[old].tokens, after[new].tokens)
        let (a, b) = (mine.indices.filter { !found.contains($0) }, theirs.indices.filter { !taken.contains($0) })
        let shared = wordsInOrder(a.map { mine[$0].word }, b.map { theirs[$0].word }).map { (old: a[$0.old], new: b[$0.new]) }
        let words = count(shared, in: old)
        return words > 0 && 2 * words >= min(before[old].words.count, after[new].words.count) ? shared : []
    }

    private func count(_ shared: [(old: Int, new: Int)], in old: Int) -> Int { shared.count { before[old].tokens[$0.old].word != nil } }
}

/// A word of a line, or the space between two, by the characters it takes.
struct ChartLineToken {
    var range: Range<Int>
    /// The word as two charts compare it, whatever its capitals and punctuation; nil for a space.
    var word: String?
}

extension BarRow {
    /// Each bar by its chords, and last what is printed beside them, in the order ink counts them.
    fileprivate var tokens: [ChartLineToken] {
        let bars = bars.map { "| " + $0.map { $0 ?? "/" }.joined(separator: " ") }
        // A row has one count, so "x2" made "x3" is the same one.
        return (bars + (extra == nil ? [] : ["| x"])).enumerated().map { ChartLineToken(range: $0..<$0 + 1, word: $1) }
    }
}

extension ChartLineModel {
    var tokens: [ChartLineToken] {
        var tokens: [ChartLineToken] = []
        let letters = Array(lyrics)
        var start = 0
        while start < letters.count {
            let space = letters[start].isWhitespace
            let end = letters[start...].firstIndex { $0.isWhitespace != space } ?? letters.count
            let written = String(letters[start..<end]).lowercased()
            let plain = written.filter { $0.isLetter || $0.isNumber }
            tokens.append(ChartLineToken(range: start..<end, word: space ? nil : plain.isEmpty ? written : plain))
            start = end
        }
        return tokens
    }

    /// Where each character of `old`'s words is in this line's words, and last where their end is. A word both lines have keeps its letters,
    /// by `shared` where the caller knows which words those are; a character that was written over keeps its place among those written
    /// instead of it.
    func offsets(movedFrom old: ChartLineModel, sharing shared: [(old: Int, new: Int)]? = nil) -> [Int] {
        let (before, after) = (Array(old.lyrics), Array(lyrics))
        let (theirs, mine) = (old.tokens, tokens)
        var moved: [Int] = []
        var from = 0
        for pair in shared ?? wordsInOrder(theirs.map(\.word), mine.map(\.word)) {
            let (was, now) = (theirs[pair.old].range, mine[pair.new].range)
            moved += writtenOver(before[moved.count..<was.lowerBound], by: after[from..<now.lowerBound])
            moved += was.map { now.lowerBound + min($0 - was.lowerBound, now.count - 1) }
            from = now.upperBound
        }
        return moved + writtenOver(before[moved.count...], by: after[from...]) + [after.count]
    }

    /// Where each segment of a line of chords alone is in this line of chords alone; nil when either has words.
    func chordMap(from old: ChartLineModel) -> [Int]? {
        guard !segments.isEmpty, (old.segments + segments).allSatisfy({ $0.text.allSatisfy(\.isWhitespace) }) else { return nil }
        return writtenOver(old.segments.map(\.chord)[...], by: segments.map(\.chord)[...]).map { min($0, segments.count - 1) }
    }
}

/// Where each of `old` is among `new`: one both have keeps to it, and one that was written over keeps its place among those instead of it.
func writtenOver<Part: Hashable>(_ old: ArraySlice<Part>, by new: ArraySlice<Part>) -> [Int] {
    var moved: [Int] = []
    var from = new.startIndex
    for pair in inOrder(Array(old), Array(new)) + [(old.count, new.count)] {
        let end = new.startIndex + pair.new
        moved += (0..<pair.old - moved.count).map { min(from + $0, max(from, end - 1)) }
        if pair.old < old.count { moved.append(end) }
        from = end + 1
    }
    return moved
}

/// What two lists have in the same order, by the places in each: the parts that weigh most together, and of equal ones the first. Nothing
/// for lists no chart of a song comes near, which would take long to compare: a note from another phone can hold any text.
private func inOrder<Part: Hashable>(_ old: [Part], _ new: [Part], weighing weight: (Part) -> Int = { _ in 1 }) -> [(old: Int, new: Int)] {
    // What both start with and end with stayed where it is. So a line or word written over is not taken for an equal one beside it.
    let head = zip(old, new).prefix { $0 == $1 }.count
    let tail = zip(old.dropFirst(head).reversed(), new.dropFirst(head).reversed()).prefix { $0 == $1 }.count
    let between = inOrder(Array(old[head..<old.count - tail]), between: Array(new[head..<new.count - tail]), weighing: weight)
    return (0..<head).map { ($0, $0) } + between.map { ($0.old + head, $0.new + head) }
        + (0..<tail).map { (old.count - tail + $0, new.count - tail + $0) }
}

private func inOrder<Part: Hashable>(_ old: [Part], between new: [Part], weighing weight: (Part) -> Int) -> [(old: Int, new: Int)] {
    guard old.count * new.count <= 1_000_000 else { return [] }
    // What is left to find from each place on, a row for each of `old` and one past the end.
    let width = new.count + 1
    var left = [Int](repeating: 0, count: (old.count + 1) * width)
    for i in old.indices.reversed() {
        let found = weight(old[i])
        for j in new.indices.reversed() {
            let skipped = max(left[(i + 1) * width + j], left[i * width + j + 1])
            left[i * width + j] = old[i] == new[j] ? max(skipped, found + left[(i + 1) * width + j + 1]) : skipped
        }
    }
    var pairs: [(old: Int, new: Int)] = []
    var (i, j) = (0, 0)
    while i < old.count, j < new.count {
        if old[i] == new[j], left[i * width + j] == weight(old[i]) + left[(i + 1) * width + j + 1] {
            pairs.append((i, j))
            (i, j) = (i + 1, j + 1)
        } else if left[i * width + j] == left[(i + 1) * width + j] {
            i += 1
        } else {
            j += 1
        }
    }
    return pairs
}

/// The words two lines have in the same order, and the spaces between them that tell equal words apart.
private func wordsInOrder(_ old: [String?], _ new: [String?]) -> [(old: Int, new: Int)] { inOrder(old, new) { $0 == nil ? 1 : 1_000 } }
