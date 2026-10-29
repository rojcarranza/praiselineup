import AVFoundation
import Observation

/// Tap tempo as in the design kit: taps within 2.5 s, the last five of them, tempo from their average interval.
struct TapTempo: Equatable {
    static let window: TimeInterval = 2.5
    static let maxTaps = 5
    private(set) var taps: [TimeInterval] = []

    /// Records a tap at `time` (seconds on any clock) and returns the tempo once two taps are in the window.
    /// A single tap only starts the window.
    mutating func tap(at time: TimeInterval) -> Int? {
        taps = (taps.filter { time - $0 < Self.window } + [time]).suffix(Self.maxTaps)
        guard taps.count > 1, let first = taps.first, let last = taps.last else { return nil }
        let interval = (last - first) / Double(taps.count - 1)
        return MetronomeEngine.clamp(bpm: Int((60 / interval).rounded()))
    }
}

/// The click (tech spec 8): one shared metronome, scheduled on the audio clock through `ClickPlayer`.
/// Views read `beatPosition(at:)` from a `TimelineView(.animation)` so the beat lights follow the sound, not a timer.
@Observable @MainActor
final class MetronomeEngine {
    /// The app plays one click at a time.
    static let shared = MetronomeEngine()
    nonisolated static let bpmRange = 30...250
    nonisolated static let countInRange = 0...2
    /// How often the lookahead is topped up.
    static let schedulingInterval: TimeInterval = 0.1

    nonisolated static func clamp(bpm: Int) -> Int { min(max(bpm, bpmRange.lowerBound), bpmRange.upperBound) }

    private var storedBPM = 120

    /// Beats per minute, clamped to `bpmRange`. Changing it while playing keeps the phase: the next click lands
    /// one new interval after the last scheduled one.
    var bpm: Int {
        get { storedBPM }
        set {
            let clamped = Self.clamp(bpm: newValue)
            guard clamped != storedBPM else { return }
            storedBPM = clamped
            if isPlaying, let player, var schedule = player.schedule {
                schedule.bpm = Double(clamped)
                player.change(schedule: schedule)
            }
        }
    }
    private var storedBeatsPerBar = 4
    private var storedCountInBars = 1

    // Clamped in explicit setters: under @Observable a `didSet` that reassigns its own property re-enters the
    // macro's setter and recurses forever.
    var beatsPerBar: Int {
        get { storedBeatsPerBar }
        set { storedBeatsPerBar = max(newValue, 1) }
    }
    var countInBars: Int {
        get { storedCountInBars }
        set { storedCountInBars = min(max(newValue, Self.countInRange.lowerBound), Self.countInRange.upperBound) }
    }
    private(set) var isPlaying = false

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var player: ClickPlayer?
    @ObservationIgnored private var scheduler: Timer?
    @ObservationIgnored private var tapTempo = TapTempo()
    @ObservationIgnored private var configurationObserver: NSObjectProtocol?

    init() {
        configurationObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.engineConfigurationChanged() }
        }
    }

    /// Starts the click with these settings (or the current ones), restarting if it is already playing.
    func start(bpm: Int? = nil, beatsPerBar: Int? = nil, countInBars: Int? = nil) {
        if isPlaying { stop() }
        if let bpm { self.bpm = bpm }
        if let beatsPerBar { self.beatsPerBar = beatsPerBar }
        if let countInBars { self.countInBars = countInBars }
        let session = AVAudioSession.sharedInstance()
        // Errors are ignored: the simulator has no real session and the click still renders.
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        guard let player = try? self.player ?? ClickPlayer(engine: engine, sampleRate: session.sampleRate > 0 ? session.sampleRate : 48_000) else { return }
        self.player = player
        player.outputLatency = session.outputLatency
        engine.prepare()
        do {
            try engine.start()
            try player.start(schedule: schedule(countInBars: self.countInBars, sampleRate: player.sampleRate))
        } catch {
            engine.stop()
            return
        }
        isPlaying = true
        let timer = Timer(timeInterval: Self.schedulingInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleAhead() }
        }
        RunLoop.main.add(timer, forMode: .common)
        scheduler = timer
    }

    func stop() {
        scheduler?.invalidate()
        scheduler = nil
        player?.stop()
        engine.stop()
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    func toggle(bpm: Int? = nil, beatsPerBar: Int? = nil, countInBars: Int? = nil) {
        if isPlaying { stop() } else { start(bpm: bpm, beatsPerBar: beatsPerBar, countInBars: countInBars) }
    }

    /// Tap tempo: sets `bpm` from the recent taps once there are two of them.
    func tap(at date: Date = .now) {
        if let tapped = tapTempo.tap(at: date.timeIntervalSinceReferenceDate) { bpm = tapped }
    }

    /// The beat sounding at `date` on the audio clock; nil when stopped. Not observable: poll it every frame.
    func beatPosition(at date: Date = .now) -> BeatPosition? {
        guard isPlaying else { return nil }
        return player?.currentBeat(at: date)
    }

    var isCountingIn: Bool { beatPosition()?.isCountIn == true }

    private func schedule(countInBars: Int, sampleRate: Double) -> ClickSchedule {
        ClickSchedule(bpm: Double(bpm), beatsPerBar: beatsPerBar, countInBars: countInBars, sampleRate: sampleRate,
                      startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
    }

    private func scheduleAhead() {
        guard isPlaying, let player, let now = player.currentSampleTime else { return }
        player.scheduleBeats(until: now + Int64(ClickPlayer.lookahead * player.sampleRate))
    }

    /// A route or sample-rate change stops the engine; start it again and resume the click without a count-in.
    private func engineConfigurationChanged() {
        guard isPlaying, !engine.isRunning, let player else { return }
        do {
            try engine.start()
            try player.start(schedule: schedule(countInBars: 0, sampleRate: player.sampleRate))
        } catch {
            stop()
        }
    }
}
