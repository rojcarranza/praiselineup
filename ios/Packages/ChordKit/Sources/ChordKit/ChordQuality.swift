import Foundation

/// One note of a chord, counted from its root: semitones above the root (a ninth is 14) and letter steps (a ninth is 1), so a keyboard can
/// spell it: B♭ in C7, never A♯.
public struct ChordTone: Hashable, Sendable {
    public var semitones: Int
    public var letters: Int
}

/// What a chart's quality text ("m7", "maj9", "7(♭9)", "sus", "6/9", "Δ") means: the notes of the chord, the ones a player may leave out and
/// whether its third is minor. It reads brackets, the long and short words for a triad, the number and the alterations, so every spelling
/// of a chord reads as the same notes. The text itself stays as the chart wrote it.
public struct ChordQuality: Hashable, Sendable {
    /// Root first, then third (or the suspended note), fifth, sixth, seventh, ninth, eleventh and thirteenth.
    public var tones: [ChordTone]
    /// Pitch classes above the root a player may leave out: the fifth of a seventh chord, the root of a ninth.
    var optional: Set<Int>
    public var isMinor: Bool
    /// The chord's number when it is a seventh, ninth, eleventh or thirteenth chord, else 0. A keyboard drops the third of an 11 and the
    /// eleventh of a 13, as players do.
    var extensionNumber: Int
    var hasMajorThird: Bool

    public var pitchClasses: Set<Int> { Set(tones.map { $0.semitones % 12 }) }
    /// The pitch classes a fingering must sound.
    public var required: Set<Int> { pitchClasses.subtracting(optional) }
    /// The pitch class that tells a chord's family apart: its third, or the note a suspension puts there.
    public var thirdSlot: Int? { [4, 3, 5, 2].first(where: pitchClasses.contains) }
    /// The keys a keyboard plays: the third of an 11 and the eleventh of a 13 are left out.
    public var keyboardTones: [ChordTone] {
        tones.filter { tone in
            if extensionNumber == 11 && hasMajorThird && tone.letters == 2 { return false }
            if extensionNumber == 13 && tone.letters == 3 && tone.semitones > 12 { return false }
            return true
        }
    }

    /// "Δ7" becomes "maj7", a bare "Δ" becomes "maj7" and "ma7" becomes "maj7"; "madd9" stays as it is.
    private static func wordsForSymbols(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        while i < chars.count {
            let next = i + 1 < chars.count ? chars[i + 1] : nil
            if chars[i] == "Δ" {
                out += next?.isNumber == true ? "maj" : "maj7"
            } else if chars[i] == "m", chars[safe: i + 1] == "a", chars[safe: i + 2]?.isNumber == true {
                out += "maj"
                i += 1
            } else {
                out.append(chars[i])
            }
            i += 1
        }
        return out
    }

    /// The notes of a quality, or nil when the text is not one this reader knows.
    public static func read(_ text: String) -> ChordQuality? {
        var s = text.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
            .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "♭", with: "b").replacingOccurrences(of: "♯", with: "#")
            .replacingOccurrences(of: "△", with: "Δ")
            .replacingOccurrences(of: "ø7", with: "m7b5").replacingOccurrences(of: "ø", with: "m7b5")
            .replacingOccurrences(of: "°", with: "dim")
        if s.hasPrefix("-") { s = "m" + s.dropFirst() }
        s = Self.wordsForSymbols(s).replacingOccurrences(of: "Maj", with: "maj").replacingOccurrences(of: "MAJ", with: "maj")
            .replacingOccurrences(of: "M", with: "maj")
            .replacingOccurrences(of: "min", with: "m").replacingOccurrences(of: "mi", with: "m")
            .replacingOccurrences(of: "dom", with: "")

        var minor = false
        var majorMark = false
        var dim = false
        var aug = false
        var sus2 = false
        var sus4 = false
        var noThird = false
        var power = false
        var number = 0
        var six = false
        var addNinth = false
        var addEleventh = false
        var addThirteenth = false
        var flat5 = false
        var sharp5 = false
        var flat9 = false
        var sharp9 = false
        var sharp11 = false
        var flat13 = false
        let tokens = [
            "sus2", "sus4", "sus", "add11", "add13", "add9", "add6", "add4", "add2", "no3", "maj", "dim", "aug", "m", "+",
            "b13", "b5", "#5", "b9", "#9", "#11", "13", "11", "69", "9", "7", "6", "5", "4", "2",
        ]
        var rest = Substring(s)
        while !rest.isEmpty {
            guard let token = tokens.first(where: { rest.hasPrefix($0) }) else { return nil }
            rest = rest.dropFirst(token.count)
            switch token {
            case "sus2", "2": sus2 = true
            case "sus4", "sus", "4": sus4 = true
            case "add11", "add4": addEleventh = true
            case "add13": addThirteenth = true
            case "add9", "add2": addNinth = true
            case "add6", "6": six = true
            case "no3", "5": if token == "no3" { noThird = true } else { power = true }
            case "maj": majorMark = true
            case "dim": dim = true
            case "aug": aug = true
            case "+":
                aug = true
                if rest.hasPrefix("5") { rest = rest.dropFirst() }
            case "m": minor = true
            case "b13": flat13 = true
            case "b5": flat5 = true
            case "#5": sharp5 = true
            case "b9": flat9 = true
            case "#9": sharp9 = true
            case "#11": sharp11 = true
            case "69":
                six = true
                addNinth = true
            case "7", "9", "11", "13": number = max(number, Int(token)!)
            default: return nil
            }
        }
        // A seventh chord with an added fourth is an eleventh chord.
        if addEleventh && number >= 7 { number = max(number, 11) }
        if addThirteenth && number >= 7 { number = max(number, 13) }

        var tones = [ChordTone(semitones: 0, letters: 0)]
        let hasThird = !(noThird || power) && !sus2 && !sus4
        if sus2 { tones.append(ChordTone(semitones: 2, letters: 1)) }
        if sus4 { tones.append(ChordTone(semitones: 5, letters: 3)) }
        if hasThird { tones.append(ChordTone(semitones: minor || dim ? 3 : 4, letters: 2)) }
        let fifthAltered = dim || flat5 || aug || sharp5
        tones.append(ChordTone(semitones: dim || flat5 ? 6 : aug || sharp5 ? 8 : 7, letters: 4))
        if six { tones.append(ChordTone(semitones: 9, letters: 5)) }
        if number >= 7 { tones.append(ChordTone(semitones: majorMark ? 11 : dim ? 9 : 10, letters: 6)) }
        if number >= 9 || addNinth || flat9 || sharp9 {
            tones.append(ChordTone(semitones: flat9 ? 13 : sharp9 ? 15 : 14, letters: 1))
        }
        if number >= 11 || addEleventh || sharp11 { tones.append(ChordTone(semitones: sharp11 ? 18 : 17, letters: 3)) }
        if number >= 13 || addThirteenth || flat13 { tones.append(ChordTone(semitones: flat13 ? 20 : 21, letters: 5)) }

        var optional = Set<Int>()
        let beyondTriad =
            tones.contains { $0.letters >= 5 || $0.letters == 3 && $0.semitones > 12 || $0.letters == 1 && $0.semitones > 12 }
            || number >= 7
        if !fifthAltered && beyondTriad { optional.insert(7) }
        if number >= 9 || (six && addNinth) || flat9 || sharp9 || sharp11 { optional.insert(0) }
        if number >= 11 || (sharp11 && number >= 9) { optional.insert(2) }
        if number >= 13 { optional.insert(5) }
        if number == 11 && hasThird && !minor { optional.insert(4) }

        return ChordQuality(
            tones: tones, optional: optional, isMinor: minor, extensionNumber: number,
            hasMajorThird: hasThird && !minor && !dim)
    }
}

/// The chord kinds the app has a name for, in the order a lookup tries them.
public enum ChordKinds: Sendable {
    /// The suffix chords-db files its fingerings under (nil where it has none), and the symbol that shows the kind's name.
    public static let all: [(suffix: String?, symbol: String)] = [
        ("major", ""), ("minor", "m"), ("5", "5"), ("sus4", "sus4"), ("sus2", "sus2"), ("sus2sus4", "sus2sus4"),
        ("add9", "add9"), ("madd9", "madd9"), ("add11", "add4"), (nil, "madd4"),
        ("6", "6"), ("m6", "m6"), ("69", "69"), ("m69", "m69"),
        ("7", "7"), ("maj7", "maj7"), ("m7", "m7"), ("mmaj7", "mmaj7"),
        ("dim", "dim"), ("dim7", "dim7"), ("m7b5", "m7b5"), ("aug", "aug"), ("alt", "(b5)"),
        ("7sus4", "7sus4"), (nil, "7sus2"), ("aug7", "aug7"), ("7b5", "7b5"), ("7b9", "7b9"), ("7#9", "7#9"), (nil, "7#11"),
        ("9", "9"), ("maj9", "maj9"), ("m9", "m9"), (nil, "9sus4"), ("11", "11"), ("m11", "m11"),
        ("13", "13"), ("maj13", "maj13"), (nil, "m13"), (nil, "maj7#11"), ("maj7#5", "maj7#5"), ("maj7b5", "maj7b5"),
        ("maj11", "maj11"), ("mmaj9", "mmaj9"), ("mmaj11", "mmaj11"), ("mmaj7b5", "mmaj7b5"),
        ("aug9", "aug9"), ("9b5", "9b5"), ("9#11", "9#11"), ("maj7sus2", "maj7sus2"),
    ]

    public struct Kind: Sendable {
        public var suffix: String?
        public var symbol: String
        public var quality: ChordQuality

        public init(suffix: String? = nil, symbol: String, quality: ChordQuality) {
            self.suffix = suffix
            self.symbol = symbol
            self.quality = quality
        }
    }

    public static let kinds: [Kind] = all.map { Kind(suffix: $0.suffix, symbol: $0.symbol, quality: ChordQuality.read($0.symbol)!) }

    /// The kind whose notes are exactly a quality's, if the app has a name for it.
    public static func kind(of quality: ChordQuality) -> Kind? {
        kinds.first { $0.quality.pitchClasses == quality.pitchClasses }
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
