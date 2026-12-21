import AVFoundation

/// Plays the metronome: pre-rendered hits scheduled on the player nodes' own sample clock, never on a timer.
/// Each voice has two player nodes of its own, used in turn, because one node plays one buffer at a time: a drum that
/// rings on is not cut off by the next hit of the same drum. Works live and in the engine's offline manual rendering mode, which the timing tests use.
///
/// The player tops its lookahead up itself, on a queue of its own, never on the main thread: a node drops a buffer handed over
/// after its time, and the main thread can be held past the lookahead. In the unit tests, a run's first click held it about half
/// a second while the test runner recorded the audio session's main-thread warning, which on a busy Mac cost the count-in's second stick.
/// In offline manual rendering, audio renders only when its caller asks, so that caller tops up with `scheduleBeats` before each block instead.
/// The main thread starts, stops, changes and reads the click while that queue schedules, so the state below `lock` is read and changed with it held.
public final class ClickPlayer: @unchecked Sendable {
    /// How far ahead of the nodes' render time beats are scheduled.
    static let lookahead: TimeInterval = 0.35
    /// How often the player tops the lookahead up.
    static let topUpInterval: TimeInterval = 0.1
    /// Beat 0 lands at least this long after `play()` so the first buffer is never late.
    static let startDelay: TimeInterval = 0.1
    /// The live nodes start together at a host time this far ahead, so their sample clocks agree.
    private static let syncDelay: TimeInterval = 0.05

    public let engine: AVAudioEngine
    public let sampleRate: Double
    /// Two nodes for each lane of `DrumKit.Voice`, a lane's hits taking them in turn. Node 0 is the clock: the beat lights and the top-ups read its time.
    let nodes: [AVAudioPlayerNode]
    public var node: AVAudioPlayerNode { nodes[0] }
    /// The band's bass and pad lanes.
    let lanes: BandLanes
    /// Every player node: the drum lanes and the band's.
    var allNodes: [AVAudioPlayerNode] { nodes + lanes.nodes }

    private let lock = NSLock()
    private var storedOutputLatency: TimeInterval = 0
    private var storedPattern = MetronomePattern()
    private var storedBand: BandArranger?
    private var storedGain: Float = 1
    private var storedBandStartTick = 0
    private var storedLoopTicks: Range<Int>?
    /// Which of a lane's two nodes plays its next hit.
    private var turn = [Int](repeating: 0, count: DrumKit.Voice.laneCount)
    private var storedSchedule: ClickSchedule?
    private var storedNextBeatIndex = 0
    private var storedHitsHandedOver = 0
    private var voices: [DrumKit.Voice: [Float]] = [:]
    private var buffers: [HitKey: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    /// The engine's manual rendering sample time when the player started, when there is no render time to read.
    private var manualStartSampleTime: Int64 = 0

    private let topUpQueue = DispatchQueue(label: "praiselineup.click-top-up", qos: .userInteractive)
    /// Made, read and cancelled on `topUpQueue` only.
    private var topUps: DispatchSourceTimer?

    private struct HitKey: Hashable {
        public var voice: DrumKit.Voice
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

    deinit { topUps?.cancel() }

    /// Seconds between a sample leaving the player and reaching the speaker; the UI's beat lights allow for it.
    var outputLatency: TimeInterval {
        get { lock.withLock { storedOutputLatency } }
        set { lock.withLock { storedOutputLatency = newValue } }
    }
    /// What to play. Change it only while stopped.
    /// The pattern's headroom keeps its loudest moments under full scale.
    public var pattern: MetronomePattern {
        get { lock.withLock { storedPattern } }
        set {
            lock.withLock {
                storedPattern = newValue
                applyGain()
            }
        }
    }
    /// The band that plays the song's beats in place of the pattern's hits (PLS-489); the count-in stays the pattern's. Change it only while stopped.
    public var band: BandArranger? {
        get { lock.withLock { storedBand } }
        set {
            lock.withLock {
                storedBand = newValue
                applyGain()
            }
        }
    }
    /// The band's steps it plays over and over, a practice loop (PLS-751): past the range's end the band carries on from its start, with no gap.
    /// nil plays the song through. Change it only while stopped.
    var loopTicks: Range<Int>? {
        get { lock.withLock { storedLoopTicks } }
        set { lock.withLock { storedLoopTicks = newValue.flatMap { $0.isEmpty ? nil : $0 } } }
    }
    /// The volume as a gain, 0...1.
    var gain: Float {
        get { lock.withLock { storedGain } }
        set {
            lock.withLock {
                storedGain = newValue
                applyGain()
            }
        }
    }
    /// The song step the band's first step is, when the click resumes part way into the song.
    var bandStartTick: Int { lock.withLock { storedBandStartTick } }
    public var schedule: ClickSchedule? { lock.withLock { storedSchedule } }
    /// The first beat not yet handed to the player node.
    var nextBeatIndex: Int { lock.withLock { storedNextBeatIndex } }
    /// How many hits have been handed to the player nodes since the player was made. A node takes each one in on a
    /// queue of its own, in real time, so the offline timing tests wait until the nodes have them all before rendering on.
    var hitsHandedOver: Int { lock.withLock { storedHitsHandedOver } }
    public var isPlaying: Bool { schedule != nil }

    /// With a band the headroom is the band's: its drums, bass and pad add up.
    private var headroom: Float { storedBand == nil ? storedPattern.headroom : BandSound.headroom }

    private func applyGain() {
        for node in allNodes { node.volume = storedGain * headroom }
    }

    /// Starts the node (sample 0 of its timeline), schedules the first lookahead of beats and, unless the engine renders
    /// offline, starts topping it up.
    /// Throws when the node cannot start, for example while the engine is not running.
    /// `bandStartTick` is the song step the band begins at.
    public func start(schedule: ClickSchedule, bandStartTick: Int = 0) throws {
        stopTopUps()
        try lock.withLock { try startLocked(schedule: schedule, bandStartTick: bandStartTick) }
        if !(engine.isInManualRenderingMode && engine.manualRenderingMode == .offline) { startTopUps() }
    }

    private func startLocked(schedule: ClickSchedule, bandStartTick: Int) throws {
        storedNextBeatIndex = 0
        storedBandStartTick = bandStartTick
        lanes.reset()
        if let band = storedBand {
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
        storedSchedule = schedule
        scheduleLocked(until: schedule.startSampleTime + Int64(Self.lookahead * sampleRate))
    }

    /// Schedules every beat not yet scheduled whose time is before `sampleTime`, each at its own explicit time.
    /// Calling it again with the same bound schedules nothing more. Offline, the caller calls it before each block it renders.
    func scheduleBeats(until sampleTime: Int64) {
        lock.withLock { scheduleLocked(until: sampleTime) }
    }

    private func scheduleLocked(until sampleTime: Int64) {
        guard let schedule = storedSchedule else { return }
        while schedule.sampleTime(ofBeat: storedNextBeatIndex) < sampleTime {
            let position = schedule.beat(index: storedNextBeatIndex)
            let when = AVAudioTime(sampleTime: schedule.sampleTime(ofBeat: storedNextBeatIndex), atRate: sampleRate)
            var hits =
                position.isCountIn ? storedPattern.countInHits(tick: position.beatInBar) : storedBand == nil ? storedPattern.hits(tick: position.beatInBar) : []
            if let band = storedBand, !position.isCountIn {
                var tick = storedNextBeatIndex - schedule.countInBeats + storedBandStartTick
                if let loop = storedLoopTicks, tick >= loop.upperBound { tick = loop.lowerBound + (tick - loop.lowerBound) % loop.count }
                let step = band.step(tick: tick, first: storedBandStartTick)
                hits = step.drums
                storedHitsHandedOver += lanes.schedule(step, at: when, tickSeconds: 60 / schedule.bpm)
                if tick % band.ticksPerBar == 0 {
                    lanes.prefetch(
                        band, from: tick + 2 * band.ticksPerBar, to: tick + 3 * band.ticksPerBar, first: storedBandStartTick, tickSeconds: 60 / schedule.bpm,
                        wait: false)
                }
            }
            for hit in hits {
                let lane = hit.voice.lane
                turn[lane] ^= 1
                nodes[2 * lane + turn[lane]].scheduleBuffer(buffer(for: hit), at: when, options: [], completionHandler: nil)
                storedHitsHandedOver += 1
            }
            storedNextBeatIndex += 1
        }
    }

    /// Schedules every beat due within one lookahead of the nodes' render time. The lead is measured on the render clock,
    /// not the speaker's: a route that holds the sound longer, such as Bluetooth headphones, would otherwise shorten it.
    private func topUp() {
        lock.withLock {
            guard let now = sampleTimeLocked(at: .now, latency: 0) else { return }
            scheduleLocked(until: now + Int64(Self.lookahead * sampleRate))
        }
    }

    private func startTopUps() {
        topUpQueue.sync {
            let timer = DispatchSource.makeTimerSource(queue: topUpQueue)
            timer.schedule(deadline: .now() + Self.topUpInterval, repeating: Self.topUpInterval, leeway: .milliseconds(10))
            timer.setEventHandler { [weak self] in self?.topUp() }
            topUps = timer
            timer.resume()
        }
    }

    /// Called without `lock` held: a top-up running now holds it until it is done, and this waits for that top-up.
    private func stopTopUps() {
        topUpQueue.sync {
            topUps?.cancel()
            topUps = nil
        }
    }

    /// Changes tempo while playing. Beats already scheduled keep their times; the next one lands exactly one
    /// new interval after the last scheduled beat, and beat indices carry on so the bar and count-in keep their place.
    public func change(schedule new: ClickSchedule) {
        lock.withLock {
            guard let old = storedSchedule else { return }
            var next = new
            if storedNextBeatIndex == 0 {
                next.startSampleTime = old.startSampleTime
            } else {
                let last = old.sampleTime(ofBeat: storedNextBeatIndex - 1)
                let interval = Int64(next.samplesPerBeat.rounded())
                let offset = Int64((Double(storedNextBeatIndex) * next.samplesPerBeat).rounded())
                next.startSampleTime = last + interval - offset
            }
            storedSchedule = next
        }
    }

    /// Stops the top-ups and the nodes, which drops anything still scheduled, and forgets the schedule.
    public func stop() {
        stopTopUps()
        lock.withLock {
            for node in allNodes { node.stop() }
            storedSchedule = nil
            storedNextBeatIndex = 0
        }
    }

    /// When the band's last step is done, on the click's clock; nil without a band or a schedule.
    var bandEndSampleTime: Int64? {
        lock.withLock {
            guard let band = storedBand, let schedule = storedSchedule, storedLoopTicks == nil else { return nil }
            return schedule.sampleTime(ofBeat: schedule.countInBeats + band.totalTicks - storedBandStartTick)
        }
    }

    /// The player's sample time now, read from the node's last render; nil before it has rendered.
    var currentSampleTime: Int64? { sampleTime(at: .now) }

    /// The player's sample time at `date`, extrapolated on the host clock from the last render and the output
    /// latency, so beat lights can match the sound on a given display frame. In manual rendering it is the
    /// time of the last render (or the frames rendered since `start`, if the node reports no render time). nil while the engine is stopped, which
    /// has no render time on a device.
    func sampleTime(at date: Date) -> Int64? {
        lock.withLock { sampleTimeLocked(at: date, latency: storedOutputLatency) }
    }

    private func sampleTimeLocked(at date: Date, latency: TimeInterval) -> Int64? {
        guard storedSchedule != nil, engine.isRunning else { return nil }
        guard let last = node.lastRenderTime, last.isSampleTimeValid, let playerTime = node.playerTime(forNodeTime: last) else {
            return engine.isInManualRenderingMode ? engine.manualRenderingSampleTime - manualStartSampleTime : nil
        }
        guard last.isHostTimeValid, !engine.isInManualRenderingMode else { return playerTime.sampleTime }
        let sinceRender = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - AVAudioTime.seconds(forHostTime: last.hostTime)
        let elapsed = sinceRender + date.timeIntervalSinceNow - latency
        return playerTime.sampleTime + Int64((elapsed * sampleRate).rounded())
    }

    /// The beat sounding at `date`, from the audio clock; nil when stopped or before beat 0.
    func currentBeat(at date: Date = .now) -> BeatPosition? {
        lock.withLock {
            guard let schedule = storedSchedule, let sampleTime = sampleTimeLocked(at: date, latency: storedOutputLatency) else { return nil }
            return schedule.beat(atSampleTime: sampleTime)
        }
    }

    /// The hit's voice at its gain, rendered once and kept.
    private func buffer(for hit: Hit) -> AVAudioPCMBuffer {
        let key = HitKey(voice: hit.voice, gain: hit.gain)
        if let buffer = buffers[key] { return buffer }
        let samples: [Float]
        if let cached = voices[hit.voice] {
            samples = cached
        } else {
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
    public func prepare() {
        lock.withLock {
            for tick in 0..<(storedPattern.meter.beatsPerBar * storedPattern.meter.ticksPerBeat(for: storedPattern.sound)) {
                for hit in storedPattern.hits(tick: tick) + storedPattern.countInHits(tick: tick) { _ = buffer(for: hit) }
            }
        }
    }
}
