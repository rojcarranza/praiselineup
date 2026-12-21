import Foundation

/// What the metronome plays: the new click, or a drum beat (kick, snare, hi-hat) in a normal or a soft version.
public enum MetronomeSound: String, CaseIterable, Identifiable, Sendable {
    case click, drums, soft
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .click: "Click"
        case .drums: "Drum beat"
        case .soft: "Soft drum beat"
        }
    }
}

/// A time signature as the metronome counts it. The tempo counts the note under the line, the beat you tap your foot to: the quarter note in 4/4, 3/4 and 2/4,
/// the half note in 2/2 and 3/2, and the dotted quarter in compound time (6/8, 9/8, 12/8), so 6/8 is two big beats a bar,
/// each split into three eighth notes.
public struct Meter: Equatable, Sendable {
    var numerator: Int
    var denominator: Int

    public init(time: String) {
        let parts = time.split(separator: "/").compactMap { Int($0) }
        numerator = max(parts.first ?? 4, 1)
        denominator = parts.count > 1 ? max(parts[1], 1) : 4
    }

    var isCompound: Bool { denominator == 8 && numerator >= 6 && numerator % 3 == 0 }
    /// Beats the tempo counts in a bar.
    public var beatsPerBar: Int { isCompound ? numerator / 3 : numerator }
    /// Beat lights in a bar: one for each number over the line, so 6/8 keeps six.
    public var lights: Int { numerator }
    /// Every how many lights a bigger one is drawn: 1 and 4 in 6/8, only the first elsewhere.
    public var lightGroup: Int { isCompound ? 3 : 0 }

    /// How many steps a beat is cut into for `sound`: the click plays the beat itself (in compound time every eighth),
    /// a drum beat plays eighth notes.
    func ticksPerBeat(for sound: MetronomeSound) -> Int { isCompound ? 3 : sound == .click ? 1 : 2 }
    func ticksPerBar(for sound: MetronomeSound) -> Int { beatsPerBar * ticksPerBeat(for: sound) }
    /// The beat light that shows while step `tick` of the bar sounds.
    public func light(tick: Int, sound: MetronomeSound) -> Int { isCompound ? tick : tick / ticksPerBeat(for: sound) }
}

/// One sound in a pattern and how loud it is next to the others.
public struct Hit: Equatable, Sendable {
    public var voice: DrumKit.Voice
    var gain: Float
}

/// The hits at each step of a bar, for a sound in a time signature. Tables only; the player places them on the audio clock.
public struct MetronomePattern: Equatable, Sendable {
    public var sound: MetronomeSound = .click
    public var meter = Meter(time: "4/4")

    /// How much quieter than full the loudest sum of hits plays: drum hits ring over each other, so at the fastest tempos they add up
    /// past the click's peak. Chosen so no sound reaches full scale at any tempo (checked by the tests), and a click in simple time, which never overlaps itself, stays at full.
    var headroom: Float { sound == .click ? (meter.isCompound ? 0.9 : 1) : 0.85 }

    /// The hits at step `tick` of a bar of the song.
    public func hits(tick: Int) -> [Hit] {
        let compound = meter.isCompound
        switch sound {
        case .click:
            let voice: DrumKit.Voice = tick == 0 ? .clickAccent : .clickBeat
            // In compound time the click sounds every eighth, softer between the big beats.
            return [Hit(voice: voice, gain: compound && tick % 3 != 0 ? 0.75 : 1)]
        case .drums, .soft:
            let soft = sound == .soft
            let on = compound ? tick % 3 == 0 : tick % 2 == 0
            let kick = Hit(voice: .kick, gain: soft ? 0.55 : 0.68)
            var backbeat: Hit { soft ? Hit(voice: .side, gain: 1) : Hit(voice: .snare, gain: meter.numerator == 3 ? 0.6 : 0.75) }
            let timekeeper = Hit(voice: soft ? .shaker : .hat, gain: soft ? (on ? 0.5 : 0.34) : (on ? 0.32 : 0.22))
            var out: [Hit] = []
            if compound {
                if tick == 0 { out.append(kick) }
                if tick % 6 == 3 { out.append(backbeat) }
            } else if on {
                let beat = tick / 2
                // The kick on 1, and on 3 in four; the backbeat on 2 and 4, and on 2 and 3 in three.
                if beat == 0 || (meter.numerator == 4 && beat == 2) { out.append(kick) }
                let isBackbeat = meter.numerator == 3 ? beat == 1 || beat == 2 : beat % 2 == 1
                if isBackbeat { out.append(backbeat) }
            }
            out.append(timekeeper)
            return out
        }
    }

    /// The count-in: drumsticks on every beat of the bar, the first a little louder, for every sound, so the band hears
    /// the song's meter counted before the beat starts. The click steps once a beat in simple time, a drum beat twice (eighths).
    func countInHits(tick: Int) -> [Hit] {
        let onBeat = meter.isCompound || sound == .click || tick % 2 == 0
        return onBeat ? [Hit(voice: .sticks, gain: tick == 0 ? 0.7 : 0.5)] : []
    }
}
