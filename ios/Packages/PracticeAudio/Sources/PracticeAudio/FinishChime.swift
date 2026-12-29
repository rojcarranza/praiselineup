import AVFoundation

/// What the tuner plays when a string finishes: the string's own note high up, then the fifth over it; the last string answers with every string
/// in turn. The design's card (`TunerFinish`) holds the approved recipe as a script, and this is that recipe, number for number.
struct FinishChime: Equatable, Sendable {
    /// The finished note, as a MIDI number.
    var note: Int
    /// Every string's note when the last one finishes; nil for the others.
    var strings: [Int]?
    var a4: Double

    static let sampleRate = 48_000.0
    static let loudness = 0.7
    static let peak = 0.8

    var seconds: Double { strings == nil ? 0.55 : 1.7 }

    /// The partials of a small bell: how many times the note, how strong, and how many times faster than the note each one dies.
    private static let partials: [(ratio: Double, strength: Double, decay: Double)] = [(1, 1, 1), (2, 0.42, 1.7), (3, 0.16, 2.6), (4, 0.2, 6)]

    func samples(sampleRate: Double = sampleRate) -> [Float] {
        var out = [Double](repeating: 0, count: Int(seconds * sampleRate))
        func hertz(_ midi: Int) -> Double { a4 * pow(2, Double(midi - 69) / 12) }
        func bell(at start: Double, _ frequency: Double, _ strength: Double, decay: Double) {
            let first = Int(start * sampleRate)
            for partial in Self.partials where frequency * partial.ratio <= sampleRate * 0.45 {
                // A decaying sine as one complex number turned and shrunk a little each sample: ten times cheaper than sin and exp, and the last
                // string's chime has to be made while its tick appears.
                let turn = 2 * .pi * frequency * partial.ratio / sampleRate
                let shrink = exp(-decay * partial.decay / sampleRate)
                let (stepX, stepY) = (shrink * cos(turn), shrink * sin(turn))
                var (x, y) = (strength * partial.strength, 0.0)
                for i in first..<out.count {
                    out[i] += min(1, Double(i - first) / sampleRate / 0.003) * y
                    (x, y) = (x * stepX - y * stepY, x * stepY + y * stepX)
                }
            }
        }
        var frequency = hertz(note)
        while frequency < 640 { frequency *= 2 }
        while frequency >= 1_280 { frequency /= 2 }
        bell(at: 0, frequency, 0.8, decay: 7)
        bell(at: 0.09, frequency * 1.5, 1, decay: 6.5)
        if let strings, let lowest = strings.min() {
            var lift = 0
            while hertz(lowest + lift) < 320 { lift += 12 }
            for (i, string) in strings.sorted().enumerated() { bell(at: 0.26 + Double(i) * 0.055, hertz(string + lift), 0.55, decay: 2.6) }
        }
        let loudest = out.reduce(0) { max($0, abs($1)) }
        let fade = Double(Int(sampleRate * 0.04))
        return out.enumerated().map { i, sample in
            Float(Self.loudness * Self.peak * sample / loudest * min(1, Double(out.count - i) / fade))
        }
    }
}

/// When the tuner does not listen because its own chime sounds, as one value moved only by `after(_:)`. Its times are the microphone's: seconds of
/// sound heard since the tap was put on.
enum ChimePhase: Equatable, Sendable {
    case silent
    /// The chime sounds. Past `until` it counts as over even when the player never said so, or the tuner would stay deaf.
    case sounding(until: TimeInterval)
    /// The chime is over and the room still rings with it.
    case fading(until: TimeInterval)

    enum Event: Equatable, Sendable {
        case started(seconds: Double, at: TimeInterval)
        /// Heard to its end, or cut short; `at` is the last window the tuner was given.
        case ended(at: TimeInterval)
        case heard(at: TimeInterval)
        /// The microphone closed: the next one starts a clock of its own.
        case microphoneClosed
    }

    /// How long the room rings on after the chime.
    static let echo = 0.15
    /// A phone hands over about this much sound at a time, so the last window heard may be that much older than the chime's end.
    static let burst = 0.1

    func after(_ event: Event) -> ChimePhase {
        switch (self, event) {
        case (_, .started(let seconds, let at)): .sounding(until: at + seconds + 1)
        case (.sounding, .ended(let at)), (.fading, .ended(let at)): .fading(until: at + Self.burst + Self.echo)
        case (.sounding(let until), .heard(let at)) where at >= until: .silent
        case (.fading(let until), .heard(let at)) where at >= until: .silent
        case (_, .microphoneClosed): .silent
        default: self
        }
    }
}

/// What plays the chime. A unit test and the replay of rule R12 put one that makes no sound in its place.
@MainActor protocol ChimeSpeaker: AnyObject {
    /// Returns once the chime has been heard to its end, or was stopped.
    func play(_ chime: FinishChime) async
    /// Silent, with its engine stopped, by the time it returns: the audio session cannot be let go under a running engine.
    func stop()
}

/// Plays inside the tuner's own listening session (`PlaybackSession.startListening`), so it claims none, on an engine beside the microphone's.
@MainActor final class DeviceChimeSpeaker: ChimeSpeaker {
    private var playing: (engine: AVAudioEngine, node: AVAudioPlayerNode)?
    /// Counts plays and stops, so a chime stopped while its samples were made never starts.
    private var turn = 0
    private let makeEngine: () -> AVAudioEngine

    init(engine makeEngine: @escaping () -> AVAudioEngine = AudioOutput.engine) { self.makeEngine = makeEngine }

    func play(_ chime: FinishChime) async {
        stop()
        let mine = turn
        guard let buffer = await Self.buffer(of: chime), mine == turn else { return }
        let engine = makeEngine()
        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        engine.prepare()
        do { try engine.start() } catch { return }
        playing = (engine, node)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            // Stopping the node ends this wait too. An engine that renders into memory never calls back for a buffer played back: it has no device.
            node.scheduleBuffer(buffer, completionCallbackType: engine.isInManualRenderingMode ? .dataRendered : .dataPlayedBack) { _ in done.resume() }
            node.play()
        }
        if mine == turn { stop() }
    }

    func stop() {
        turn += 1
        playing?.node.stop()
        playing?.engine.stop()
        playing = nil
    }

    /// Off the main actor: the last string's chime is eight bells.
    @concurrent private nonisolated static func buffer(of chime: FinishChime) async -> sending AVAudioPCMBuffer? {
        let samples = chime.samples()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: FinishChime.sampleRate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
        else { return nil }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}
