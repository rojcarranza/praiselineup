import Foundation

/// What a person tunes. Acoustic and electric guitar share their strings and differ only in the headstock drawn for them, which
/// the instrument picker adds later; Chromatic (any note) is added with it.
enum TunerInstrument: String, CaseIterable, Equatable {
    case guitar, bass4, bass5, ukulele
}

/// One way to tune an instrument: its open strings as MIDI note numbers (A4 = 69), in the order they are played from the
/// first string of the headstock list. A ukulele's high G comes first, so the order is not always low to high.
struct Tuning: Equatable, Identifiable {
    let id: String
    let instrument: TunerInstrument
    let name: String
    let notes: [Int]

    var stringCount: Int { notes.count }
    var lowest: Int { notes.min() ?? 40 }
    var highest: Int { notes.max() ?? 64 }

    /// The detector's search range, a major third either side of the open strings, so a string far out of tune is still heard
    /// but the range holds no pitch beyond the instrument.
    func searchRange(a4: Double) -> ClosedRange<Double> {
        Self.frequency(midi: lowest, a4: a4) / 1.25 ... Self.frequency(midi: highest, a4: a4) * 1.25
    }

    /// Strings below about 60 Hz (a bass's low E and B) need a window of 4,096 samples to show two periods to YIN.
    var windowSize: Int { Self.frequency(midi: lowest, a4: 440) < 60 ? 4_096 : PitchDetector.windowSize }
    /// Samples between windows: a reading about every 11 ms at 48 kHz.
    static let hop = 512

    func frequency(ofString index: Int, a4: Double) -> Double { Self.frequency(midi: notes[index], a4: a4) }

    func noteName(ofString index: Int) -> String { KeyNames.name(pitchClass: notes[index]) }
    func octave(ofString index: Int) -> Int { notes[index] / 12 - 1 }

    static func frequency(midi: Int, a4: Double) -> Double { a4 * pow(2, Double(midi - 69) / 12) }
}

extension Tuning {
    static let guitarStandard = Tuning(id: "guitar.standard", instrument: .guitar, name: "Standard", notes: [40, 45, 50, 55, 59, 64])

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
    static func standard(for instrument: TunerInstrument) -> Tuning { tunings(for: instrument)[0] }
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
}
