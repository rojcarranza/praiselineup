// ink follows its word through any change of the whole chart (`ChartWordMapTests`: after a mix of chords, words, lines and sections added,
// taken away, moved, cut and joined, `ChartWordMap` names the piece each word or bar still there is now in)

import Foundation
import Testing

@testable import ChordKit

/// Intent: "When a leader changes the team chart, drawings on other people's devices stay with their words, not only those on the editing
/// device." Those devices hold the chart a drawing was made on and the chart as it is now, and nothing of what the leader did between them.
struct ChartWordMapTests {
    // MARK: Any change

    /// A chart as its edits change it, each word known by what was written and not by where it stands.
    private struct Chart {
        struct Line {
            /// A word has its chords by the letter each stands over.
            var words: [(text: String, chords: [Int: String])]
            /// A row of bars has one for each word, named by it.
            var isBars = false
            var text: String {
                guard !isBars else { return words.map { "[\($0.text)] / / / |" }.joined(separator: " ") }
                return words.map { word in
                    word.text.enumerated().map { (word.chords[$0].map { "[\($0)]" } ?? "") + String($1) }.joined()
                }.joined(separator: " ")
            }
        }
        struct Section {
            var label: String
            var lines: [Line]
        }
        var sections: [Section]
        var model: [ChartSectionModel] {
            sections.map { ChartSectionModel(label: $0.label, lines: $0.lines.map { ChartLineModel($0.text) }) }
        }
    }

    private static let chords = ["G", "D/F#", "Am7", "C"]

    /// Makes charts and edits from one seed. No word is written twice, so which of two equal words a leader meant is never in question;
    /// `aLineSungAgain` and its neighbours are about equal ones.
    private struct Leader {
        var random: SeededRandom
        private var written = 0

        init(seed: Int) { random = SeededRandom(state: UInt64(seed)) }

        mutating func pick(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &random) }

        private mutating func word() -> (text: String, chords: [Int: String]) {
            written += 1
            // Its number in letters, so that words share some letters as real ones do and are still each their own.
            let text = String(String(written, radix: 5).map { Array("aeost")[$0.wholeNumberValue!] }) + String("rnldm".prefix(pick(0...3)))
            return (text, pick(0...3) == 0 ? [pick(0...text.count - 1): chords.randomElement(using: &random)!] : [:])
        }

        private mutating func line() -> Chart.Line { Chart.Line(words: (0..<pick(1...7)).map { _ in word() }, isBars: pick(0...4) == 0) }

        mutating func chart() -> Chart {
            Chart(
                sections: (0..<pick(1...4)).map { i in
                    Chart.Section(label: ["Verse", "Chorus", "Bridge", "Verse"][i], lines: (0..<pick(1...4)).map { _ in line() })
                })
        }

        /// One thing a leader does, in words for the failure message.
        mutating func edit(_ chart: inout Chart) -> String {
            let s = pick(0...chart.sections.count - 1)
            let l = pick(0...chart.sections[s].lines.count - 1)
            let w = pick(0...chart.sections[s].lines[l].words.count - 1)
            switch pick(0...13) {
            case 0:
                let size = chart.sections[s].lines[l].words[w].text.count
                chart.sections[s].lines[l].words[w].chords[pick(0...size - 1)] = "E"
                return "a chord over word \(w) of line \(s).\(l)"
            case 1:
                for i in chart.sections[s].lines[l].words.indices { chart.sections[s].lines[l].words[i].chords = [:] }
                return "the chords of line \(s).\(l) taken away"
            case 2:
                for s in chart.sections.indices {
                    for l in chart.sections[s].lines.indices {
                        for w in chart.sections[s].lines[l].words.indices {
                            chart.sections[s].lines[l].words[w].chords = chart.sections[s].lines[l].words[w].chords.mapValues { "B" + $0.dropFirst() }
                        }
                    }
                }
                return "every chord moved"
            case 3:
                chart.sections[s].lines[l].words[w] = word()
                return "word \(w) of line \(s).\(l) rewritten"
            case 4:
                chart.sections[s].lines[l].words.insert(word(), at: w)
                return "a word before word \(w) of line \(s).\(l)"
            case 5:
                guard chart.sections[s].lines[l].words.count > 1 else { return "nothing" }
                chart.sections[s].lines[l].words.remove(at: w)
                return "word \(w) of line \(s).\(l) taken away"
            case 6:
                chart.sections[s].lines.insert(line(), at: l)
                return "a line before line \(s).\(l)"
            case 7:
                guard chart.sections[s].lines.count > 1 else { return "nothing" }
                chart.sections[s].lines.remove(at: l)
                return "line \(s).\(l) taken away"
            case 8:
                guard chart.sections[s].lines.count > 1 else { return "nothing" }
                let moved = chart.sections[s].lines.remove(at: l)
                let to = pick(0...chart.sections.count - 1)
                chart.sections[to].lines.insert(moved, at: pick(0...chart.sections[to].lines.count))
                return "line \(s).\(l) moved to section \(to)"
            case 9:
                chart.sections.insert(Chart.Section(label: "Verse", lines: (0...pick(0...2)).map { _ in line() }), at: s)
                return "a section before section \(s)"
            case 10:
                guard chart.sections.count > 1 else { return "nothing" }
                chart.sections.remove(at: s)
                return "section \(s) taken away"
            case 11:
                let moved = chart.sections.remove(at: s)
                let to = pick(0...chart.sections.count)
                chart.sections.insert(moved, at: to)
                return "section \(s) moved to \(to)"
            case 12:
                chart.sections[s].label = "Tag"
                return "section \(s) renamed"
            default:
                if w > 0 {
                    let words = chart.sections[s].lines[l].words
                    chart.sections[s].lines[l].words = Array(words[..<w])
                    chart.sections[s].lines.insert(Chart.Line(words: Array(words[w...]), isBars: chart.sections[s].lines[l].isBars), at: l + 1)
                    return "line \(s).\(l) cut before word \(w)"
                }
                let lines = chart.sections[s].lines
                guard l + 1 < lines.count, lines[l].isBars == lines[l + 1].isBars else { return "nothing" }
                chart.sections[s].lines[l].words += chart.sections[s].lines.remove(at: l + 1).words
                return "line \(s).\(l) joined to the next"
            }
        }
    }

    @Test(arguments: 0..<20_000)
    func inkStaysByItsWordWhateverALeaderChanges(seed: Int) {
        var leader = Leader(seed: seed)
        let old = leader.chart()
        var new = old
        let edits = (0..<leader.pick(1...3)).map { _ in leader.edit(&new) }
        // Where each word is now, by the edits made and not by the two texts.
        var now: [String: (section: Int, line: Int, letter: Int)] = [:]
        for (s, section) in new.sections.enumerated() {
            for (l, line) in section.lines.enumerated() {
                var letter = 0
                for word in line.words {
                    now[word.text] = (s, l, letter)
                    letter += word.text.count + 1
                }
            }
        }
        let (before, after) = (old.model, new.model)
        let map = ChartWordMap(from: before, to: after, beatsPerBar: 4)
        for (s, section) in old.sections.enumerated() {
            for (l, line) in section.lines.enumerated() {
                let starts = line.words.indices.map { line.words[..<$0].reduce(0) { $0 + $1.text.count + 1 } }
                let places = line.words.map { now[$0.text] }
                /// A line few of these words are together in is another line, as far as two charts can tell.
                func isSame(_ word: (section: Int, line: Int, letter: Int)) -> Bool {
                    let together = places.count { $0?.section == word.section && $0?.line == word.line }
                    return 2 * together >= min(places.count, new.sections[word.section].lines[word.line].words.count)
                }
                guard !line.isBars else {
                    // Ink on a bar names it by its number, on the row's one piece.
                    for (bar, word) in zip(line.words.indices, places) {
                        guard let word, isSame(word) else { continue }
                        let to = map.place(of: InkAnchor(section: s, line: l, segment: 0), word: bar)
                        let there = new.sections[word.section].lines[word.line].words.firstIndex { $0.text == line.words[bar].text }
                        #expect(
                            to?.anchor == InkAnchor(section: word.section, line: word.line, segment: 0) && to?.word == there,
                            "seed \(seed), \(edits): bar \(bar) of line \(s).\(l) went to \(String(describing: to)), and is bar \(there!) of \(word)")
                    }
                    continue
                }
                for piece in before[s].lines[l].pieces(showingChords: true) {
                    let index = starts.lastIndex { $0 <= piece.offset }!
                    guard let word = places[index], isSame(word) else { continue }
                    // A chord inside a word cuts it: the part after the chord is found by its own first letter.
                    let letter = word.letter + piece.offset - starts[index]
                    let to = map.place(of: InkAnchor(section: s, line: l, segment: piece.segment), word: piece.word)
                    let there = after[word.section].lines[word.line].pieces(showingChords: true).last { $0.offset <= letter }!
                    #expect(
                        to?.anchor == InkAnchor(section: word.section, line: word.line, segment: there.segment) && to?.word == there.word,
                        "seed \(seed), \(edits): \"\(piece.text)\" of line \(s).\(l) went to \(String(describing: to)), and is \"\(there.text)\" of \(word)")
                }
            }
        }
    }

    // MARK: What two charts alone leave open

    private func chart(_ text: String) -> [ChartSectionModel] { ChordPro.parse(text).sections }

    /// The word ink by `word` of the old chart is by on the new one; nil when its line is gone.
    private func follow(_ word: String, line: Int = 0, section: Int = 0, _ old: String, _ new: String) throws -> String? {
        let (old, new) = (chart(old), chart(new))
        let piece = try #require(old[section].lines[line].pieces(showingChords: true).first { $0.text.trimmingCharacters(in: .whitespaces) == word })
        guard
            let to = ChartWordMap(from: old, to: new, beatsPerBar: 4).place(
                of: InkAnchor(section: section, line: line, segment: piece.segment), word: piece.word)
        else { return nil }
        let shown = new.collapsingRepeats[to.anchor.section]
        let there = shown.lines.dropFirst(to.anchor.line).first?.pieces(showingChords: true)
            .first { $0.segment == to.anchor.segment && $0.word == to.word }
        return "\(to.anchor.section).\(to.anchor.line) \(there?.text.trimmingCharacters(in: .whitespaces) ?? "nothing")"
    }

    private static let hymn = """
        {start_of_verse: Verse 1}
        [G]Holy, holy, holy
        [G]Lord God Al[D]mighty
        {end_of_verse}
        {start_of_chorus: Chorus}
        [C]Hallelujah
        [D]Hallelujah
        [G]Praise the Lord
        {end_of_chorus}
        """

    /// Of equal lines, the one in its own section and in its own order.
    @Test func aLineSungAgainIsNotTakenForTheFirst() throws {
        let more = "{start_of_verse: Intro}\nHallelujah\n{end_of_verse}\n" + Self.hymn
        #expect(try follow("Hallelujah", line: 0, section: 1, Self.hymn, more) == "2.0 Hallelujah")
        #expect(try follow("Hallelujah", line: 1, section: 1, Self.hymn, more) == "2.1 Hallelujah")
    }

    /// A word sung three times in a line keeps its own, when the middle one is written over.
    @Test func aWordSungAgainInItsLineKeepsItsOwn() throws {
        let new = Self.hymn.replacingOccurrences(of: "holy, holy", with: "mighty, [D]holy")
        let (old, now) = (chart(Self.hymn), chart(new))
        let map = ChartWordMap(from: old, to: now, beatsPerBar: 4)
        let places = old[0].lines[0].pieces(showingChords: true).map { map.place(of: InkAnchor(section: 0, line: 0, segment: $0.segment), word: $0.word) }
        #expect(places.map { $0?.anchor.segment } == [0, 0, 1])
        #expect(places.map { $0?.word } == [0, 1, 0])
    }

    /// A line or word written over, until it reads like the one beside it, is not taken for that one.
    @Test func whatIsWrittenLikeItsNeighbourLeavesTheNeighbourInPlace() throws {
        #expect(try follow("God", line: 1, "[G]Holy Lord\n[D]Holy God", "[G]Holy God\n[D]Holy God") == "0.1 God")
        let (old, now) = (chart("[G]Lord and [D]holy"), chart("[G]holy and [D]holy"))
        let to = ChartWordMap(from: old, to: now, beatsPerBar: 4).place(of: InkAnchor(section: 0, line: 0, segment: 1), word: 0)
        #expect(to?.anchor.segment == 1)
    }

    /// A chord is followed on the song's own sections, also where the chart folds its section away and ink goes to the one it repeats.
    @Test func aChordOfASectionFoldedAwayStaysInItsOwnSection() {
        let again = Self.hymn + "\n{start_of_chorus: Chorus}\n[C]Hallelujah\n[D]Hallelujah\n[G]Praise the Lord\n{end_of_chorus}"
        let map = ChartWordMap(from: chart(again), to: chart(again.replacingOccurrences(of: "Almighty", with: "Almighty King")), beatsPerBar: 4)
        let praise = InkAnchor(section: 2, line: 2, segment: 0)
        #expect(map.place(of: praise, word: 0)?.anchor.section == 1)
        #expect(map.piece(of: praise)?.anchor == praise)
        #expect(map.word(at: 7, of: praise) == ChartWordMap.Word(line: praise, offset: 7, isSame: true))
    }

    /// Words written over keep their order among those written instead, and with none written instead they are nowhere.
    @Test func theWordsWrittenInsteadAreFoundInTheirOrder() {
        let old = chart("[G]Abide with me fast falls")
        func now(_ offset: Int, _ new: String) -> [Int]? {
            ChartWordMap(from: old, to: chart(new), beatsPerBar: 4).word(at: offset, of: InkAnchor(section: 0, line: 0, segment: 0))
                .map { [$0.offset, $0.isSame ? 1 : 0] }
        }
        #expect(now(11, "[G]Abide with us as falls") == [11, 0], "me, now us")
        #expect(now(14, "[G]Abide with us as falls") == [14, 0], "fast, now as")
        #expect(now(14, "[G]Abide with us falls") == [11, 0], "two words made one")
        #expect(now(14, "[G]Abide with falls") == nil, "taken away")
        #expect(now(19, "[G]Abide with falls") == [11, 1])
    }

    /// Capitals, commas and a typographer's apostrophe are not another word.
    @Test func anotherWayToWriteAWordIsTheSameWord() throws {
        #expect(try follow("You're", "[G]You're my Lord, O God", "[G]now\n[C]you’re my [D]lord o God") == "0.1 you’re")
    }

    /// A chorus written out the same again is shown once, as "Chorus again" after that, so its ink is on the one that is shown.
    @Test func inkOfASectionFoldedAwayIsOnTheSectionItRepeats() throws {
        let again = "\n{start_of_chorus: Chorus}\n[C]Hallelujah\n[D]Hallelujah\n[G]Praise the King\n{end_of_chorus}"
        #expect(try follow("Praise", line: 2, section: 2, Self.hymn + again, Self.hymn + again.replacingOccurrences(of: "King", with: "Lord")) == "1.2 Praise")
    }

    @Test func aLineOrSectionThatIsGoneLeavesItsInkAtTheStartOfItsSectionOrNowhere() {
        let old = chart(Self.hymn)
        let praise = InkAnchor(section: 1, line: 2, segment: 0)
        let without = ChartWordMap(from: old, to: chart(Self.hymn.replacingOccurrences(of: "[G]Praise the Lord\n", with: "")), beatsPerBar: 4)
        #expect(without.place(of: praise, word: 0) == nil)
        #expect(without.start(of: praise, word: 0)?.anchor == InkAnchor(section: 1, line: 0, segment: 0))
        let verse = ChartWordMap(from: old, to: Array(old.prefix(1)), beatsPerBar: 4)
        #expect(verse.place(of: praise, word: 0) == nil)
        #expect(verse.start(of: praise, word: 0)?.anchor == nil)
        #expect(verse.place(of: .gone, word: nil) == nil)
        #expect(verse.start(of: .gone, word: nil) == nil)
    }

    /// A line of chords alone has no words to find, so its ink stays by its chord.
    @Test func inkOnALineOfChordsStaysByItsChord() {
        let old = chart("[G] [D] [Em] [C]\nHoly")
        let map = ChartWordMap(from: old, to: chart("[G] [Bm] [D] [Em] [C]\nHoly"), beatsPerBar: 4)
        let now = (0..<4).map { map.place(of: InkAnchor(section: 0, line: 0, segment: $0), word: 0)?.anchor }
        #expect(now == [0, 2, 3, 4].map { InkAnchor(section: 0, line: 0, segment: $0) })
    }

    /// A line of chords alone that a leader moves to another section takes its ink along.
    @Test func inkOnALineOfChordsGoesWhereTheLineIsMoved() {
        let (played, praise) = ("[G] [D] [Em] [C]\n", "[G]Praise the Lord\n")
        let old = Self.hymn.replacingOccurrences(of: "[G]Holy, holy, holy\n", with: played + "[G]Holy, holy, holy\n")
        let new = Self.hymn.replacingOccurrences(of: praise, with: praise + played)
        let map = ChartWordMap(from: chart(old), to: chart(new), beatsPerBar: 4)
        #expect(map.place(of: InkAnchor(section: 0, line: 0, segment: 2), word: 0)?.anchor == InkAnchor(section: 1, line: 3, segment: 2))
    }

    /// A row of bars is one piece, and ink on it says which bar, or the count beside them.
    @Test func inkOnABarStaysByItsBar() {
        func now(_ old: String, _ new: String, line: Int = 0) -> [[Int]?] {
            let map = ChartWordMap(from: chart(old), to: chart(new), beatsPerBar: 4)
            return (0..<3).map {
                map.place(of: InkAnchor(section: 0, line: line, segment: 0), word: $0).map { [$0.anchor.line, $0.anchor.segment, $0.word ?? -1] }
            }
        }
        let row = "[D] / / / | [G] / / / | x2"
        #expect(now(row, "[A] / / / | [D] / / / | [G] / / / | x3") == [[0, 0, 1], [0, 0, 2], [0, 0, 3]], "a bar before them and another count")
        #expect(now(row, "[D] / / / | [Em] / / / | x2") == [[0, 0, 0], [0, 0, 1], [0, 0, 2]], "another chord in the second bar")
        #expect(now(row, "[E] / / / | [A] / / / | x2") == [[0, 0, 0], [0, 0, 1], [0, 0, 2]], "the row in another key")
        #expect(now(row, "[D] / / / |") == [[0, 0, 0], [0, 0, 0], [0, 0, 0]], "a bar and the count taken away")
        // The rows have the same beats, so only their chords tell them apart.
        #expect(
            now("[C] / / / | [F] / / / |\n" + row, "[A] / / / | [E] / / / |\n[C] / / / | [F] / / / |\n" + row, line: 1) == [[2, 0, 0], [2, 0, 1], [2, 0, 2]])
        // With no bar lines, every four beats are a bar.
        #expect(now("[D] / / / [G] / / /", "[A] / / / [D] / / / [G] / / /").prefix(2) == [[0, 0, 1], [0, 0, 2]])
    }

    /// Ink is measured by the bar or the words it is on, so where one is written over by the other it goes by the line alone.
    @Test func inkOnARowOfBarsWrittenOverWithWordsGoesByTheLineAlone() throws {
        let (bars, words) = (chart("[D] / / / | [G] / / / |\nHoly"), chart("[D]Lord God\nHoly"))
        for (old, new) in [(bars, words), (words, bars)] {
            let to = try #require(ChartWordMap(from: old, to: new, beatsPerBar: 4).place(of: InkAnchor(section: 0, line: 0, segment: 0), word: 1))
            #expect(to.anchor == InkAnchor(section: 0, line: 0, segment: 0))
            #expect(to.word == nil)
        }
        let gone = ChartWordMap(from: chart("Lord God\n[D] / / / |\nHoly"), to: chart("Lord God\nHoly"), beatsPerBar: 4)
        let start = try #require(gone.start(of: InkAnchor(section: 0, line: 1, segment: 0), word: 0))
        #expect(start.anchor == InkAnchor(section: 0, line: 0, segment: 0))
        #expect(start.word == nil)
    }

    /// A note from another phone can hold any text, and reading it must not stop the app.
    @Test(.timeLimit(.minutes(1))) func aChartNoSongComesNearIsReadInAMoment() {
        let old = chart((0..<30_000).map { "word\($0) again" }.joined(separator: "\n"))
        let map = ChartWordMap(from: old, to: chart(Self.hymn), beatsPerBar: 4)
        #expect(map.place(of: InkAnchor(section: 0, line: 0, segment: 0), word: 0) == nil)
    }
}
