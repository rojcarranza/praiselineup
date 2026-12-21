import AVFoundation

/// The band's bass and pad lanes beside the click's drum lanes (PLS-489): player nodes for each, used in turn so a note's release rings on
/// under the next ones (two for the bass; four for the pad, whose long release outlasts two one-beat chords at a fast tempo), and a cache of the notes rendered, each once for its pitch and length. They start at the click's own host time and take
/// their buffers at explicit sample times on the click's clock, so the band sounds on the beat the chart lights.
public final class BandLanes {
    /// How long the last chord rings on once the song's steps are done.
    static let ringSeconds = BandSound.padRelease + 0.4

    let bassNodes: [AVAudioPlayerNode]
    let padNodes: [AVAudioPlayerNode]
    var nodes: [AVAudioPlayerNode] { bassNodes + padNodes }
    private let sampleRate: Double
    private let monoFormat: AVAudioFormat
    private let stereoFormat: AVAudioFormat
    private var bassTurn = 0, padTurn = 0
    /// Notes rendered so far. Rendering happens on the scheduler's thread or ahead of it on `renderQueue`, so the cache has a lock.
    private let lock = NSLock()
    private var bassCache: [BassKey: AVAudioPCMBuffer] = [:]
    private var padCache: [PadKey: AVAudioPCMBuffer] = [:]
    private let renderQueue = DispatchQueue(label: "band.render", qos: .userInitiated)

    private struct BassKey: Hashable {
        var midi: Int
        public var milliseconds: Int
    }
    private struct PadKey: Hashable {
        var midis: [Int]
        public var milliseconds: Int
    }

    init(engine: AVAudioEngine, sampleRate: Double, monoFormat: AVAudioFormat) throws {
        self.sampleRate = sampleRate
        self.monoFormat = monoFormat
        stereoFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        bassNodes = (0..<2).map { _ in AVAudioPlayerNode() }
        padNodes = (0..<4).map { _ in AVAudioPlayerNode() }
        for node in bassNodes {
            engine.attach(node)
            try engine.connectNode(node, to: engine.mainMixerNode, format: monoFormat)
        }
        for node in padNodes {
            engine.attach(node)
            try engine.connectNode(node, to: engine.mainMixerNode, format: stereoFormat)
        }
    }

    public func reset() {
        bassTurn = 0
        padTurn = 0
        lock.lock()
        defer { lock.unlock() }
        bassCache = [:]
        padCache = [:]
    }

    /// Hands the step's bass note and pad chord to their nodes at sample time `when`; `tickSeconds` is how long a step lasts now. Returns how many buffers it handed over.
    public func schedule(_ step: BandStep, at when: AVAudioTime, tickSeconds: Double) -> Int {
        var handed = 0
        if let note = step.bass {
            bassTurn ^= 1
            bassNodes[bassTurn].scheduleBuffer(bassBuffer(note, tickSeconds: tickSeconds), at: when, options: [], completionHandler: nil)
            handed += 1
        }
        if let pad = step.pad {
            padTurn = (padTurn + 1) % padNodes.count
            padNodes[padTurn].scheduleBuffer(padBuffer(pad, tickSeconds: tickSeconds), at: when, options: [], completionHandler: nil)
            handed += 1
        }
        return handed
    }

    /// Lengths are kept to 25 ms for a bass note and 50 ms for a chord, so a tempo that moves a little reuses the notes.
    private func bassKey(_ note: BandNote, _ tickSeconds: Double) -> BassKey {
        BassKey(midi: note.midi, milliseconds: Int((Double(note.ticks) * tickSeconds * 40).rounded()) * 25)
    }
    private func padKey(_ pad: BandPad, _ tickSeconds: Double) -> PadKey {
        PadKey(midis: pad.midis, milliseconds: Int((Double(pad.ticks) * tickSeconds * 20).rounded()) * 50)
    }

    private func bassBuffer(_ note: BandNote, tickSeconds: Double) -> AVAudioPCMBuffer {
        let key = bassKey(note, tickSeconds)
        lock.lock()
        let cached = bassCache[key]
        lock.unlock()
        if let cached { return cached }
        let samples = BandSound.bass(midi: key.midi, seconds: Double(key.milliseconds) / 1000, sampleRate: sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        lock.lock()
        bassCache[key] = buffer
        lock.unlock()
        return buffer
    }

    private func padBuffer(_ pad: BandPad, tickSeconds: Double) -> AVAudioPCMBuffer {
        let key = padKey(pad, tickSeconds)
        lock.lock()
        let cached = padCache[key]
        lock.unlock()
        if let cached { return cached }
        let (left, right) = BandSound.pad(midis: key.midis, seconds: Double(key.milliseconds) / 1000, sampleRate: sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: stereoFormat, frameCapacity: AVAudioFrameCount(left.count))!
        buffer.frameLength = AVAudioFrameCount(left.count)
        left.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: left.count) }
        right.withUnsafeBufferPointer { buffer.floatChannelData![1].update(from: $0.baseAddress!, count: right.count) }
        lock.lock()
        padCache[key] = buffer
        lock.unlock()
        return buffer
    }

    /// Renders the notes of steps `from..<to` ahead of the scheduler. `wait` renders them now, before the first beat sounds; otherwise they render on a queue of their own,
    /// and a note the scheduler reaches first is rendered where it stands.
    /// `first` is the step the band started at.
    func prefetch(_ arranger: BandArranger, from: Int, to: Int, first: Int, tickSeconds: Double, wait: Bool) {
        let work = { [self] in
            for tick in max(from, 0)..<max(min(to, arranger.totalTicks), from) {
                let step = arranger.step(tick: tick, first: first)
                if let note = step.bass { _ = bassBuffer(note, tickSeconds: tickSeconds) }
                if let pad = step.pad { _ = padBuffer(pad, tickSeconds: tickSeconds) }
            }
        }
        if wait { work() } else { renderQueue.async(execute: work) }
    }
}
