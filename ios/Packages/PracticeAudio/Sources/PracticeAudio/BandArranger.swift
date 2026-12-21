import ChordKit
import Foundation

/// Which of the band's players sound.
public struct BandParts: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let drums = BandParts(rawValue: 1)
    public static let bass = BandParts(rawValue: 2)
    public static let pad = BandParts(rawValue: 4)
    public static let all: BandParts = [.drums, .bass, .pad]
}

/// One bass note: its MIDI pitch and how many steps it is held before the next.
public struct BandNote: Equatable, Sendable {
    var midi: Int
    var ticks: Int
}

/// One chord of the pad: its MIDI pitches and how many steps it is held.
public struct BandPad: Equatable, Sendable {
    var midis: [Int]
    var ticks: Int
}

/// What the band plays at one step of the song.
public struct BandStep: Equatable, Sendable {
    public var drums: [Hit] = []
    public var bass: BandNote?
    public var pad: BandPad?
    public var isSilent: Bool { drums.isEmpty && bass == nil && pad == nil }
}

/// Turns a song's chords in time into what the band plays at each step of the click (PLS-489): a style's drum and bass tables laid on the chords,
/// and a pad that holds each chord. Steps count from the first beat after the count-in, in the click's own steps (eighth notes, or in 6/8 a third of
/// the big beat), so the click's clock places everything and the band sounds on the beat the chart lights. Pure: it holds no audio.
public struct BandArranger: Sendable {
    /// The bass lies between E1 and D♯2; a step or a fifth may rise out of it.
    nonisolated static let lowestBass = 28
    /// The pad's voicing lies between E3 and G4.
    nonisolated static let padRange = 52...67

    public let style: BandStyle
    public let meter: Meter
    public let parts: BandParts
    /// Steps in a song beat (a beat light).
    let ticksPerBeat: Int
    /// Steps in a bar.
    let ticksPerBar: Int
    /// The steps of the whole song.
    let totalTicks: Int

    /// One chord as played: where it starts, and the bass and pad under it.
    private struct Span {
        public var start: Int, end: Int
        public var chord: String?
        public var bass: Int?
        /// The bass note of the chord after this one, which a step leads into.
        var nextBass: Int?
    }
    private struct PadSpan { var start: Int, end: Int, midis: [Int] }
    private let spans: [Span]
    private let padSpans: [PadSpan]
    private let fills: Set<Int>

    /// `display` spells the chart's chords for the key the person hears, at capo 0.
    public init(played: [ChordTimeline.Played], display: ChordDisplay, meter: Meter, style: BandStyle, bpm: Int, parts: BandParts = .all) {
        self.meter = meter
        self.style = style.fitted(to: meter, bpm: bpm)
        self.parts = parts
        ticksPerBeat = self.style.ticksPerBeat(meter)
        ticksPerBar = meter.numerator * (meter.isCompound ? 1 : 2)
        let perLight = meter.isCompound ? 1 : 2
        var spans: [Span] = []
        var heldMidis: [Int]?
        var heldPC: Int?
        var pads: [PadSpan] = []
        for chord in played {
            let start = chord.start * perLight
            let end = (chord.start + chord.beats) * perLight
            var span = Span(start: start, end: end, chord: chord.chord, bass: nil)
            switch Self.read(chord.chord, display) {
            case .chord(let c):
                span.bass = Self.bassMidi(pitchClass: (c.bass ?? c.root).pitchClass)
                heldPC = c.root.pitchClass
                let voicing = Self.voicing(c, near: heldMidis)
                heldMidis = voicing
                if let last = pads.last, last.midis == voicing, last.end == start {
                    pads[pads.count - 1].end = end
                } else {
                    pads.append(PadSpan(start: start, end: end, midis: voicing))
                }
            case .bassOnly(let note):
                // The bass moves under the chord still held.
                span.bass = Self.bassMidi(pitchClass: note.pitchClass)
                if let held = heldMidis, heldPC != nil {
                    if let last = pads.last, last.midis == held, last.end == start {
                        pads[pads.count - 1].end = end
                    } else {
                        pads.append(PadSpan(start: start, end: end, midis: held))
                    }
                }
            case .rest:
                heldMidis = nil
                heldPC = nil
            }
            spans.append(span)
        }
        for i in spans.indices.dropLast() { spans[i].nextBass = spans[i + 1].bass }
        self.spans = spans
        padSpans = pads
        totalTicks = (spans.last?.end ?? 0)
        // A fill closes every fourth bar and the bar before a new section.
        var fills = Set<Int>()
        let barBeats = meter.numerator
        if let last = spans.last { for bar in stride(from: 3, to: (last.end + ticksPerBar - 1) / ticksPerBar, by: 4) { fills.insert(bar) } }
        for chord in played where chord.opensSection && chord.start > 0 && chord.start % barBeats == 0 { fills.insert(chord.start / barBeats - 1) }
        self.fills = fills
    }

    // MARK: Reading a chord

    private enum Read {
        case chord(Chord)
        case bassOnly(Note)
        case rest
    }

    /// A written chord as the person hears it: an optional chord in brackets plays; a bass-only mark moves the bass; N.C. or text that is no chord rests.
    private static func read(_ written: String?, _ display: ChordDisplay) -> Read {
        guard var text = written?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return .rest }
        if text.hasPrefix("("), text.hasSuffix(")"), text.count > 2 { text = String(text.dropFirst().dropLast()) }
        if let note = Chord.bassOnly(text) { return .bassOnly(display.transposition.apply(note)) }
        guard let chord = Chord.parse(text) else { return .rest }
        return .chord(chord.transposed(display.transposition))
    }

    /// The bass note for a pitch class, from E1 to D♯2.
    nonisolated static func bassMidi(pitchClass: Int) -> Int { lowestBass + ((pitchClass - lowestBass) % 12 + 12) % 12 }

    /// The pad's notes for a chord: root, third, fifth and seventh (or sixth), each between E3 and G4, the nearest to the last chord's notes.
    nonisolated static func voicing(_ chord: Chord, near last: [Int]?) -> [Int] {
        let root = chord.root.pitchClass
        var offsets: [Int] = [0]
        if let quality = ChordQuality.read(chord.quality) {
            let tones = quality.tones
            if let third = tones.first(where: { [1, 2, 3].contains($0.letters) }) { offsets.append(third.semitones % 12) }
            offsets.append(tones.first(where: { $0.letters == 4 })?.semitones ?? 7)
            if let top = tones.first(where: { $0.letters == 6 }) ?? tones.first(where: { $0.letters == 5 }) { offsets.append(top.semitones % 12) }
            if chord.quality == "5" { offsets = [0, 7] }
        } else {
            offsets.append(7)
        }
        let centre = last.map { Double($0.reduce(0, +)) / Double($0.count) } ?? 59
        var notes: [Int] = []
        for offset in Set(offsets).sorted() {
            let pc = (root + offset) % 12
            let candidates = padRange.filter { $0 % 12 == pc }
            if let best = candidates.min(by: { abs(Double($0) - centre) < abs(Double($1) - centre) }) { notes.append(best) }
        }
        return notes.sorted()
    }

    // MARK: Steps

    /// The chord as written that sounds on song beat `beat`, repeats played out; nil when none sounds.
    public func chord(atBeat beat: Int) -> String? {
        let tick = beat * (meter.isCompound ? 1 : 2)
        return span(at: tick)?.chord
    }

    /// The bass note that sounds at the first step of `beat`.
    func bassMidi(atBeat beat: Int) -> Int? { span(at: beat * (meter.isCompound ? 1 : 2))?.bass }

    private func span(at tick: Int) -> Span? {
        guard tick >= 0, tick < totalTicks else { return nil }
        var low = 0
        var high = spans.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if spans[mid].start <= tick { low = mid } else { high = mid - 1 }
        }
        return spans[low]
    }

    /// What the band plays at step `tick` of the song; nothing before it and after its last step. `first` is the step the band started at:
    /// there it strikes the chord and bass note held, for the steps they have left, as when the click resumes part way into a chord.
    public func step(tick: Int, first: Int = 0) -> BandStep {
        guard let span = span(at: tick) else { return BandStep() }
        var out = BandStep()
        let inBar = tick % ticksPerBar
        let start = max(span.start, first)
        if parts.contains(.drums) { out.drums = style.drums(tick: inBar, meter: meter, fill: fills.contains(tick / ticksPerBar)) }
        if parts.contains(.bass), let midi = bassNote(at: tick, in: span, start: start) {
            var next = tick + 1
            while next < span.end, bassNote(at: next, in: span, start: start) == nil { next += 1 }
            out.bass = BandNote(midi: midi, ticks: next - tick)
        }
        if parts.contains(.pad), let pad = padSpans.first(where: { $0.start == tick || (tick == first && $0.start < tick && tick < $0.end) }) {
            out.pad = BandPad(midis: pad.midis, ticks: pad.end - tick)
        }
        return out
    }

    /// The bass note struck at `tick`: the root at `start`, the chord's first step or the band's, then the style's steps, the last step of a chord leading into the next.
    private func bassNote(at tick: Int, in span: Span, start: Int) -> Int? {
        guard let root = span.bass else { return nil }
        if tick == start { return root }
        guard let step = style.bass(tick: tick % ticksPerBar, meter: meter) else { return nil }
        if tick == span.end - 1, let next = span.nextBass, next % 12 != root % 12 {
            // A step into the next chord: a semitone from its root, on the side the bass comes from.
            let rising = (1...6).contains(((next - root) % 12 + 12) % 12)
            let pitch = Self.bassMidi(pitchClass: next + (rising ? -1 : 1))
            return [pitch - 12, pitch, pitch + 12].min { abs($0 - root) < abs($1 - root) }
        }
        switch step {
        case .root: return root
        case .fifth: return root + 7
        }
    }
}
