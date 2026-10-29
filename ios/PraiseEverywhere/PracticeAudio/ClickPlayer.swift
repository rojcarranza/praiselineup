import AVFoundation

/// Plays the click: three pre-rendered buffers scheduled on the player node's own sample clock, never on a timer.
/// Works live and in the engine's offline manual rendering mode, which the timing tests use.
final class ClickPlayer {
    /// How far ahead beats are scheduled; the caller tops this up about every 0.1 s.
    static let lookahead: TimeInterval = 0.35
    /// Beat 0 lands at least this long after `play()` so the first buffer is never late.
    static let startDelay: TimeInterval = 0.1

    let engine: AVAudioEngine
    let sampleRate: Double
    let node = AVAudioPlayerNode()
    /// Seconds between a sample leaving the player and reaching the speaker; the UI's beat lights allow for it.
    var outputLatency: TimeInterval = 0
    private(set) var schedule: ClickSchedule?
    /// The first beat not yet handed to the player node.
    private(set) var nextBeatIndex = 0
    private let accent: AVAudioPCMBuffer
    private let beat: AVAudioPCMBuffer
    private let countIn: AVAudioPCMBuffer
    /// The engine's manual rendering sample time when the player started, when there is no render time to read.
    private var manualStartSampleTime: Int64 = 0

    /// Attaches a player node to `engine` at a mono Float32 format and pre-renders the clicks.
    /// Throws when the engine refuses the connection to its main mixer.
    init(engine: AVAudioEngine, sampleRate: Double) throws {
        self.engine = engine
        self.sampleRate = sampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        accent = Self.renderClick(.accent, format: format)
        beat = Self.renderClick(.beat, format: format)
        countIn = Self.renderClick(.countIn, format: format)
        engine.attach(node)
        try engine.connectNode(node, to: engine.mainMixerNode, format: format)
    }

    var isPlaying: Bool { schedule != nil }

    /// Starts the node (sample 0 of its timeline) and schedules the first lookahead of beats.
    /// Throws when the node cannot start, for example while the engine is not running.
    func start(schedule: ClickSchedule) throws {
        nextBeatIndex = 0
        manualStartSampleTime = engine.isInManualRenderingMode ? engine.manualRenderingSampleTime : 0
        try node.playAudio()
        self.schedule = schedule
        scheduleBeats(until: Int64(Self.lookahead * sampleRate))
    }

    /// Schedules every beat not yet scheduled whose time is before `sampleTime`, each at its own explicit time.
    /// Calling it again with the same bound schedules nothing more.
    func scheduleBeats(until sampleTime: Int64) {
        guard let schedule else { return }
        while schedule.sampleTime(ofBeat: nextBeatIndex) < sampleTime {
            let position = schedule.beat(index: nextBeatIndex)
            let when = AVAudioTime(sampleTime: schedule.sampleTime(ofBeat: nextBeatIndex), atRate: sampleRate)
            node.scheduleBuffer(buffer(for: position), at: when, options: [], completionHandler: nil)
            nextBeatIndex += 1
        }
    }

    /// Changes tempo while playing. Beats already scheduled keep their times; the next one lands exactly one
    /// new interval after the last scheduled beat, and beat indices carry on so the bar and count-in keep their place.
    func change(schedule new: ClickSchedule) {
        guard let old = schedule else { return }
        var next = new
        if nextBeatIndex == 0 {
            next.startSampleTime = old.startSampleTime
        } else {
            let last = old.sampleTime(ofBeat: nextBeatIndex - 1)
            let interval = Int64(next.samplesPerBeat.rounded())
            let offset = Int64((Double(nextBeatIndex) * next.samplesPerBeat).rounded())
            next.startSampleTime = last + interval - offset
        }
        schedule = next
    }

    /// Stops the node, which drops anything still scheduled, and forgets the schedule.
    func stop() {
        node.stop()
        schedule = nil
        nextBeatIndex = 0
    }

    /// The player's sample time now, read from the node's last render; nil before it has rendered.
    var currentSampleTime: Int64? { sampleTime(at: .now) }

    /// The player's sample time at `date`, extrapolated on the host clock from the last render and the output
    /// latency, so beat lights can match the sound on a given display frame. In manual rendering it is the
    /// time of the last render (or the frames rendered since `start`, if the node reports no render time).
    func sampleTime(at date: Date) -> Int64? {
        guard isPlaying else { return nil }
        guard let last = node.lastRenderTime, last.isSampleTimeValid, let playerTime = node.playerTime(forNodeTime: last) else {
            return engine.isInManualRenderingMode ? engine.manualRenderingSampleTime - manualStartSampleTime : nil
        }
        guard last.isHostTimeValid, !engine.isInManualRenderingMode else { return playerTime.sampleTime }
        let sinceRender = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - AVAudioTime.seconds(forHostTime: last.hostTime)
        let elapsed = sinceRender + date.timeIntervalSinceNow - outputLatency
        return playerTime.sampleTime + Int64((elapsed * sampleRate).rounded())
    }

    /// The beat sounding at `date`, from the audio clock; nil when stopped or before beat 0.
    func currentBeat(at date: Date = .now) -> BeatPosition? {
        guard let schedule, let sampleTime = sampleTime(at: date) else { return nil }
        return schedule.beat(atSampleTime: sampleTime)
    }

    private func buffer(for position: BeatPosition) -> AVAudioPCMBuffer {
        if position.isCountIn { return countIn }
        return position.isAccent ? accent : beat
    }

    /// The three click sounds: a sine burst with a short attack and a fast exponential decay.
    enum Click {
        case accent, beat, countIn

        var frequency: Double { self == .accent ? 1200 : 900 }
        var level: Float { switch self { case .accent: 0.9; case .beat: 0.65; case .countIn: 0.35 } }
        static let duration: TimeInterval = 0.04
        static let attack: TimeInterval = 0.002
        static let decay: TimeInterval = 0.006
        static let release: TimeInterval = 0.004
    }

    private static func renderClick(_ click: Click, format: AVAudioFormat) -> AVAudioPCMBuffer {
        let rate = format.sampleRate
        let frames = Int(Click.duration * rate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        let attack = Click.attack * rate, decay = Click.decay * rate, release = Click.release * rate
        let samples = buffer.floatChannelData![0]
        for i in 0..<frames {
            let t = Double(i)
            let envelope = min(t / attack, 1) * exp(-max(t - attack, 0) / decay) * min(Double(frames - i) / release, 1)
            samples[i] = click.level * Float(envelope * sin(2 * .pi * click.frequency * t / rate))
        }
        return buffer
    }
}
