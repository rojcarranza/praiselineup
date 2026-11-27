import Foundation

/// The rule that a song always writes the word God with a capital G (PRD section 8, rule 8): "god", "god's" and "god-fearing" become "God",
/// "God's" and "God-fearing". Only that one letter changes, so every character keeps its place. A word is whole when no letter stands right
/// before or after it, so "gods", "godly", "godhead", "good" and "GOD" stay as written.
enum GodRule {
    /// Plain words: a title, a note or a word under a chord.
    static func text(_ text: String) -> String {
        guard text.contains("god") else { return text }
        var chars = Array(text)
        capitalize(&chars, visible: Array(chars.indices))
        return String(chars)
    }

    /// A chart in ChordPro: lyric lines (read with the [chords] taken out, so go[D]d is found) and the title, subtitle and comment directives.
    /// Every other directive, section labels, # lines and links stay as written.
    static func chart(_ chordPro: String) -> String {
        guard chordPro.contains("god") else { return chordPro }
        let lines = chordPro.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.map { line -> String in
            guard line.contains("god") else { return String(line) }
            var chars = Array(line)
            let trimmed = line.drop { $0 == " " || $0 == "\t" }
            if trimmed.hasPrefix("#") { return String(line) }
            if trimmed.hasPrefix("{") {
                guard let colon = chars.firstIndex(of: ":"),
                      textDirectives.contains(String(chars[..<colon].filter { $0 != "{" && $0 != " " && $0 != "\t" }).lowercased()) else { return String(line) }
                capitalize(&chars, visible: Array((colon + 1)..<chars.count))
            } else {
                capitalize(&chars, visible: lyricPositions(chars))
            }
            return String(chars)
        }.joined(separator: "\n")
    }

    private static let textDirectives: Set<String> = ["title", "t", "subtitle", "st", "comment", "c", "ci", "cb", "comment_italic", "comment_box"]

    /// The places of a lyric line that are words: everything outside a closed [chord].
    private static func lyricPositions(_ chars: [Character]) -> [Int] {
        var out: [Int] = []
        var i = 0
        while i < chars.count {
            if chars[i] == "[", let close = chars[(i + 1)...].firstIndex(of: "]") { i = close + 1; continue }
            out.append(i); i += 1
        }
        return out
    }

    /// Capitalizes each whole-word "god" among the characters at `visible`, which are read as one run.
    private static func capitalize(_ chars: inout [Character], visible: [Int]) {
        var i = 0
        while i + 2 < visible.count {
            if chars[visible[i]] == "g", chars[visible[i + 1]] == "o", chars[visible[i + 2]] == "d",
               i == 0 || !chars[visible[i - 1]].isLetter,
               i + 3 >= visible.count || !chars[visible[i + 3]].isLetter {
                chars[visible[i]] = "G"
                i += 3
            } else { i += 1 }
        }
    }
}
