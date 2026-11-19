import AVFoundation
import Observation

/// The own-audio player (PRD 6.1 E, tech spec 8): player node → time-pitch unit → mixer. Key and tempo are live
/// parameters on the time-pitch unit, so changing them never stops playback. An A to B loop is a chain of scheduled
/// segments, two queued ahead, so the join is gapless. The file is read from the app's own Audio folder and nothing
/// here touches the network.
@Observable @MainActor
final class AudioPlayer {
    nonisolated static let semitoneRange = -12...12
    nonisolated static let tempoRange = 50...150
    nonisolated static let waveformBars = 48

    private(set) var fileURL: URL?
    private(set) var duration: Double = 0
    /// Where playback stands, including a stop by iOS (a call): one value, moved only by `AudioRun.after`.
    private(set) var run = AudioRun.stopped
    /// True only while it sounds; a recording iOS stopped reads as paused, and carries on by itself when iOS says it may.
    var isPlaying: Bool { run.isSounding }
    /// 48 loudness bars, 0...1, for the waveform.
    private(set) var waveform: [Float] = []
    /// Where playback is, in seconds; read it from a TimelineView.
    var position: Double { currentPosition() }

    /// The key change in semitones, -12 to 12. Live: it sets the time-pitch unit and never stops playback.
    var semitones: Int {
        get { storedSemitones }
        set { storedSemitones = newValue.clamped(to: Self.semitoneRange); timePitch.pitch = Float(storedSemitones * 100) }
    }
    private var storedSemitones = 0
    /// The tempo as a percentage of the recording's own, 50 to 150. Live, like the key.
    var tempoPercent: Int {
        get { storedTempoPercent }
        set { storedTempoPercent = newValue.clamped(to: Self.tempoRange); timePitch.rate = Float(storedTempoPercent) / 100 }
    }
    private var storedTempoPercent = 100
    /// The A and B points of the loop in seconds. A is always before B.
    private(set) var loopA: Double = 0
    private(set) var loopB: Double = 0
    var loops = false { didSet { if loops != oldValue, isPlaying { restart(at: loops ? loopA : position) } } }

    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private let node = AVAudioPlayerNode()
    @ObservationIgnored private let timePitch = AVAudioUnitTimePitch()
    @ObservationIgnored private let managesSession: Bool
    @ObservationIgnored private let session: PlaybackSession
    @ObservationIgnored private var file: AVAudioFile?
    @ObservationIgnored private var connected = false
    /// Each scheduled segment: where it starts on the node's own timeline, where it starts in the file, its length.
    @ObservationIgnored private var segments: [(timeline: AVAudioFramePosition, file: AVAudioFramePosition, length: AVAudioFrameCount)] = []
    @ObservationIgnored private var timelineCursor: AVAudioFramePosition = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pausedAt: Double = 0
    @ObservationIgnored private var practiceCounted = false
    @ObservationIgnored private var positionTimer: Timer?
    @ObservationIgnored private nonisolated(unsafe) var observer: NSObjectProtocol?

    /// `engine` is the test rig's hook for offline rendering; `managesSession` is false there, or a test passes its own `session`.
    init(engine: AVAudioEngine = AVAudioEngine(), managesSession: Bool = true, session: PlaybackSession = .shared) {
        self.engine = engine
        self.managesSession = managesSession
        self.session = session
        engine.attach(node)
        engine.attach(timePitch)
        // A listen on the microphone, a route change or a call stops the engine under a recording that still reads as playing.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeAfterConfigurationChange() }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    /// Keeps `pausedAt` near the playing position even when no screen reads `position`: a stopped engine reports no render time, and
    /// the resume after it then starts from this.
    private func followPosition() {
        positionTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.currentPosition() }
        }
        RunLoop.main.add(timer, forMode: .common)
        positionTimer = timer
    }

    /// The engine stopped while the recording was playing: start it again and carry on from where the recording was.
    private func resumeAfterConfigurationChange() {
        guard isPlaying, !engine.isRunning else { return }
        let at = currentPosition()
        engine.prepare()
        guard (try? engine.start()) != nil else {
            node.stop()
            run = run.after(.startFailed)
            pausedAt = at
            endedSounding()
            return
        }
        restart(at: at)
        followPosition()
    }

    var sampleRate: Double { file?.processingFormat.sampleRate ?? 44_100 }
    /// Reads `fileURL`, which is observed, so a view that shows this updates when a file loads.
    var hasFile: Bool { fileURL != nil }

    /// Opens a file, stopping whatever played. A and B start at a quarter and five eighths of the way, as the design shows.
    func load(_ url: URL) throws {
        stop()
        let opened = try AVAudioFile(forReading: url)
        file = opened
        fileURL = url
        duration = Double(opened.length) / opened.processingFormat.sampleRate
        loopA = duration * 0.25
        loopB = duration * 0.625
        pausedAt = 0
        if connected { engine.disconnectNodeOutput(node); engine.disconnectNodeOutput(timePitch) }
        try engine.connectNode(node, to: timePitch, format: opened.processingFormat)
        try engine.connectNode(timePitch, to: engine.mainMixerNode, format: opened.processingFormat)
        connected = true
        waveform = Self.waveform(of: opened)
    }

    func unload() {
        stop()
        file = nil
        fileURL = nil
        duration = 0
        waveform = []
    }

    func play() {
        guard file != nil, !isPlaying else { return }
        run = run.after(.start)
        if managesSession { session.claim(by: self, mixesWithOthers: false, onSystemEvent: { [weak self] in self?.systemEvent($0) }) }
        if !engine.isRunning {
            engine.prepare()
            do { try engine.start() } catch { run = run.after(.startFailed); endedSounding(); return }
        }
        schedule(from: loops ? max(loopA, min(pausedAt, loopB)) : pausedAt)
        guard (try? node.playAudio()) != nil else { run = run.after(.startFailed); endedSounding(); return }
        run = run.after(.started)
        followPosition()
        if !practiceCounted {
            practiceCounted = true
            Analytics.shared.signal(.practiceStarted(.playAlong))
        }
    }

    func pause() {
        guard run != .stopped else { return }
        if isPlaying { pausedAt = currentPosition(); node.stop() }
        run = run.after(.stop)
        endedSounding()
    }

    /// iOS stopped or gave back the audio (`PlaybackSession`'s one observer). The recording shows Play at the place it was; when iOS says
    /// it may resume, it plays on from there by itself (the captain's answer, carry-on), and otherwise it stays paused.
    func systemEvent(_ event: AudioRunEvent) {
        switch event {
        case .systemStopped:
            guard isPlaying else { return }
            pausedAt = currentPosition()
            node.stop()
            positionTimer?.invalidate()
            positionTimer = nil
            run = run.after(event)
        case .systemResumed(let shouldResume):
            guard run == .suspended else { return }
            if shouldResume { play() } else { run = run.after(event); endedSounding() }
        default: break
        }
    }

    func toggle() { isPlaying ? pause() : play() }

    func stop() {
        if isPlaying { node.stop() }
        run = run.after(.stop)
        endedSounding()
        pausedAt = 0
        practiceCounted = false
        segments = []
    }

    func seek(to seconds: Double) {
        let target = max(0, min(seconds, duration))
        if isPlaying { restart(at: target) } else { pausedAt = target }
    }

    /// Moves A or B. The two keep at least a second apart and the loop restarts from A when it is playing.
    func setLoop(a: Double? = nil, b: Double? = nil) {
        if let a { loopA = max(0, min(a, loopB - 1)) }
        if let b { loopB = min(duration, max(b, loopA + 1)) }
        if isPlaying, loops { restart(at: loopA) }
    }

    /// The recording is done sounding: its position stops being followed and the audio session goes, unless the click or the pad
    /// still hold it.
    private func endedSounding() {
        positionTimer?.invalidate()
        positionTimer = nil
        if managesSession { session.release(by: self) }
    }

    // MARK: - Scheduling

    private func restart(at seconds: Double) {
        node.stop()
        schedule(from: seconds)
        try? node.playAudio()
    }

    private func schedule(from seconds: Double) {
        guard let file else { return }
        generation += 1
        segments = []
        timelineCursor = 0
        let rate = file.processingFormat.sampleRate
        let start = AVAudioFramePosition(max(0, seconds) * rate)
        if loops {
            let a = AVAudioFramePosition(loopA * rate)
            let b = min(file.length, AVAudioFramePosition(loopB * rate))
            guard b > a else { return }
            // Two ahead: the next segment is queued while this one plays, so the join renders without a gap.
            queueLoop(file: file, from: min(max(start, a), b - 1), a: a, b: b, generation: generation)
            queueLoop(file: file, from: a, a: a, b: b, generation: generation)
        } else {
            let length = AVAudioFrameCount(max(0, file.length - start))
            guard length > 0 else { return }
            // The node calls this when it is stopped too (pause, seek, a loop switch); only the file's own end counts,
            // so the closure holds the generation it was scheduled in (`generation` alone would read the property).
            let scheduled = generation
            append(file: file, from: start, length: length, generation: scheduled) { [weak self] in
                guard let self, self.generation == scheduled, self.isPlaying else { return }
                self.run = self.run.after(.stop)
                self.endedSounding()
                self.pausedAt = 0
                self.practiceCounted = false
                self.segments = []
            }
        }
    }

    private func queueLoop(file: AVAudioFile, from: AVAudioFramePosition, a: AVAudioFramePosition, b: AVAudioFramePosition, generation: Int) {
        append(file: file, from: from, length: AVAudioFrameCount(b - from), generation: generation) { [weak self] in
            guard let self, self.generation == generation, self.isPlaying else { return }
            self.queueLoop(file: file, from: a, a: a, b: b, generation: generation)
        }
    }

    private func append(file: AVAudioFile, from: AVAudioFramePosition, length: AVAudioFrameCount, generation: Int, then: @escaping @MainActor () -> Void) {
        segments.append((timeline: timelineCursor, file: from, length: length))
        timelineCursor += AVAudioFramePosition(length)
        node.scheduleSegment(file, startingFrame: from, frameCount: length, at: nil, completionCallbackType: .dataConsumed) { _ in
            Task { @MainActor in then() }
        }
    }

    private func currentPosition() -> Double {
        guard isPlaying, let file else { return pausedAt }
        // An engine that renders into memory (`AudioOutput`) gives a render time with no valid sample time from its start
        // until its first render, and asking the node for its player time then throws.
        guard let nodeTime = node.lastRenderTime, nodeTime.isSampleTimeValid, let playerTime = node.playerTime(forNodeTime: nodeTime) else { return pausedAt }
        let played = playerTime.sampleTime
        guard let segment = segments.last(where: { $0.timeline <= played }) else { return pausedAt }
        let frame = segment.file + min(played - segment.timeline, AVAudioFramePosition(segment.length))
        // Kept so a stopped engine, which no longer reports a render time, can be resumed from here.
        pausedAt = Double(frame) / file.processingFormat.sampleRate
        return pausedAt
    }

    // MARK: - Waveform

    /// 48 loudness bars, each the RMS of a slice at that point of the file, scaled so the loudest bar is 1.
    nonisolated static func waveform(of file: AVAudioFile, bars: Int = waveformBars) -> [Float] {
        let format = file.processingFormat
        let length = file.length
        guard length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8_192) else { return [] }
        var levels: [Float] = []
        for bar in 0..<bars {
            let start = AVAudioFramePosition(Double(bar) / Double(bars) * Double(length))
            file.framePosition = start
            let count = AVAudioFrameCount(min(8_192, length - start))
            guard count > 0, (try? file.read(into: buffer, frameCount: count)) != nil, let channel = buffer.floatChannelData?[0] else {
                levels.append(0); continue
            }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += channel[i] * channel[i] }
            levels.append(sqrt(sum / Float(max(1, buffer.frameLength))))
        }
        file.framePosition = 0
        let peak = levels.max() ?? 0
        return peak > 0 ? levels.map { max(0.06, $0 / peak) } : levels
    }
}

extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int { Swift.min(range.upperBound, Swift.max(range.lowerBound, self)) }
}

/// Seconds as "m:ss".
func plClock(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded(.down)))
    return "\(s / 60):" + String(format: "%02d", s % 60)
}
