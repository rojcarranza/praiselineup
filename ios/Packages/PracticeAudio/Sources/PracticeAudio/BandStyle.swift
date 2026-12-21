import Foundation

/// The feel the band plays (PLS-489): a table of drum hits and bass steps for each step of a bar, as `MetronomePattern` is a table for the click.
/// A step is an eighth note, or in compound time (6/8, 9/8, 12/8) a third of the big beat. Tables only: the arranger places them on the chords.
public enum BandStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case straight, ballad, waltz, compound
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .straight: String(localized: "Straight 8ths")
        case .ballad: String(localized: "Ballad")
        case .waltz: String(localized: "Waltz")
        case .compound: String(localized: "6/8")
        }
    }

    /// The styles that fit a time signature, the first being the one the band starts with. Straight 8ths and Ballad fit every meter that is not compound and not in threes over quarter notes (4/4, 2/2, 3/2, 2/4); the rest have one.
    public static func choices(for meter: Meter, bpm: Int) -> [BandStyle] {
        if meter.isCompound { return [.compound] }
        if meter.denominator == 4, meter.numerator % 3 == 0 { return [.waltz] }
        return bpm < 80 ? [.ballad, .straight] : [.straight, .ballad]
    }

    /// This style when it fits `meter`, else the first style that does: a song moved from 4/4 to 6/8 does not keep a straight feel.
    public func fitted(to meter: Meter, bpm: Int) -> BandStyle {
        let fits = Self.choices(for: meter, bpm: bpm)
        return fits.contains(self) ? self : fits[0]
    }

    /// How a bass note sits on its step.
    public enum BassStep { case root, fifth }

    /// The bass played at step `tick` of a bar (its first step is 0), when the style plays one there. The chord's first step always sounds its root as well.
    public func bass(tick: Int, meter: Meter) -> BassStep? {
        let beat = tick / ticksPerBeat(meter)
        let sub = tick % ticksPerBeat(meter)
        switch self {
        case .straight: return .root
        case .ballad: return sub == 0 && beat == 0 ? .root : sub == 0 && beat == 2 ? .fifth : nil
        case .waltz: return sub == 0 && beat % 3 == 0 ? .root : sub == 0 && beat % 3 == 2 ? .fifth : nil
        case .compound: return sub == 0 && beat % 2 == 0 ? .root : sub == 0 ? .fifth : nil
        }
    }

    /// Steps in a beat: three in compound time, else two.
    func ticksPerBeat(_ meter: Meter) -> Int { meter.isCompound ? 3 : 2 }

    /// The drums at step `tick` of a bar. `fill` is the bar's closing fill: it plays on the bar's last beat.
    public func drums(tick: Int, meter: Meter, fill: Bool) -> [Hit] {
        let per = ticksPerBeat(meter)
        let beat = tick / per
        let sub = tick % per
        let beats = meter.beatsPerBar
        var out: [Hit] = []
        switch self {
        case .straight:
            if beat == 0 && sub == 0 || beats >= 4 && beat == 2 && sub == 0 { out.append(Hit(voice: .kick, gain: 0.68)) }
            if beats == 4 && beat == 2 && sub == 1 { out.append(Hit(voice: .kick, gain: 0.5)) }
            if beat % 2 == 1 && sub == 0 { out.append(Hit(voice: .snare, gain: 0.75)) }
            out.append(Hit(voice: .hat, gain: sub == 0 ? 0.32 : 0.22))
        case .ballad:
            if beat == 0 && sub == 0 { out.append(Hit(voice: .kick, gain: 0.6)) }
            if beats >= 4 && beat == 2 && sub == 1 { out.append(Hit(voice: .kick, gain: 0.45)) }
            if beat % 2 == 1 && sub == 0 { out.append(Hit(voice: .side, gain: 0.9)) }
            out.append(Hit(voice: .shaker, gain: sub == 0 ? 0.5 : 0.34))
        case .waltz:
            let inBar = beat % 3
            if inBar == 0 && sub == 0 { out.append(Hit(voice: .kick, gain: 0.68)) }
            if inBar > 0 && sub == 0 { out.append(Hit(voice: .snare, gain: 0.55)) }
            out.append(Hit(voice: .hat, gain: sub == 0 ? 0.32 : 0.22))
        case .compound:
            if beat % 2 == 0 && sub == 0 { out.append(Hit(voice: .kick, gain: 0.68)) }
            if beat % 2 == 1 && sub == 0 { out.append(Hit(voice: .snare, gain: 0.75)) }
            out.append(Hit(voice: .hat, gain: sub == 0 ? 0.32 : 0.22))
        }
        if fill, beat == beats - 1 {
            // A short roll on the bar's last beat: the snare on its eighths, rising.
            let gains: [Float] = meter.isCompound ? [0.45, 0.55, 0.7] : [0.5, 0.75]
            out.removeAll { $0.voice == .snare || $0.voice == .side }
            out.append(Hit(voice: .snare, gain: gains[sub]))
        }
        return out
    }
}
