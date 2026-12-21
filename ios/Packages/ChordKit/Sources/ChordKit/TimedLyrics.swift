import Foundation

/// The lyrics of a recording with the second each sung line starts (LRC text, as LRCLIB serves it): "[01:07.01]God in three Persons".
public struct TimedLyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var start: TimeInterval
        public var text: String

        public init(start: TimeInterval, text: String) {
            self.start = start
            self.text = text
        }
    }

    /// One sung word and the second it is guessed to start, with its letters only, lower case ("you've" is "youve").
    public struct Word: Equatable, Sendable {
        public var text: String
        public var start: TimeInterval
    }

    /// In time order. A line with no words ("[01:12.00]") is kept: it says where the line before it ends.
    public private(set) var lines: [Line]

    /// nil when the text holds no timed line. Reads "[mm:ss.xx]" and "[mm:ss]", several stamps on one line and an `[offset:ms]` tag; other tags are skipped.
    public init?(lrc: String) {
        var out: [Line] = []
        var offset: TimeInterval = 0
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var stamps: [TimeInterval] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let time = Self.stamp(tag) {
                    stamps.append(time)
                } else if tag.lowercased().hasPrefix("offset:"), let ms = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    offset = ms / 1000
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for time in stamps { out.append(Line(start: time, text: text)) }
        }
        // LRC's offset tag shifts every line: a positive value makes the lyrics come sooner.
        out = out.map { Line(start: max($0.start - offset, 0), text: $0.text) }.sorted { $0.start < $1.start }
        guard out.contains(where: { !Self.words(in: $0.text).isEmpty }) else { return nil }
        lines = out
    }

    private static func stamp(_ tag: Substring) -> TimeInterval? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Double(parts[1]), minutes >= 0, seconds >= 0, seconds < 60 else { return nil }
        return Double(minutes) * 60 + seconds
    }

    /// The words of `text` as `Word.text` is spelled: letters only, lower case; a piece with no letter is no word.
    public static func words(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }.map { $0.filter(\.isLetter) }.filter { !$0.isEmpty }
    }

    /// How long one sung syllable lasts in this recording: the middle of what each line's time to the next line comes to a syllable. A slow
    /// hymn gives most of a second, a driving song a third; 0.42 s when too few lines to tell.
    var secondsPerSyllable: Double {
        var per: [Double] = []
        for (i, line) in lines.enumerated() where i + 1 < lines.count {
            let words = Self.words(in: line.text)
            let syllables = words.map { max(BeatGuess.syllables(in: $0, endsWord: true), 1) }.reduce(0, +)
            if syllables >= 3 { per.append((lines[i + 1].start - line.start) / Double(syllables)) }
        }
        guard per.count >= 3 else { return 0.42 }
        per.sort()
        return min(max(per[per.count / 2], 0.25), 0.9)
    }

    /// Every sung word with a guessed start. A line only says when its first word starts, so the rest are spread over the time the line
    /// is sung, in proportion to their syllables. A line followed by a long gap (an instrumental) is not spread over the gap: it is sung
    /// in the time its syllables take at this recording's pace.
    public var words: [Word] {
        var out: [Word] = []
        let pace = secondsPerSyllable
        for (i, line) in lines.enumerated() {
            let words = Self.words(in: line.text)
            guard !words.isEmpty else { continue }
            let weights = words.map { max(BeatGuess.syllables(in: $0, endsWord: true), 1) }
            let total = weights.reduce(0, +)
            let next = i + 1 < lines.count ? lines[i + 1].start : line.start + 4
            let sung = min(next - line.start, Double(total) * pace)
            var before = 0
            for (word, weight) in zip(words, weights) {
                out.append(Word(text: word, start: line.start + sung * Double(before) / Double(total)))
                before += weight
            }
        }
        return out
    }
}
