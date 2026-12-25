import Foundation

/// The rule that a song always writes the word God with a capital G (PRD section 8, rule 8): "god", "god's" and "god-fearing" become "God",
/// "God's" and "God-fearing". Only that one letter changes, so every character keeps its place. A word is whole when no letter stands right
/// before or after it, so "gods", "godly", "godhead", "good" and "GOD" stay as written.
public enum GodRule: Sendable {
    /// Plain words: a title, a note or a word under a chord.
    public static func text(_ text: String) -> String {
        guard text.contains("god") else { return text }
        var chars = Array(text)
        capitalize(&chars, visible: Array(chars.indices))
        return String(chars)
    }

    /// A chart in ChordPro: lyric lines (read with the [chords] taken out, so go[D]d is found) and the title, subtitle and comment directives.
    /// Every other directive, section labels, # lines and links stay as written.
    public static func chart(_ chordPro: String) -> String {
        guard chordPro.contains("god") else { return chordPro }
        var chars = Array(chordPro)
        var start = 0
        while start <= chars.count {
            let end = chars[start...].firstIndex(where: \.isNewline) ?? chars.count
            capitalizeLine(&chars, start..<end)
            start = end + 1
        }
        return String(chars)
    }

    /// One line of a chart, without its line break.
    private static func capitalizeLine(_ chars: inout [Character], _ line: Range<Int>) {
        guard let first = chars[line].firstIndex(where: { $0 != " " && $0 != "\t" }), chars[first] != "#" else { return }
        if chars[first] == "{" {
            guard let colon = chars[line].firstIndex(of: ":"),
                textDirectives.contains(String(chars[first..<colon].filter { $0 != "{" && $0 != " " && $0 != "\t" }).lowercased())
            else { return }
            capitalize(&chars, visible: Array((colon + 1)..<line.upperBound))
        } else {
            capitalize(&chars, visible: lyricPositions(chars, line))
        }
    }

    private static let textDirectives: Set<String> = ["title", "t", "subtitle", "st", "comment", "c", "ci", "cb", "comment_italic", "comment_box"]

    /// The places of a lyric line that are words: everything outside a closed [chord].
    private static func lyricPositions(_ chars: [Character], _ line: Range<Int>) -> [Int] {
        var out: [Int] = []
        var i = line.lowerBound
        while i < line.upperBound {
            if chars[i] == "[", let close = chars[(i + 1)..<line.upperBound].firstIndex(of: "]") {
                i = close + 1
                continue
            }
            out.append(i)
            i += 1
        }
        return out
    }

    /// Capitalizes each whole-word "god" among the characters at `visible`, which are read as one run.
    private static func capitalize(_ chars: inout [Character], visible: [Int]) {
        var i = 0
        while i + 2 < visible.count {
            if chars[visible[i]] == "g", chars[visible[i + 1]] == "o", chars[visible[i + 2]] == "d",
                i == 0 || !chars[visible[i - 1]].isLetter,
                i + 3 >= visible.count || !chars[visible[i + 3]].isLetter
            {
                chars[visible[i]] = "G"
                i += 3
            } else {
                i += 1
            }
        }
    }
}
