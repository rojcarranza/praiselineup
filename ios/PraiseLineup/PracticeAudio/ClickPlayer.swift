import AVFoundation

/// Plays the metronome: pre-rendered hits scheduled on the player nodes' own sample clock, never on a timer.
/// Each voice has two player nodes of its own, used in turn, because one node plays one buffer at a time: a drum that
/// rings on is not cut off by the next hit of the same drum. Works live and in the engine's offline manual rendering mode, which the timing tests use.
final class ClickPlayer {
    /// How far ahead beats are scheduled; the caller tops this up about every 0.1 s.
    static let lookahead: TimeInterval = 0.35
    /// Beat 0 lands at least this long after `play()` so the first buffer is never late.
    static let startDelay: TimeInterval = 0.1
    /// The live nodes start together at a host time this far ahead, so their sample clocks agree.
    private static let syncDelay: TimeInterval = 0.05

    let engine: AVAudioEngine
    let sampleRate: Double
    /// Two nodes for each lane of `DrumKit.Voice`, a lane's hits taking them in turn. Node 0 is the clock: the beat lights and the scheduler read its time.
    let nodes: [AVAudioPlayerNode]
    var node: AVAudioPlayerNode { nodes[0] }
    /// Seconds between a sample leaving the player and reaching the speaker; the UI's beat lights allow for it.
    var outputLatency: TimeInterval = 0
    /// What to play. Change it only while stopped.
    /// The pattern's headroom keeps its loudest moments under full scale.
    var pattern = MetronomePattern() { didSet { applyGain() } }
    /// The band that plays the song's beats in place of the pattern's hits (PLS-489); the count-in stays the pattern's. Change it only while stopped.
    var band: BandArranger? { didSet { applyGain() } }
    /// The band's bass and pad lanes.
    let lanes: BandLanes
    /// The song step the band's first step is, when the click resumes part way into the song.
    private(set) var bandStartTick = 0
    /// Every player node: the drum lanes and the band's.
    var allNodes: [AVAudioPlayerNode] { nodes + lanes.nodes }
    /// The volume as a gain, 0...1.
    var gain: Float = 1 { didSet { applyGain() } }
    /// Which of a lane's two nodes plays its next hit.
    private var turn = [Int](repeating: 0, count: DrumKit.Voice.laneCount)
    private(set) var schedule: ClickSchedule?
    /// The first beat not yet handed to the player node.
    private(set) var nextBeatIndex = 0
    /// How many hits have been handed to the player nodes since the player was made. A node takes each one in on a
    /// queue of its own, in real time, so the offline timing tests wait until the nodes have them all before rendering on.
    private(set) var hitsHandedOver = 0
    private var voices: [DrumKit.Voice: [Float]] = [:]
    private var buffers: [HitKey: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    /// The engine's manual rendering sample time when the player started, when there is no render time to read.
    private var manualStartSampleTime: Int64 = 0

    private struct HitKey: Hashable {
        var voice: DrumKit.Voice
        var gain: Float
    }

    /// Attaches the player nodes to `engine` at a mono Float32 format.
    /// Throws when the engine refuses the connection to its main mixer.
    init(engine: AVAudioEngine, sampleRate: Double) throws {
        self.engine = engine
        self.sampleRate = sampleRate
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        nodes = (0..<(2 * DrumKit.Voice.laneCount)).map { _ in AVAudioPlayerNode() }
        for node in nodes {
            engine.attach(node)
            try engine.connectNode(node, to: engine.mainMixerNode, format: format)
        }
        lanes = try BandLanes(engine: engine, sampleRate: sampleRate, monoFormat: format)
        applyGain()
    }

    /// With a band the headroom is the band's: its drums, bass and pad add up.
    private var headroom: Float { band == nil ? pattern.headroom : BandSound.headroom }

    private func applyGain() {
        for node in allNodes { node.volume = gain * headroom }
    }

    var isPlaying: Bool { schedule != nil }

    /// Starts the node (sample 0 of its timeline) and schedules the first lookahead of beats.
    /// Throws when the node cannot start, for example while the engine is not running.
    /// `bandStartTick` is the song step the band begins at.
    func start(schedule: ClickSchedule, bandStartTick: Int = 0) throws {
        nextBeatIndex = 0
        self.bandStartTick = bandStartTick
        lanes.reset()
        if let band {
            let tickSeconds = 60 / schedule.bpm
            lanes.prefetch(band, from: bandStartTick, to: bandStartTick + 2 * band.ticksPerBar, first: bandStartTick, tickSeconds: tickSeconds, wait: true)
        }
        turn = [Int](repeating: 0, count: DrumKit.Voice.laneCount)
        manualStartSampleTime = engine.isInManualRenderingMode ? engine.manualRenderingSampleTime : 0
        if engine.isInManualRenderingMode {
            for node in allNodes { try node.playAudio() }
        } else {
            let at = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: Self.syncDelay))
            for node in allNodes { try node.playAudio(at: at) }
        }
        // Starting every node takes about 10 ms each, longer than the head start, so beat 0 would already be past when
        // scheduled and the node drops it. Place beat 0 after the clock node's time once all are started.
        var schedule = schedule
        if !engine.isInManualRenderingMode, let last = node.lastRenderTime, last.isSampleTimeValid, let playerTime = node.playerTime(forNodeTime: last) {
            schedule = schedule.starting(noEarlierThan: playerTime.sampleTime + Int64(Self.startDelay * sampleRate))
        }
        self.schedule = schedule
        scheduleBeats(until: schedule.startSampleTime + Int64(Self.lookahead * sampleRate))
    }

    /// Schedules every beat not yet scheduled whose time is before `sampleTime`, each at its own explicit time.
    /// Calling it again with the same bound schedules nothing more.
    func scheduleBeats(until sampleTime: Int64) {
        guard let schedule else { return }
        while schedule.sampleTime(ofBeat: nextBeatIndex) < sampleTime {
            let position = schedule.beat(index: nextBeatIndex)
            let when = AVAudioTime(sampleTime: schedule.sampleTime(ofBeat: nextBeatIndex), atRate: sampleRate)
            var hits = position.isCountIn ? pattern.countInHits(tick: position.beatInBar) : band == nil ? pattern.hits(tick: position.beatInBar) : []
            if let band, !position.isCountIn {
                let tick = nextBeatIndex - schedule.countInBeats + bandStartTick
                let step = band.step(tick: tick, first: bandStartTick)
                hits = step.drums
                hitsHandedOver += lanes.schedule(step, at: when, tickSeconds: 60 / schedule.bpm)
                if tick % band.ticksPerBar == 0 { lanes.prefetch(band, from: tick + 2 * band.ticksPerBar, to: tick + 3 * band.ticksPerBar, first: bandStartTick, tickSeconds: 60 / schedule.bpm, wait: false) }
            }
            for hit in hits {
                let lane = hit.voice.lane
                turn[lane] ^= 1
                nodes[2 * lane + turn[lane]].scheduleBuffer(buffer(for: hit), at: when, options: [], completionHandler: nil)
                hitsHandedOver += 1
            }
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

    /// Stops the nodes, which drops anything still scheduled, and forgets the schedule.
    func stop() {
        for node in allNodes { node.stop() }
        schedule = nil
        nextBeatIndex = 0
    }

    /// When the band's last step is done, on the click's clock; nil without a band or a schedule.
    var bandEndSampleTime: Int64? {
        guard let band, let schedule else { return nil }
        return schedule.sampleTime(ofBeat: schedule.countInBeats + band.totalTicks - bandStartTick)
    }

    /// The player's sample time now, read from the node's last render; nil before it has rendered.
    var currentSampleTime: Int64? { sampleTime(at: .now) }

    /// The player's sample time at `date`, extrapolated on the host clock from the last render and the output
    /// latency, so beat lights can match the sound on a given display frame. In manual rendering it is the
    /// time of the last render (or the frames rendered since `start`, if the node reports no render time). nil while the engine is stopped, which
    /// has no render time on a device.
    func sampleTime(at date: Date) -> Int64? {
        guard isPlaying, engine.isRunning else { return nil }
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

    /// The hit's voice at its gain, rendered once and kept.
    private func buffer(for hit: Hit) -> AVAudioPCMBuffer {
        let key = HitKey(voice: hit.voice, gain: hit.gain)
        if let buffer = buffers[key] { return buffer }
        let samples: [Float]
        if let cached = voices[hit.voice] { samples = cached } else {
            samples = DrumKit.render(hit.voice, sampleRate: sampleRate)
            voices[hit.voice] = samples
        }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let out = buffer.floatChannelData![0]
        for i in 0..<samples.count { out[i] = samples[i] * hit.gain }
        buffers[key] = buffer
        return buffer
    }

    /// Renders every voice the pattern can play now, so the first beat never waits for synthesis.
    func prepare() {
        for tick in 0..<(pattern.meter.beatsPerBar * pattern.meter.ticksPerBeat(for: pattern.sound)) {
            for hit in pattern.hits(tick: tick) + pattern.countInHits(tick: tick) { _ = buffer(for: hit) }
        }
    }
}
