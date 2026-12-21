import AVFoundation
import Observation

/// The pad (PLS-329): a soft sound held in the song's key under the band, made on this device by `PadSound`. Stage mode turns it on
/// at the person's tap, never by itself; each song change then fades it across to that song's key, and a song in the same key keeps it
/// sounding as it was. Each key loops on a player node of its own, and `PadMix` sets the nodes' volumes as the keys cross.
@Observable @MainActor
public final class PadEngine {
    /// The app plays one pad at a time. A launch with `-plSilentAudio` plays it into memory (`AudioOutput`).
    public static let shared = PadEngine(engine: AudioOutput.engine(), managesSession: AudioOutput.managesSession)
    /// From silence to full when it is turned on.
    nonisolated static let fadeIn: TimeInterval = 2
    /// From one song's key to the next.
    nonisolated static let crossfade: TimeInterval = 4
    /// From full to silence when it is turned off or stage mode ends.
    nonisolated static let fadeOut: TimeInterval = 3
    /// How often the fades move on while it plays.
    static let tickInterval: TimeInterval = 1 / 30
    /// The rendered loops kept for keys played lately, so going back to one starts at once.
    static let keptLoops = 3

    /// The key the pad plays or is fading to, as the song names it; nil while it is off.
    public private(set) var key: String?
    public var isOn: Bool { key != nil }
    /// Where the pad's engine stands, including a stop by iOS (a call): one value, moved only by `AudioRun.after`. The pad stays on while
    /// suspended; it carries on when iOS says it may, and otherwise at the next song (`follow`).
    public private(set) var run = AudioRun.stopped

    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private let managesSession: Bool
    @ObservationIgnored private let ticksItself: Bool
    @ObservationIgnored private var mix = PadMix()
    /// The pitch class the pad is going to once its loop is ready; nil while off or on a song with no readable key.
    @ObservationIgnored private var wanted: Int?
    @ObservationIgnored private var nodes: [AVAudioPlayerNode] = []
    @ObservationIgnored private var sounding: [Int: AVAudioPlayerNode] = [:]
    @ObservationIgnored private var loops: [Int: AVAudioPCMBuffer] = [:]
    @ObservationIgnored private var loopOrder: [Int] = []
    @ObservationIgnored private var format: AVAudioFormat?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick: TimeInterval?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// The loop being made for `wanted`, if any; a test awaits it.
    @ObservationIgnored private(set) var rendering: Task<Void, Never>?
    /// How many loops have been handed to the player nodes; the offline tests wait until the nodes have taken them all.
    @ObservationIgnored private(set) var loopsHandedOver = 0

    /// `engine` is the test rig's hook for offline rendering, where `ticksItself` is false and the test moves the fades with
    /// `advance(by:)`; `managesSession` is false there, so a test never starts the Mac's audio output (see ios/README.md).
    public init(engine: AVAudioEngine = AVAudioEngine(), managesSession: Bool = true, ticksItself: Bool = true) {
        self.engine = engine
        self.managesSession = managesSession
        self.ticksItself = ticksItself
        let center = NotificationCenter.default
        // A route or sample-rate change stops the engine. A call is not one: `PlaybackSession` sends `systemEvent` for that.
        observers.append(
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resume(afterSystemStop: false) }
            })
    }

    /// iOS stopped or gave back the audio (`PlaybackSession`'s one observer).
    public func systemEvent(_ event: AudioRunEvent) {
        switch event {
        case .systemStopped:
            run = run.after(event)
        case .systemResumed(let shouldResume):
            guard run == .suspended else { return }
            if shouldResume { resume() }
        default: break
        }
    }

    /// The nodes the pad plays on, for the offline tests to listen to.
    var playerNodes: [AVAudioPlayerNode] { nodes }

    /// Turns the pad on in `key`, fading in, or off, fading out.
    public func toggle(key: String) {
        if isOn { stop() } else { start(key: key) }
    }

    /// Fades the pad in, in `key`.
    public func start(key: String) {
        guard !isOn else { return follow(key: key) }
        run = run.after(.start)
        guard prepareEngine() else {
            run = run.after(.startFailed)
            return
        }
        run = run.after(.started)
        self.key = key
        go(to: PadSound.pitchClass(ofKey: key), over: Self.fadeIn)
    }

    /// While the pad is on, fades it across to `key`; a key it already plays changes nothing.
    public func follow(key: String) {
        guard isOn else { return }
        self.key = key
        // After a call iOS may not offer to resume; the next song brings the pad back.
        resume()
        let pitchClass = PadSound.pitchClass(ofKey: key)
        guard pitchClass != wanted else { return }
        go(to: pitchClass, over: Self.crossfade)
    }

    /// Fades the pad out; the engine stops once it is silent.
    public func stop() {
        guard isOn else { return }
        key = nil
        wanted = nil
        mix.fadeOut(over: Self.fadeOut)
        if mix.isSilent { shutDown() }
    }

    /// Moves the fades `seconds` on and sets the nodes' volumes to match. The pad's own timer calls it while it plays.
    public func advance(by seconds: TimeInterval) {
        mix.advance(by: seconds)
        settleNodes()
        if mix.isSilent && !isOn { shutDown() }
    }

    // MARK: Playing

    private func go(to pitchClass: Int?, over seconds: TimeInterval) {
        wanted = pitchClass
        guard let pitchClass else {
            // A song with no key the pad can read: the pad goes quiet until a song that has one.
            mix.fadeOut(over: seconds)
            return
        }
        if loops[pitchClass] != nil {
            begin(pitchClass, over: seconds)
            return
        }
        // Making a loop takes a moment; the key sounding now holds until the new one is ready, so the two cross with no gap.
        let sampleRate = format?.sampleRate ?? SilentAudioEngine.sampleRate
        rendering = Task { [weak self] in
            let loop = await Task.detached(priority: .userInitiated) { PadSound.render(pitchClass: pitchClass, sampleRate: sampleRate) }.value
            guard let self, self.wanted == pitchClass else { return }
            self.keep(loop, for: pitchClass)
            self.begin(pitchClass, over: seconds)
        }
    }

    private func begin(_ pitchClass: Int, over seconds: TimeInterval) {
        mix.fade(to: pitchClass, over: seconds)
        settleNodes()
        startTicking()
    }

    /// Gives each sounding key a node playing its loop, stops the nodes of keys gone silent, and sets every volume from the mix.
    private func settleNodes() {
        let keys = Set(mix.layers.map(\.pitchClass))
        for (pitchClass, node) in sounding where !keys.contains(pitchClass) {
            node.stop()
            sounding[pitchClass] = nil
        }
        for layer in mix.layers {
            if sounding[layer.pitchClass] == nil, let loop = loops[layer.pitchClass],
                let node = nodes.first(where: { node in !sounding.values.contains { $0 === node } })
            {
                node.volume = 0
                play(loop, on: node)
                sounding[layer.pitchClass] = node
            }
            sounding[layer.pitchClass]?.volume = layer.gain
        }
    }

    private func play(_ loop: AVAudioPCMBuffer, on node: AVAudioPlayerNode) {
        node.scheduleBuffer(loop, at: nil, options: .loops, completionHandler: nil)
        loopsHandedOver += 1
        try? node.playAudio()
    }

    private func keep(_ loop: (left: [Float], right: [Float]), for pitchClass: Int) {
        guard let format, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loop.left.count)) else { return }
        buffer.frameLength = buffer.frameCapacity
        for (channel, samples) in [loop.left, loop.right].enumerated() {
            samples.withUnsafeBufferPointer { buffer.floatChannelData![channel].update(from: $0.baseAddress!, count: samples.count) }
        }
        loops[pitchClass] = buffer
        loopOrder.removeAll { $0 == pitchClass }
        loopOrder.append(pitchClass)
        // Forget the loop played longest ago, unless it still sounds.
        while loopOrder.count > Self.keptLoops, let old = loopOrder.first(where: { sounding[$0] == nil && $0 != pitchClass }) {
            loopOrder.removeAll { $0 == old }
            loops[old] = nil
        }
    }

    // MARK: Engine

    /// Claims the session, attaches the nodes the first time and starts the engine; false when the engine cannot start.
    private func prepareEngine() -> Bool {
        if managesSession { PlaybackSession.shared.claim(by: self, onSystemEvent: { [weak self] in self?.systemEvent($0) }) }
        if nodes.isEmpty {
            let rate = engine.mainMixerNode.outputFormat(forBus: 0).sampleRate
            guard let format = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : SilentAudioEngine.sampleRate, channels: 2) else {
                return releaseSession()
            }
            var made: [AVAudioPlayerNode] = []
            for _ in 0..<PadMix.most {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                made.append(node)
                guard (try? engine.connectNode(node, to: engine.mainMixerNode, format: format)) != nil else {
                    for node in made { engine.detach(node) }
                    return releaseSession()
                }
            }
            self.format = format
            nodes = made
        }
        guard !engine.isRunning else { return true }
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            return releaseSession()
        }
    }

    /// Lets the session go after the engine could not start; always false.
    private func releaseSession() -> Bool {
        if managesSession { PlaybackSession.shared.release(by: self) }
        return false
    }

    private func shutDown() {
        timer?.invalidate()
        timer = nil
        lastTick = nil
        rendering?.cancel()
        rendering = nil
        for node in nodes { node.stop() }
        sounding = [:]
        mix = PadMix()
        run = run.after(.stop)
        // A test's offline engine keeps running for the next render.
        if ticksItself { engine.stop() }
        if managesSession { PlaybackSession.shared.release(by: self) }
    }

    private func startTicking() {
        guard ticksItself, timer == nil else { return }
        lastTick = nil
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastTick = now }
        guard let last = lastTick else { return }
        advance(by: now - last)
    }

    /// After a route change or a call the engine has stopped: start it again and play each sounding key's loop from its top.
    /// `afterSystemStop` is false for a route change, which must not start the engine while iOS still holds the audio for a call.
    private func resume(afterSystemStop: Bool = true) {
        guard !mix.isSilent, !engine.isRunning, afterSystemStop || run != .suspended else { return }
        if managesSession { PlaybackSession.shared.claim(by: self, onSystemEvent: { [weak self] in self?.systemEvent($0) }) }
        // A song change during a call tries the engine, which fails while iOS holds the audio: the pad then stays suspended, so iOS's
        // offer to resume still finds it, and a song change after a call iOS never ended tries again.
        let wasSuspended = run == .suspended
        do { try engine.start() } catch {
            if !wasSuspended { run = run.after(.startFailed) }
            return
        }
        if run == .suspended || run == .failed { run = run.after(.start) }
        if run == .starting { run = run.after(.started) }
        for (pitchClass, node) in sounding {
            node.stop()
            if let loop = loops[pitchClass] { play(loop, on: node) }
        }
        settleNodes()
    }
}
