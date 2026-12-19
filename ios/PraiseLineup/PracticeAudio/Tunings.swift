import Foundation

/// What a person tunes. Acoustic and electric guitar share their strings and tunings (`.guitar`) and differ only in the headstock drawn
/// for them (`TunerKind`); Chromatic has no strings and names any note.
enum TunerInstrument: String, CaseIterable, Equatable {
    case guitar, bass4, bass5, ukulele, chromatic
}

/// How the pegs sit on a headstock, which the tuner draws: a guitar's 3 and 3 (acoustic), 6 in a line (electric), a bass's 4 or 5 in a line and a ukulele's 2 and 2.
enum HeadstockLayout: String, Equatable {
    case threePlusThree, sixInLine, bass4, bass5, ukulele

    /// Where a string's peg sits, by the string's place in its tuning (low to high; the ukulele's high G first): the left or right of the headstock and
    /// the row from the top. A guitar's 3+3 has strings 1 to 3 on the left and 4 to 6 on the right; 6 in a line and a bass have every peg on the left,
    /// the lowest at the bottom; a ukulele has its C and G on the left and its E and A on the right.
    func peg(ofString index: Int) -> (left: Bool, row: Int) {
        switch self {
        case .threePlusThree: index < 3 ? (true, 2 - index) : (false, index - 3)
        case .sixInLine: (true, 5 - index)
        case .bass4: (true, 3 - index)
        case .bass5: (true, 4 - index)
        case .ukulele: (index < 2, index < 2 ? 1 - index : index - 2)
        }
    }

    var rows: Int {
        switch self {
        case .threePlusThree: 3
        case .sixInLine: 6
        case .bass4: 4
        case .bass5: 5
        case .ukulele: 2
        }
    }
}

/// One row of the instrument picker: acoustic and electric guitar are separate choices with the same strings and tunings.
enum TunerKind: String, CaseIterable, Identifiable, Equatable {
    case acousticGuitar, electricGuitar, bass4, bass5, ukulele, chromatic
    var id: String { rawValue }

    init(instrument: TunerInstrument) {
        switch instrument {
        case .guitar: self = .acousticGuitar
        case .bass4: self = .bass4
        case .bass5: self = .bass5
        case .ukulele: self = .ukulele
        case .chromatic: self = .chromatic
        }
    }

    var instrument: TunerInstrument {
        switch self {
        case .acousticGuitar, .electricGuitar: .guitar
        case .bass4: .bass4
        case .bass5: .bass5
        case .ukulele: .ukulele
        case .chromatic: .chromatic
        }
    }

    var headstock: HeadstockLayout? {
        switch self {
        case .acousticGuitar: .threePlusThree
        case .electricGuitar: .sixInLine
        case .bass4: .bass4
        case .bass5: .bass5
        case .ukulele: .ukulele
        case .chromatic: nil
        }
    }

    var title: String {
        switch self {
        case .acousticGuitar: String(localized: "Guitar, acoustic")
        case .electricGuitar: String(localized: "Guitar, electric")
        case .bass4: String(localized: "Bass, 4 strings")
        case .bass5: String(localized: "Bass, 5 strings")
        case .ukulele: String(localized: "Ukulele")
        case .chromatic: String(localized: "Chromatic")
        }
    }

    /// The tuner a person starts on: what they play under My part. Anything but a bass or a ukulele starts on a guitar, the common case.
    static func starting(for plays: PLPlays) -> TunerKind {
        switch plays {
        case .bass: .bass4
        case .ukulele: .ukulele
        default: .acousticGuitar
        }
    }

    /// The tunings of this instrument; none for Chromatic.
    var tunings: [Tuning] { Tuning.tunings(for: instrument) }
    var standardTuning: Tuning { instrument == .chromatic ? .chromatic : Tuning.standard(for: instrument) }
}

/// What the tuner is set to, kept on the device once a person chooses.
struct TunerChoice: Equatable {
    var kind: TunerKind
    var tuning: Tuning

    private static let kindKey = "tunerKind", tuningKey = "tunerTuning"

    /// nil until the person has chosen; then the tuner starts as they left it. A saved tuning that no longer belongs to the instrument falls back to its standard tuning.
    static func stored(in defaults: UserDefaults = .standard) -> TunerChoice? {
        guard let kind = defaults.string(forKey: kindKey).flatMap(TunerKind.init(rawValue:)) else { return nil }
        let tuning = defaults.string(forKey: tuningKey).flatMap(Tuning.named).flatMap { $0.instrument == kind.instrument ? $0 : nil }
        return TunerChoice(kind: kind, tuning: tuning ?? kind.standardTuning)
    }

    /// A launch that starts from an empty store (tests and pictures) starts on My part's instrument again.
    static func forget(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: kindKey)
        defaults.removeObject(forKey: tuningKey)
    }

    func store(in defaults: UserDefaults = .standard) {
        defaults.set(kind.rawValue, forKey: Self.kindKey)
        defaults.set(tuning.id, forKey: Self.tuningKey)
    }
}

/// One way to tune an instrument: its open strings as MIDI note numbers (A4 = 69), in the order they are played from the
/// first string of the headstock list. A ukulele's high G comes first, so the order is not always low to high.
struct Tuning: Equatable, Identifiable {
    let id: String
    let instrument: TunerInstrument
    let name: String
    let notes: [Int]
    /// `name` in the app's language: the English name is the key of its entry in the strings catalog.
    var displayName: String { String(localized: String.LocalizationValue(name)) }

    var stringCount: Int { notes.count }
    var isChromatic: Bool { instrument == .chromatic }
    var lowest: Int { notes.min() ?? 40 }
    var highest: Int { notes.max() ?? 64 }

    /// The detector's search range, a fifth either side of the open strings, so a string far out of tune is still heard
    /// but the range holds no pitch beyond the instrument.
    func searchRange(a4: Double) -> ClosedRange<Double> {
        if isChromatic { return 60...1_300 }
        return Self.frequency(midi: lowest, a4: a4) / 1.5...Self.frequency(midi: highest, a4: a4) * 1.5
    }

    /// Strings below about 60 Hz (a bass's low E and B) need a window of 4,096 samples to show two periods to YIN.
    var windowSize: Int { !isChromatic && Self.frequency(midi: lowest, a4: 440) < 60 ? 4_096 : PitchDetector.windowSize }
    /// Samples between windows: a reading about every 11 ms at 48 kHz.
    static let hop = 512

    func frequency(ofString index: Int, a4: Double) -> Double { Self.frequency(midi: notes[index], a4: a4) }

    func noteName(ofString index: Int) -> String { KeyNames.name(pitchClass: notes[index]) }
    func octave(ofString index: Int) -> Int { notes[index] / 12 - 1 }

    /// What VoiceOver and the words under the meter call a string: its note when no other string has that note name, else "low" or "high" before it
    /// (a guitar's two E strings), else the note with its octave.
    func pegName(ofString index: Int) -> String {
        let name = noteName(ofString: index)
        let same = notes.indices.filter { noteName(ofString: $0) == name }
        if same.count == 1 { return name }
        if same.count == 2 { return same.first == index ? String(localized: "low \(name)") : String(localized: "high \(name)") }
        return "\(name)\(octave(ofString: index))"
    }

    static func frequency(midi: Int, a4: Double) -> Double { a4 * pow(2, Double(midi - 69) / 12) }
}

extension Tuning {
    static let guitarStandard = Tuning(id: "guitar.standard", instrument: .guitar, name: "Standard", notes: [40, 45, 50, 55, 59, 64])

    /// Names any note, with no strings: the cents are measured against the nearest note.
    static let chromatic = Tuning(id: "chromatic", instrument: .chromatic, name: String(localized: "Any note"), notes: [])

    /// Every tuning of the plan's fixed list, the first of each instrument being its standard tuning.
    static let catalog: [Tuning] = [
        guitarStandard,
        Tuning(id: "guitar.dropD", instrument: .guitar, name: "Drop D", notes: [38, 45, 50, 55, 59, 64]),
        Tuning(id: "guitar.halfDown", instrument: .guitar, name: "Half step down", notes: [39, 44, 49, 54, 58, 63]),
        Tuning(id: "guitar.wholeDown", instrument: .guitar, name: "Whole step down", notes: [38, 43, 48, 53, 57, 62]),
        Tuning(id: "guitar.dadgad", instrument: .guitar, name: "DADGAD", notes: [38, 45, 50, 55, 57, 62]),
        Tuning(id: "guitar.openD", instrument: .guitar, name: "Open D", notes: [38, 45, 50, 54, 57, 62]),
        Tuning(id: "guitar.openG", instrument: .guitar, name: "Open G", notes: [38, 43, 50, 55, 59, 62]),
        Tuning(id: "bass4.standard", instrument: .bass4, name: "Standard", notes: [28, 33, 38, 43]),
        Tuning(id: "bass4.dropD", instrument: .bass4, name: "Drop D", notes: [26, 33, 38, 43]),
        Tuning(id: "bass4.halfDown", instrument: .bass4, name: "Half step down", notes: [27, 32, 37, 42]),
        Tuning(id: "bass5.standard", instrument: .bass5, name: "Standard", notes: [23, 28, 33, 38, 43]),
        Tuning(id: "ukulele.standard", instrument: .ukulele, name: "Standard (high G)", notes: [67, 60, 64, 69]),
        Tuning(id: "ukulele.lowG", instrument: .ukulele, name: "Low G", notes: [55, 60, 64, 69]),
    ]

    static func tunings(for instrument: TunerInstrument) -> [Tuning] { catalog.filter { $0.instrument == instrument } }
    static func standard(for instrument: TunerInstrument) -> Tuning { instrument == .chromatic ? chromatic : tunings(for: instrument)[0] }
    static func named(_ id: String) -> Tuning? { catalog.first { $0.id == id } }
}

/// The tuner's reference pitch: what A4 is. Pianos and organs are sometimes tuned a little off 440 Hz, so it is a setting,
/// kept on the device, from 430 to 450 Hz.
enum TunerReference {
    static let range = 430.0...450.0
    static let standard = 440.0
    private static let key = "tunerReferenceA"

    static func clamped(_ hertz: Double) -> Double { min(max(hertz.rounded(), range.lowerBound), range.upperBound) }

    static func stored(in defaults: UserDefaults = .standard) -> Double {
        let saved = defaults.double(forKey: key)
        return saved == 0 ? standard : clamped(saved)
    }

    static func store(_ hertz: Double, in defaults: UserDefaults = .standard) { defaults.set(clamped(hertz), forKey: key) }

    static func forget(in defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}
