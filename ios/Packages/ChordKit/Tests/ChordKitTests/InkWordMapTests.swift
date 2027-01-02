// ink follows its word through chart edits (`InkWordMapTests`: after any mix of chords added, moved and taken away and words rewritten on a
// line, `wordMap` names the word each old word's first letter is in)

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
}
