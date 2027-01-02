// ink follows its word through chart edits (`InkWordMapTests`: after any mix of chords added, moved and taken away and words rewritten on a
// line, `wordMap` names the word each old word's first letter is in; after any one edit, each of up to three chords at one place keeps its own
// drawings and marks, and a chord moved to the place it is at takes none of the others away)

import Foundation
import Testing

@testable import ChordKit

/// Intent: a drawing kept by a word stays with that word when Edit chart changes the line.
struct InkWordMapTests {
    /// A seeded generator (SplitMix64), so a failing case comes back.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private static let vocabulary = ["Abide", "with", "me,", "fast", "falls", "the", "eventide", "a", "holy,", "Lord", "O", "deepens,"]
    private static let chords = ["G", "D/F#", "Am7", "C"]

    private static func starts(_ words: [String]) -> [Int] {
        words.indices.map { words[..<$0].reduce(0) { $0 + $1.count + 1 } }
    }

    @Test(arguments: 0..<20_000)
    func everyWordIsFoundAfterTheEdits(seed: Int) {
        var random = Seeded(state: UInt64(seed))
        var words = (0..<Int.random(in: 1...8, using: &random)).map { _ in Self.vocabulary.randomElement(using: &random)! }
        let length = words.joined(separator: " ").count
        let placed = (0..<Int.random(in: 0...5, using: &random)).map { _ in
            (offset: Int.random(in: 0...length, using: &random), chord: Self.chords.randomElement(using: &random)!)
        }
        let old = ChartLineModel(lyrics: words.joined(separator: " "), chords: placed)
        var line = old
        // Where the first letter of each first word is now, worked out from the edits made and not from the two texts.
        var letters = Self.starts(words)
        var edits: [String] = []
        for _ in 0..<Int.random(in: 1...3, using: &random) {
            let places = line.chordPlaces
            let size = line.lyrics.count
            switch Int.random(in: 0..<4, using: &random) {
            case 0:
                guard let hit = places.randomElement(using: &random) else { continue }
                line = line.settingChord(at: hit.offset, to: nil)
                edits.append("take \(hit.chord) at \(hit.offset)")
            case 1:
                let at = Int.random(in: 0...size, using: &random)
                line = line.settingChord(at: at, to: "E")
                edits.append("set E at \(at)")
            case 2:
                guard let hit = places.randomElement(using: &random) else { continue }
                let to = Int.random(in: 0...size, using: &random)
                line = line.movingChord(from: hit.offset, to: to)
                edits.append("move \(hit.offset) to \(to)")
            default:
                let index = Int.random(in: words.indices, using: &random)
                let at = Self.starts(words)[index]
                // Letters no other word has, so that which word was rewritten can be told from the two texts.
                let new = String(repeating: "z", count: Int.random(in: 1...10, using: &random))
                let shift = new.count - words[index].count
                line = line.replacingWord(at: at, length: words[index].count, with: new)
                letters = letters.map { $0 > at ? $0 + shift : $0 }
                words[index] = new
                edits.append("word \(index) to \(new)")
            }
        }
        let map = line.wordMap(from: old)
        let now = line.pieces(showingChords: true)
        var seen = Set<InkSegmentWord>()
        for piece in old.pieces(showingChords: true) where !piece.text.trimmingCharacters(in: .whitespaces).isEmpty {
            let from = InkSegmentWord(segment: piece.segment, word: piece.word)
            seen.insert(from)
            // A piece cut from the middle of a word starts at its own first letter, found from the word it is in.
            let first = Self.starts(old.lyrics.split(separator: " ").map(String.init))
            let index = first.lastIndex { $0 <= piece.offset + (piece.text.first?.isWhitespace == true ? 1 : 0) }!
            let letter = piece.offset + (piece.text.first?.isWhitespace == true ? 1 : 0)
            // The part of a rewritten word after a chord inside it may be gone; its start never is.
            let within = letter - first[index]
            let expected = letters[index] + min(within, words[index].count - 1)
            guard let to = map[from],
                let target = now.first(where: { $0.segment == to.segment && $0.word == to.word })
            else {
                Issue.record("seed \(seed): \(old.chordPro) -> \(line.chordPro) \(edits): \(from) has no place")
                continue
            }
            let rewritten = words[index] != String(old.lyrics.split(separator: " ")[index])
            if rewritten && within > 0 { continue }
            #expect(
                target.offset <= expected && expected < target.offset + target.text.count,
                "seed \(seed): \(old.chordPro) -> \(line.chordPro) \(edits): \"\(piece.text)\" went to \"\(target.text)\"")
        }
        #expect(!seen.isEmpty)
    }

    /// A chord of a line, told from every other whatever its name: the test's own account of where the edits leave it.
    private struct Stood {
        var id: Int
        var name: String
        var offset: Int
    }

    private enum Edit {
        case rename(Int)
        case take(Int)
        case move(Int, to: Int)
        case add(at: Int)
        case rewrite(ChartLinePiece, as: String)
    }

    private static let places = [0, 2, 3, 5]

    /// Every run of up to three chords of two names, and one of three names.
    private static let runs: [[String]] =
        (1...3).reduce([[]]) { runs, _ in [[]] + runs.flatMap { run in ["G", "C"].map { [$0] + run } } } + [["G", "C", "D"]]

    private static func line(_ words: String, _ chords: [Stood]) -> ChartLineModel {
        ChartLineModel(lyrics: words, chords: chords.map { ($0.offset, $0.name) })
    }

    /// The segment of a chord: words before the first chord have one of their own.
    private static func segment(of index: Int, in chords: [Stood]) -> Int { index + (chords[0].offset > 0 ? 1 : 0) }

    private static func edits(of line: ChartLineModel, _ chords: [Stood]) -> [Edit] {
        var edits = places.map { Edit.add(at: $0) }
        for index in chords.indices {
            edits += [.rename(index), .take(index)] + places.map { .move(index, to: $0) }
        }
        for piece in line.pieces(showingChords: false) {
            let word = piece.text.trimmingCharacters(in: .whitespaces)
            edits += ["z", "zzzz", "zz" + word, word + "zz"].map { .rewrite(piece, as: $0 + piece.text.dropFirst(word.count)) }
        }
        return edits
    }

    /// The edit made by the code, and by hand on the test's own account of the chords.
    private static func make(_ edit: Edit, on line: inout ChartLineModel, _ chords: inout [Stood]) {
        switch edit {
        case .rename(let index):
            line = line.settingChord(at: chords[index].offset, segment: segment(of: index, in: chords), to: "E")
            chords[index].name = "E"
        case .take(let index):
            line = line.settingChord(at: chords[index].offset, segment: segment(of: index, in: chords), to: nil)
            chords.remove(at: index)
        case .move(let index, let to):
            line = line.movingChord(from: chords[index].offset, segment: segment(of: index, in: chords), to: to)
            // A chord moved to the place it is at stays, and so does every chord beside it.
            guard to != chords[index].offset else { return }
            var moved = chords.remove(at: index)
            moved.offset = to
            // It takes the place of the first chord there.
            if let first = chords.firstIndex(where: { $0.offset == to }) {
                chords[first] = moved
            } else {
                chords.insert(moved, at: chords.firstIndex { $0.offset > to } ?? chords.count)
            }
        case .add(let offset):
            line = line.settingChord(at: offset, to: "E")
            if let first = chords.firstIndex(where: { $0.offset == offset }) {
                chords[first].name = "E"
            } else {
                chords.insert(Stood(id: -1, name: "E", offset: offset), at: chords.firstIndex { $0.offset > offset } ?? chords.count)
            }
        case .rewrite(let piece, let word):
            line = line.replacingWord(at: piece.offset, length: piece.text.count, with: word)
            for index in chords.indices where chords[index].offset > piece.offset { chords[index].offset += word.count - piece.text.count }
        }
    }

    /// A drawing on the G of "[G][C]word" went to the C at any edit of the line, and a mark on the first G of "[G][C][G]word" to the last, since
    /// all start at one letter. Every line of two places with up to three chords each, at the start of a word, inside one and after the last, and
    /// every edit of it.
    @Test(arguments: places, places)
    func everyChordAtOnePlaceKeepsItsDrawings(first: Int, second: Int) {
        guard first < second else { return }
        var checked = 0
        var left: [String] = []
        for (here, there) in Self.runs.flatMap({ here in Self.runs.map { (here, $0) } }) where !(here + there).isEmpty {
            let names = here.map { ($0, first) } + there.map { ($0, second) }
            let before = names.enumerated().map { Stood(id: $0.offset, name: $0.element.0, offset: $0.element.1) }
            let old = Self.line("O me,", before)
            let wordless = before.indices.filter { old.segments[Self.segment(of: $0, in: before)].text.isEmpty }
            for edit in Self.edits(of: old, before) {
                var line = old
                var after = before
                Self.make(edit, on: &line, &after)
                #expect(line.chordPro == Self.line(line.lyrics, after).chordPro, "\(old.chordPro), \(edit): the test's account is off")
                let words = line.wordMap(from: old)
                let segments = line.segmentMap(from: old)
                for chord in wordless {
                    // The drawings on a chord that moved away stay where it was.
                    if case .move(chord, let to) = edit, to != before[chord].offset { continue }
                    guard let now = after.firstIndex(where: { $0.id == chord }) else { continue }
                    // Of two alike at one place, the line does not say which one was taken away.
                    let alike = after.indices.filter { after[$0].offset == after[now].offset && after[$0].name == after[now].name }
                        .map { Self.segment(of: $0, in: after) }
                    let from = Self.segment(of: chord, in: before)
                    let to = words[InkSegmentWord(segment: from, word: 0)]
                    checked += 1
                    if !alike.contains(where: { to == InkSegmentWord(segment: $0, word: 0) && segments[from] == $0 }) {
                        left.append("\(old.chordPro) -> \(line.chordPro), chord \(chord + 1)")
                    }
                }
            }
        }
        #expect(checked > 10_000)
        #expect(left.isEmpty, "\(left.count) of \(checked) chords lost their drawings, such as \(left.prefix(5).joined(separator: "; "))")
        print("InkWordMap: \(checked) chords looked at")
    }
}
