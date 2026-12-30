import ChordKit
import Domain
import Foundation

/// A song made up from the parts a song can have, for the checks that open, save and read back every form of one (`SongRoundTrip`, and
/// `proofs/cases/app/Sources/SongFileCases` for files). The parts come from the lists the app itself reads: every header line of
/// `ChordPro.metaDirectives`, every key of `KeyNames` and every chord kind of `ChordKinds`. One added there is in the next run's songs.
/// Only tests and the push check link this target, never the app.
public struct SongForm: Sendable {
    public struct Piece: Hashable, Sendable {
        public var chord: String?
        public var text: String
    }

    public struct Line: Hashable, Sendable {
        public var pieces: [Piece]
        /// A row of bars, "| [G] / / / | [C] / / / |", whose words are its bar lines and held beats.
        public var isBars = false
        public var beats: [Int]?
        public var notes: [String] = []
        public var words: String { pieces.map(\.text).joined() }
        public var chords: [String] { pieces.compactMap(\.chord) }
    }

    public struct Section: Hashable, Sendable {
        /// nil for words under no name.
        public var label: String?
        /// The section's directive, "verse" in `{start_of_verse}`.
        public var kind = "verse"
        /// The section played again here, "Verse 1" in `{chorus: Verse 1}`: it has no lines of its own.
        public var repeatOf: String?
        public var notes: [String] = []
        public var lines: [Line] = []
    }

    /// A header line, by the name `ChordPro.metaDirectives` reads it under.
    public struct Header: Hashable, Sendable {
        public var name: String
        public var value: String
    }

    public var number: Int
    public var headers: [Header]
    /// Each singer's key as the file writes it, and the app's name for it.
    public var singers: [(name: String, key: String, shown: String)] = []
    public var tags: [String] = []
    public var order: [String]?
    public var sections: [Section]

    /// The key as the header writes it.
    public var key: String { value("key")! }
    public var title: String { value("title")! }
    public func value(_ name: String) -> String? { headers.first { $0.name == name }?.value }

    // MARK: The forms

    public static let seed: UInt64 = 20_261_230
    /// The names of the header lines the app reads, each once.
    public static let headerNames = Set(ChordPro.metaDirectives.values).sorted()
    /// Every key under each name a file gives it: "D♭", "Db" and "C#", "C♯m" and "Dbm".
    public static let keys: [String] = keyNames.flatMap(\.written)
    /// Each key the app shows with the names a file gives it, the app's own first.
    private static let keyNames: [(shown: String, written: [String])] = (KeyNames.all + KeyNames.minor).map { key in
        let (note, mode) = Note.parse(key)!
        let others = NoteLetter.allCases.flatMap { letter in (-1...1).map { Note(letter: letter, accidental: $0) } }
            .filter { $0.pitchClass == note.pitchClass && $0 != note && $0.simplified == $0 }
        let written = [key] + (note.accidental == 0 ? [] : [note.name(ascii: true) + mode]) + others.map { $0.name(ascii: true) + mode }
        return (key, written)
    }

    /// Enough songs that each header line, key name and chord kind has a song that is sure to hold it.
    public static func all(count: Int = max(headerNames.count, keys.count, ChordKinds.all.count)) -> [SongForm] {
        var random = SeededRandom(state: seed)
        return (0..<count).map { SongForm(number: $0, random: &random) }
    }

    private static let words = [
        "morning", "river", "gladly", "harbour", "lantern", "over", "winter", "field", "stone", "singing", "carry", "evening", "bright", "we're", "waarheen",
        "été", "mountain", "until", "gathered", "and", "the", "I", "find", "flowing", "naïve", "ooit", "yes,", "oh!", "well-known", "never",
    ]
    private static let labels: [(label: String, kind: String)] = [
        ("Verse 1", "verse"), ("Chorus", "chorus"), ("Verse 2", "verse"), ("Bridge", "bridge"), ("Intro", "intro"), ("Outro", "outro"),
    ]

    private init(number: Int, random: inout SeededRandom) {
        self.number = number
        let key = Self.keys[number % Self.keys.count]
        func phrase(_ count: Int, _ random: inout SeededRandom) -> String {
            (0..<count).map { _ in Self.words.randomElement(using: &random)! }.joined(separator: " ")
        }
        headers = [Header(name: "title", value: "Song \(number) \(phrase(2, &random))"), Header(name: "key", value: key)]
        let sure = Self.headerNames[number % Self.headerNames.count]
        for name in Self.headerNames where name != "title" && name != "key" && (name == sure || Bool.random(using: &random)) {
            let value =
                switch name {
                case "artist", "composer", "lyricist": ["Jane Writer", "John Poet", "Anna Visser, Sam Mulder"].randomElement(using: &random)! + " \(name)"
                case "copyright": "© 2024 Example Music \(number)"
                case "ccli": "\(1_000_000 + number)"
                case "original_key": Self.keys.filter { KeyNames.isMinor($0) == KeyNames.isMinor(key) }.randomElement(using: &random)!
                case "tempo": ["72", "104", "68.5", "ca. 80"].randomElement(using: &random)!
                case "time": ["3/4", "4/4", "6/8", "5/4"].randomElement(using: &random)!
                default: "\(name) \(phrase(2, &random))"
                }
            headers.append(Header(name: name, value: value))
        }
        if Bool.random(using: &random) {
            let sung = [("Anna Visser", Self.keys.filter { KeyNames.isMinor($0) == KeyNames.isMinor(key) }.randomElement(using: &random)!), ("Ruth", key)]
            singers = sung.map { name, key in (name, key, Self.keyNames.first { $0.written.contains(key) }!.shown) }
        }
        if Bool.random(using: &random) { tags = ["Communion", "Fast"] }

        let tonic = Note.parse(key)!.note
        func chord(_ index: Int, _ random: inout SeededRandom) -> String {
            let degree = [0, 2, 4, 5, 7, 9, 11, 1, 3, 6, 8, 10].randomElement(using: &random)!
            let steps = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6][degree]
            let root = Transposition(letterSteps: steps, semitones: degree).apply(tonic)
            let isASCII = Bool.random(using: &random)
            var name = root.name(ascii: isASCII) + ChordKinds.all[index % ChordKinds.all.count].symbol
            switch Int.random(in: 0..<8, using: &random) {
            case 0, 1:
                let third = Transposition(letterSteps: 2, semitones: 4).apply(root)
                name += "/" + third.name(ascii: isASCII)
            case 2: name = "(\(name))"
            case 3: name = "/" + root.name(ascii: isASCII)
            case 4: name = "N.C."
            default: break
            }
            return name
        }
        var made = number * 5
        sections = Self.labels.prefix(Int.random(in: 2...Self.labels.count, using: &random)).map { label, kind in
            let isPlayed = kind == "intro" || kind == "outro"
            let lines = (0..<Int.random(in: 1...3, using: &random)).map { _ -> Line in
                var pieces: [Piece] = []
                if Int.random(in: 0..<(isPlayed ? 2 : 6), using: &random) == 0 {
                    pieces = [Piece(chord: nil, text: "| ")]
                    for _ in 0..<Int.random(in: 2...4, using: &random) {
                        made += 1
                        pieces.append(Piece(chord: chord(made, &random), text: " / / / | "))
                    }
                    pieces[pieces.count - 1].text.removeLast()
                    return Line(pieces: pieces, isBars: true, notes: Self.notes(&random))
                }
                for at in 0..<Int.random(in: 2...4, using: &random) {
                    made += 1
                    let name = chord(made, &random)
                    if isPlayed {
                        pieces.append(Piece(chord: name, text: ""))
                    } else {
                        // Words before the first chord, now and then, and words longer than the chord, so a sheet can print the two in line.
                        if at == 0, Bool.random(using: &random) { pieces.append(Piece(chord: nil, text: phrase(1, &random) + " ")) }
                        var text = phrase(1, &random)
                        while text.count <= name.count { text += " " + phrase(1, &random) }
                        pieces.append(Piece(chord: name, text: text + " "))
                    }
                }
                if !isPlayed { pieces[pieces.count - 1].text.removeLast() }
                var line = Line(pieces: pieces)
                if Int.random(in: 0..<4, using: &random) == 0 { line.beats = pieces.compactMap(\.chord).map { _ in [2, 4].randomElement(using: &random)! } }
                line.notes = Self.notes(&random)
                return line
            }
            let sung = isPlayed || Bool.random(using: &random) ? [] : [Line(pieces: [Piece(chord: nil, text: phrase(4, &random))])]
            return Section(label: label, kind: kind, notes: Self.notes(&random), lines: lines + sung)
        }
        if Bool.random(using: &random) { order = sections.compactMap(\.label) + [sections[0].label!] }
        if Int.random(in: 0..<3, using: &random) == 0 {
            let line = Line(pieces: [Piece(chord: chord(made, &random), text: phrase(5, &random))])
            sections.insert(Section(notes: Self.notes(&random), lines: [line]), at: Int.random(in: 0...sections.count, using: &random))
        }
        for _ in 0..<Int.random(in: 0...3, using: &random) {
            let at = Int.random(in: 1...sections.count, using: &random)
            guard let again = sections[..<at].compactMap(\.label).randomElement(using: &random) else { continue }
            sections.insert(Section(repeatOf: again, notes: Self.notes(&random)), at: at)
        }
    }

    /// No note, one, or two at one place, as a chart with "softly" and "keys only" over the same line has.
    private static func notes(_ random: inout SeededRandom) -> [String] {
        Array(["softly here", "keys only"].shuffled(using: &random).prefix([0, 0, 0, 1, 1, 2].randomElement(using: &random)!))
    }

    // MARK: As text

    /// The song as a ChordPro file.
    public var chordPro: String {
        var out = headers.map { "{\($0.name): \($0.value)}" }
        out += singers.map { "{x_singer_key: \($0.name): \($0.key)}" }
        out += tags.map { "{tag: \($0)}" }
        if let order { out.append("{x_order: \(order.joined(separator: "; "))}") }
        for (at, section) in sections.enumerated() {
            guard let label = section.label else {
                let comments = section.notes.map { "{comment: \($0)}" }
                guard let again = section.repeatOf else {
                    out += [""] + comments + Self.chordPro(section.lines)
                    continue
                }
                let directive = again == "Chorus" && number.isMultiple(of: 2) ? "{chorus}" : "{chorus: \(again)}"
                // Nothing follows the song's last repeat that a comment after it could be about.
                out += [""] + (at == sections.count - 1 && number.isMultiple(of: 2) ? [directive] + comments : comments + [directive])
                continue
            }
            // A comment may stand before the section it is about, as some programs write it.
            let before = number.isMultiple(of: 2) ? section.notes.prefix(1) : []
            func comments(_ notes: ArraySlice<String>) -> [String] { notes.map { "{comment: \($0)}" } }
            out += [""] + comments(before) + ["{start_of_\(section.kind): \(label)}"] + comments(section.notes.dropFirst(before.count))
            out += Self.chordPro(section.lines) + ["{end_of_\(section.kind)}"]
        }
        return out.joined(separator: "\n") + "\n"
    }

    private static func chordPro(_ lines: [Line]) -> [String] {
        lines.flatMap { line in
            [line.pieces.map { ($0.chord.map { "[\($0)]" } ?? "") + $0.text }.joined()]
                + (line.beats.map { ["{x_beats: \($0.map(String.init).joined(separator: " "))}"] } ?? []) + line.notes.map { "{comment: \($0)}" }
        }
    }

    /// The song as a sheet prints it: without the notes, the singers, the tags, the beats and the order, which no sheet has a line for. Words under
    /// no name stand first, since under another section's name they would be that section's.
    public var printed: SongForm {
        var sheet = self
        (sheet.singers, sheet.tags, sheet.order) = ([], [], nil)
        for s in sections.indices {
            sheet.sections[s].notes = []
            for l in sections[s].lines.indices { (sheet.sections[s].lines[l].notes, sheet.sections[s].lines[l].beats) = ([], nil) }
        }
        let isNameless = { (section: Section) in section.label == nil && section.repeatOf == nil }
        sheet.sections = sheet.sections.filter(isNameless) + sheet.sections.filter { !isNameless($0) }
        return sheet
    }

    /// The song as chords above the words, the title on top and a "Key: G" line for each other header line.
    public var chordsAboveWords: String {
        let facts = headers.filter { $0.name != "title" }.map { "\($0.name.replacingOccurrences(of: "_", with: " ").capitalized): \($0.value)" }
        return ([title] + facts + chartAboveWords).joined(separator: "\n") + "\n"
    }

    /// The sections alone, each chord in the column of the word it stands over.
    public var chartAboveWords: [String] {
        sections.flatMap { section -> [String] in
            [""] + [section.label ?? section.repeatOf].compactMap(\.self)
                + section.lines.flatMap { line -> [String] in
                    guard !line.chords.isEmpty else { return [line.words] }
                    guard !line.isBars else { return [line.pieces.map { ($0.chord ?? "") + $0.text }.joined()] }
                    guard !line.words.isEmpty else { return [line.chords.joined(separator: "  ")] }
                    var chords = ""
                    var column = 0
                    for piece in line.pieces {
                        if let chord = piece.chord { chords += String(repeating: " ", count: column - chords.count) + chord }
                        column += piece.text.count
                    }
                    return [chords, line.words]
                }
        }
    }
}

/// SplitMix64: the same songs in every run, on every computer.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(state: UInt64) { self.state = state }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
