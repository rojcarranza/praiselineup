import ChordKit
import Foundation
import SongForms
import Testing

@testable import Domain

/// Which chord a person's mark is on, and which word a chord they added is over, after a leader changes the chart any way they like.
///
/// Intent: "A person's chord marks are no longer dropped when their section moves or a section above is taken away, and chords they added for
/// themselves are no longer dropped when a line above is added or removed, their section moves, or a word in their line is rewritten."
struct ChordsOnAChangedChartTests {
    /// The seeds go in four parts, and each lets other tests in after every seed. With a case for each, the package's other tests waited behind
    /// all of them.
    private static let parts = 0..<4
    private static func each(of seeds: Int, in part: Int, check: (Int) throws -> Void) async throws {
        for seed in stride(from: part, to: seeds, by: parts.count) {
            try check(seed)
            await Task.yield()
        }
    }

    // MARK: Any change

    /// A chart as its edits change it, each word known by what was written and not by where it stands. No word is written twice.
    private struct Chart: Equatable {
        struct Word: Equatable {
            var text: String
            /// The team's chord, and the letter it stands over.
            var chord: String?
            var letter = 0
            /// The word this one was written instead of.
            var insteadOf: String?
            var written: String {
                guard let chord else { return text }
                return text.prefix(letter) + "[\(chord)]" + text.dropFirst(letter)
            }
        }
        struct Line: Equatable {
            var words: [Word]
            /// A row of bars has one for each word. Edit chart lets nobody mark a chord there.
            var isBars = false
            var text: String { words.map { isBars ? "[\($0.text.prefix(1).uppercased())] / / / |" : $0.written }.joined(separator: " ") }
        }
        struct Section: Equatable {
            var label: String
            var lines: [Line]
        }
        var sections: [Section]
        var song: Song {
            let text = sections.map { "{start_of_verse: \($0.label)}\n" + $0.lines.map(\.text).joined(separator: "\n") + "\n{end_of_verse}" }
            return Song(id: "s", title: "Song", artist: "", key: "G", time: "4/4", bpm: 90, chordPro: text.joined(separator: "\n"))
        }

        /// Where each word is: its line, and the letters before it.
        var places: [String: (section: Int, line: Int, letter: Int)] {
            var places: [String: (Int, Int, Int)] = [:]
            for (s, section) in sections.enumerated() {
                for (l, line) in section.lines.enumerated() where !line.isBars {
                    for (w, word) in line.words.enumerated() { places[word.text] = (s, l, line.words[..<w].reduce(0) { $0 + $1.text.count + 1 }) }
                }
            }
            return places
        }
    }

    /// Makes charts, edits and a person's chords from one seed.
    private struct Maker {
        var random: SeededRandom
        private var written = 0

        init(seed: Int) { random = SeededRandom(state: UInt64(seed)) }

        mutating func pick(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &random) }

        mutating func chord() -> String { ["G", "D/F#", "Am7", "C"].randomElement(using: &random)! }

        private mutating func word() -> Chart.Word {
            written += 1
            // Its number in letters, so that words share some letters as real ones do and are still each their own.
            let text = String(String(written, radix: 5).map { Array("aeost")[$0.wholeNumberValue!] }) + String("rnldm".prefix(pick(0...3)))
            return pick(0...2) == 0 ? Chart.Word(text: text, chord: chord(), letter: pick(0...text.count - 1)) : Chart.Word(text: text)
        }

        private mutating func line() -> Chart.Line { Chart.Line(words: (0..<pick(1...7)).map { _ in word() }, isBars: pick(0...5) == 0) }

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
            switch pick(0...12) {
            case 0:
                (chart.sections[s].lines[l].words[w].chord, chart.sections[s].lines[l].words[w].letter) = ("E", 0)
                return "E over word \(w) of line \(s).\(l)"
            case 1:
                chart.sections[s].lines[l].words[w].chord = nil
                return "the chord of word \(w) of line \(s).\(l) taken away"
            case 2, 3:
                var new = word()
                (new.insteadOf, new.chord, new.letter) = (chart.sections[s].lines[l].words[w].text, chart.sections[s].lines[l].words[w].chord, 0)
                chart.sections[s].lines[l].words[w] = new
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
            default:
                let lines = chart.sections[s].lines
                if w > 0 {
                    chart.sections[s].lines[l].words = Array(lines[l].words[..<w])
                    chart.sections[s].lines.insert(Chart.Line(words: Array(lines[l].words[w...]), isBars: lines[l].isBars), at: l + 1)
                    return "line \(s).\(l) cut before word \(w)"
                }
                guard l + 1 < lines.count, lines[l].isBars == lines[l + 1].isBars else { return "nothing" }
                chart.sections[s].lines[l].words += chart.sections[s].lines.remove(at: l + 1).words
                return "line \(s).\(l) joined to the next"
            }
        }
    }

    /// The word a mark or an added chord is on, as the chart shows it.
    private static func words(_ chart: Chart, at places: [(section: Int, line: Int, letter: Int)]) -> [String?] {
        places.map { at in
            var letter = 0
            return chart.sections[at.section].lines[at.line].words.first { word in
                defer { letter += word.text.count + 1 }
                return at.letter < letter + word.text.count + 1
            }?.text
        }
    }

    /// A mark stays on its chord and an added chord over its word for as long as the chord or the word is on a line with half the words of the
    /// shorter of the two. An added chord goes onto the word written instead of its own. Neither is ever on another word of the old chart.
    @Test(arguments: parts)
    func aPersonsChordsStayByTheirWordsWhateverALeaderChanges(part: Int) async throws {
        try await Self.each(of: 20_000, in: part, check: Self.changeAnything)
    }

    private static func changeAnything(seed: Int) throws {
        var maker = Maker(seed: seed)
        let old = maker.chart()
        let were = old.places
        // The person's chords, by the words they are on.
        var (marks, added): ([ChordMark], [AddedChord]) = ([], [])
        var (marked, over): ([String], [String]) = ([], [])
        let before = old.song.chart.sections
        for (s, section) in old.sections.enumerated() {
            for (l, line) in section.lines.enumerated() where !line.isBars {
                for word in line.words {
                    let letter = were[word.text]!.letter
                    let pieces = before[s].lines[l].pieces(showingChords: true)
                    if let chord = word.chord, maker.pick(0...1) == 0 {
                        let piece = try #require(pieces.first { $0.offset == letter + word.letter }, "seed \(seed)")
                        let anchor = InkAnchor(section: s, line: l, segment: piece.segment)
                        let segment = before[s].lines[l].segments[piece.segment]
                        marks.append(ChordMark(anchor: anchor, chord: chord, word: ChordMarks.word(of: segment), kind: .play("N\(marked.count)")))
                        marked.append(word.text)
                    } else if word.chord == nil, maker.pick(0...2) == 0 {
                        added.append(AddedChord(sectionIndex: s, lineIndex: l, offset: letter, chord: "N\(over.count)", word: word.text))
                        over.append(word.text)
                    }
                }
            }
        }
        let mine = MyChords(marks: marks, added: added, chart: old.song.chordPro)
        var new = old
        let edits = (0..<maker.pick(1...3)).map { _ in maker.edit(&new) }
        let places = new.places
        let found = mine.found(on: new.song)
        #expect(found.kept == found.chords, "seed \(seed): the chart they were on is known, so nothing is guessed")

        let sections = new.song.chart.sections
        let words = Dictionary(uniqueKeysWithValues: new.sections.flatMap(\.lines).filter { !$0.isBars }.flatMap(\.words).map { ($0.text, $0) })
        let known = Set(were.keys)
        /// Whether the line a word of the old chart is in now is the same line as far as two charts can tell.
        func isSameLine(_ word: String, as now: (section: Int, line: Int, letter: Int)) -> Bool {
            let at = were[word]!
            let (was, line) = (old.sections[at.section].lines[at.line].words.map(\.text), new.sections[now.section].lines[now.line].words.map(\.text))
            return 2 * was.count(where: line.contains) >= min(was.count, line.count)
        }
        /// Whether a word was rewritten and nothing beside it changed, so the two charts say which word was written instead.
        func isRewrittenAlone(_ word: String, to now: Chart.Word) -> Bool {
            func beside(_ chart: Chart, _ text: String, at: (section: Int, line: Int, letter: Int)) -> [String?] {
                let line = chart.sections[at.section].lines[at.line].words.map(\.text)
                let w = line.firstIndex(of: text)!
                return [w > 0 ? line[w - 1] : nil, w + 1 < line.count ? line[w + 1] : nil]
            }
            let at = places[now.text]!
            return edits.count == 1 || isSameLine(word, as: at) && beside(old, word, at: were[word]!) == beside(new, now.text, at: at)
        }

        // The marks.
        let markedAt = found.chords.marks.map { mark in
            let at = mark.anchor
            let letter = sections[at.section].lines[at.line].segments[..<at.segment].reduce(0) { $0 + $1.text.count }
            return (section: at.section, line: at.line, letter: letter)
        }
        let markedNow = Dictionary(uniqueKeysWithValues: zip(found.chords.marks.map(\.kind), Self.words(new, at: markedAt)))
        for (i, (mark, word)) in zip(mine.marks, marked).enumerated() {
            let on = markedNow[.play("N\(i)")] ?? nil
            if let there = words[word], there.chord == mark.chord, isSameLine(word, as: places[word]!) {
                #expect(on == word, "seed \(seed), \(edits): the mark on \(mark.chord) over \(word) is on \(on ?? "nothing")")
            }
            #expect(on == nil || on == word || !known.contains(on!), "seed \(seed), \(edits): the mark over \(word) went to the chord of \(on!)")
        }
        #expect(Set(found.chords.marks.map(\.anchor)).count == found.chords.marks.count, "seed \(seed), \(edits): two marks on one chord")
        #expect(found.chords.marks.allSatisfy { ChordMarks.stands($0, on: sections) }, "seed \(seed), \(edits)")
        #expect(found.chords.marks.count + found.dropped.count == mine.marks.count, "seed \(seed), \(edits)")

        // The added chords.
        let wordsNow = Self.words(new, at: found.chords.added.map { ($0.sectionIndex, $0.lineIndex, $0.offset) })
        let addedNow = Dictionary(uniqueKeysWithValues: zip(found.chords.added.map(\.chord), wordsNow))
        for (i, word) in over.enumerated() {
            let on = addedNow["N\(i)"] ?? nil
            func isFree(_ word: Chart.Word) -> Bool { word.chord == nil || word.letter > 0 }
            if let there = words[word], isFree(there), isSameLine(word, as: places[word]!) {
                #expect(on == word, "seed \(seed), \(edits): the chord over \(word) is over \(on ?? "nothing")")
            } else if let there = words.values.first(where: { $0.insteadOf == word }), isFree(there), isRewrittenAlone(word, to: there) {
                #expect(on == there.text, "seed \(seed), \(edits): the chord over \(word), now \(there.text), is over \(on ?? "nothing")")
            }
            #expect(on == nil || on == word || !known.contains(on!), "seed \(seed), \(edits): the chord over \(word) went to \(on!)")
        }
        #expect(found.chords.added.allSatisfy { AddedChords.stands($0, on: sections) }, "seed \(seed), \(edits)")
    }

    // MARK: Words written more than once

    /// What a leader does in Edit chart: one word rewritten, or one chord put on, changed or taken away. Few words are in these songs and lines
    /// come again, so a word can come to read like the one beside it and a line like the next. Every other chord stays where it is all the same.
    @Test(arguments: parts)
    func aChangeOfOneWordOrChordMovesNoOther(part: Int) async throws {
        try await Self.each(of: 5_000, in: part, check: Self.changeOneWordOrChord)
    }

    private static func changeOneWordOrChord(seed: Int) throws {
        var random = SeededRandom(state: UInt64(seed))
        func pick(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &random) }
        let vocabulary = ["holy", "Lord", "and"]
        typealias Line = [(text: String, chord: String?)]
        let verse: [Line] = (0..<pick(1...3)).map { _ in
            (0..<pick(1...5)).map { _ in (vocabulary[pick(0...2)], pick(0...2) == 0 ? ["G", "C"][pick(0...1)] : nil) }
        }
        var sections: [[Line]] = [verse, verse] + (pick(0...1) == 0 ? [verse.reversed()] : [])
        func song(_ sections: [[Line]]) -> Song {
            let text = sections.map { lines in
                let lines = lines.map { $0.map { ($0.chord.map { "[\($0)]" } ?? "") + $0.text }.joined(separator: " ") }
                return "{start_of_verse: Verse}\n\(lines.joined(separator: "\n"))\n{end_of_verse}"
            }
            return Song(id: "s", title: "Song", artist: "", key: "G", time: "4/4", bpm: 90, chordPro: text.joined(separator: "\n"))
        }
        /// A mark on every chord of the team's, and a chord over every other word.
        func everywhere(_ sections: [[Line]], isOn: ([Int]) -> Bool) -> MyChords {
            var (marks, added): ([ChordMark], [AddedChord]) = ([], [])
            let chart = song(sections).chart.sections
            for (s, lines) in sections.enumerated() {
                for (l, line) in lines.enumerated() {
                    for (w, word) in line.enumerated() where isOn([s, l, w]) {
                        let offset = line[..<w].reduce(0) { $0 + $1.text.count + 1 }
                        guard let chord = word.chord else {
                            added.append(AddedChord(sectionIndex: s, lineIndex: l, offset: offset, chord: "A\(s)\(l)\(w)", word: word.text))
                            continue
                        }
                        let piece = chart[s].lines[l].pieces(showingChords: true).first { $0.offset == offset }!
                        let under = ChordMarks.word(of: chart[s].lines[l].segments[piece.segment])
                        marks.append(
                            ChordMark(anchor: InkAnchor(section: s, line: l, segment: piece.segment), chord: chord, word: under, kind: .play("M\(s)\(l)\(w)")))
                    }
                }
            }
            return MyChords(marks: marks, added: added, chart: song(sections).chordPro)
        }
        let old = (song: song(sections), chords: everywhere(sections) { _ in true })
        let (s, l) = (pick(0...sections.count - 1), pick(0...verse.count - 1))
        let w = pick(0...sections[s][l].count - 1)
        let was = sections[s][l][w]
        var isGone = false
        if pick(0...1) == 0 {
            sections[s][l][w].text = vocabulary[pick(0...2)]
        } else {
            sections[s][l][w].chord = [nil, "G", "C"][pick(0...2)]
            // A mark goes with its chord, and a chord of the person's gives way to one of the team's.
            isGone = sections[s][l][w].chord != was.chord
        }
        let found = old.chords.found(on: song(sections)).kept
        let expected = everywhere(sections) { $0 != [s, l, w] || !isGone }
        #expect(
            Set(found.marks) == Set(expected.marks) && Set(found.added) == Set(expected.added),
            "seed \(seed), \(was) of \(s).\(l).\(w) now \(sections[s][l][w]):\n\(old.song.chordPro)")
    }

    // MARK: A chart that is not known

    private static func song(_ chart: String) -> Song { Song(id: "s", title: "Song", artist: "", key: "G", time: "4/4", bpm: 90, chordPro: chart) }
    private static let verse = "[G]Abide with [D]me\nfast falls the [C]eventide"
    private static let onC = ChordMark(anchor: InkAnchor(section: 0, line: 1, segment: 1), chord: "C", word: "eventide", kind: .hide)
    private static let overFalls = AddedChord(sectionIndex: 0, lineIndex: 1, offset: 5, chord: "Em", word: "falls")

    /// What the server sends does not say which chart it is on: the one it stands on, the chart now before the one until now.
    @Test func chordsFromAnotherDeviceAreOnTheChartTheyStandOn() {
        let now = Self.song("[Am]Change and decay\n" + Self.verse.replacingOccurrences(of: "falls", with: "drops"))
        let theirs = MyChords(marks: [Self.onC], added: [Self.overFalls])
        let found = theirs.found(on: now, since: [Self.verse])
        #expect(found.kept.marks.map(\.anchor) == [InkAnchor(section: 0, line: 2, segment: 1)])
        #expect(found.kept.added == [AddedChord(sectionIndex: 0, lineIndex: 2, offset: 5, chord: "Em", word: "drops")])
        #expect(found.kept.marksChart == now.chordPro && found.kept.addedChart == now.chordPro)
        let onNow = MyChords(marks: found.kept.marks, added: found.kept.added)
        #expect(onNow.found(on: now, since: [Self.verse]).kept == found.kept)
    }

    /// Chords on a chart nobody here knows are looked for by their own names and words. That is for the eye alone: the list is kept as it came,
    /// so it is right once its chart comes too, and nothing is said of a mark that is not found.
    @Test func chordsOnAnUnknownChartAreShownByTheirWordsAndKeptAsTheyCame() {
        let theirs = MyChords(marks: [Self.onC], added: [Self.overFalls])
        let moved = theirs.found(on: Self.song("[Am]Change and decay\n" + Self.verse))
        #expect(moved.chords.marks.map(\.anchor.line) == [2] && moved.chords.added.map(\.lineIndex) == [2])
        #expect(moved.kept == theirs)
        let gone = theirs.found(on: Self.song("[Am]Change and decay"))
        #expect(gone.chords.isEmpty && gone.kept == theirs && gone.dropped.isEmpty)
    }

    /// One device of the person marked on the new chart, and another sent its added chords before it heard of that one.
    @Test func eachListHasItsOwnChart() {
        let now = Self.song("[Am]Change and decay\n" + Self.verse.replacingOccurrences(of: "falls", with: "drops"))
        var prefs = SongPrefs()
        prefs.chords = MyChords(marks: [Self.onC], added: [Self.overFalls], chart: Self.verse)
        let marked = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "Am", word: "Change and decay", kind: .strike)
        prefs.takeChords(marks: [marked], added: [Self.overFalls])
        let found = prefs.chords.found(on: now).kept
        #expect(found.marks == [marked])
        #expect(found.added.map(\.word) == ["drops"])
    }

    /// A chart moved the person's chords here, and the server is read before the moved list goes: it still has the list as it was, or one that
    /// another device saved since on the old chart or on the new one. Each is on the chart it was made on.
    @Test func whatTheServerHasGoesBeforeChordsOnlyTheChartMoved() {
        let now = Self.song("[Am]Change and decay\n" + Self.verse.replacingOccurrences(of: "falls", with: "drops"))
        let held = MyChords(marks: [Self.onC], added: [Self.overFalls], chart: Self.verse)
        var moved = SongPrefs()
        moved.chords = held
        moved.match(held.found(on: now).kept)
        #expect(moved.holdsFound && !moved.holdsChanges)
        let overWith = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 6, chord: "D", word: "with")
        let onNow = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 7, chord: "D", word: "and")
        for (theirs, words) in [
            ([Self.overFalls], ["drops"]), ([overWith, Self.overFalls], ["with", "drops"]), ([onNow] + moved.chords.added, ["and", "drops"]),
        ] {
            var prefs = moved
            prefs.takeChords(marks: [Self.onC], added: theirs)
            let found = prefs.chords.found(on: now, since: [now.chordPro] + prefs.earlierCharts).kept
            #expect(found.added.map(\.word) == words)
            #expect(found.marks == moved.chords.marks)
        }
    }

    /// The chart moved the chords again while the save of the first move was on its way: the second move still goes, and the list the server
    /// then has is known. A chord the person added is theirs to send, whatever the server has.
    @Test func whatMovedWhileASaveWasOnItsWayStillGoes() {
        let charts = ["[Am]Change and decay\n", "[Am]Change and decay\n[Am]In all around\n"].map { $0 + Self.verse }
        var prefs = SongPrefs()
        prefs.chords = MyChords(marks: [Self.onC], added: [Self.overFalls], chart: Self.verse)
        prefs.match(prefs.chords.found(on: Self.song(charts[0])).kept)
        let sent = prefs
        prefs.match(prefs.chords.found(on: Self.song(charts[1])).kept)
        prefs.settled(sent)
        #expect(prefs.isUnsent(.marks) && prefs.isUnsent(.addedChords) && prefs.holdsFound)
        let waiting = prefs
        prefs.takeChords(marks: sent.chords.marks, added: sent.chords.added)
        #expect(prefs.chords == sent.chords, "the list it took is on the chart it was sent from")
        prefs = waiting
        prefs.settled(waiting)
        #expect(prefs.unsent == nil)

        var mine = waiting
        mine.chords = MyChords(marks: waiting.chords.marks, chart: charts[1])
        mine.noteChanges(since: waiting)
        #expect(mine.isUnsent(.addedChords) && mine.holdsChanges)
    }

    /// The chart the chords are on is kept over a launch: without it a chord over a rewritten word would be lost.
    @Test func theChartIsKeptWithTheChords() throws {
        var prefs = SongPrefs()
        prefs.chords = MyChords(marks: [Self.onC], added: [Self.overFalls], chart: Self.verse)
        let read = try JSONDecoder().decode(SongPrefs.self, from: JSONEncoder().encode(prefs))
        #expect(read.chords == prefs.chords)
        #expect(read.chords.found(on: Self.song(Self.verse.replacingOccurrences(of: "falls", with: "drops"))).kept.added.map(\.word) == ["drops"])
    }

    /// Nobody in a group may copy the words of a licensed catalog song (proofs/RULES.md, R33), so its chords are kept without them.
    @Test func theWordsOfALicensedSongAreNotKeptWithItsChords() throws {
        var licensed = Self.song(Self.verse)
        licensed.licence = SongLicence(licensor: "PraiseCharts")
        try #require(licensed.isCatalog)
        let mine = MyChords(marks: [Self.onC], added: [Self.overFalls], chart: licensed.keptChart)
        for found in [mine.found(on: licensed), mine.found(on: licensed, since: [Self.verse + "\n[G]Amen"])] {
            #expect(found.kept == mine)
            #expect(found.kept.marksChart == nil && found.kept.addedChart == nil)
        }
    }
}
