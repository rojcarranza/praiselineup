import AVFoundation
import Observation

/// Tap tempo as in the design kit: taps within 2.5 s, the last five of them, tempo from their average interval.
public struct TapTempo: Equatable, Sendable {
    public static let window: TimeInterval = 2.5
    static let maxTaps = 5
    private(set) var taps: [TimeInterval] = []

    /// Records a tap at `time` (seconds on any clock) and returns the tempo once two taps are in the window.
    /// A single tap only starts the window.
    public mutating func tap(at time: TimeInterval) -> Int? {
        taps = (taps.filter { time - $0 < Self.window } + [time]).suffix(Self.maxTaps)
        guard taps.count > 1, let first = taps.first, let last = taps.last else { return nil }
        let interval = (last - first) / Double(taps.count - 1)
        return MetronomeEngine.clamp(bpm: Int((60 / interval).rounded()))
    }
}

/// The click (tech spec 8): one shared metronome, scheduled on the audio clock through `ClickPlayer`.
/// Views read `beatPosition(at:)` from a `TimelineView(.animation)` so the beat lights follow the sound, not a timer.
@Observable @MainActor
public final class MetronomeEngine {
    /// The app plays one click at a time. A launch with `-plSilentAudio` plays it into memory (`AudioOutput`).
    public static let shared = MetronomeEngine(engine: AudioOutput.engine(), managesSession: AudioOutput.managesSession)
    nonisolated static let bpmRange = 30...250
    nonisolated static let countInRange = 0...2
    /// How often the player tops its beats up, on a queue of its own, and the engine reads where the player is.
    static let schedulingInterval = ClickPlayer.topUpInterval

    public nonisolated static func clamp(bpm: Int) -> Int { min(max(bpm, bpmRange.lowerBound), bpmRange.upperBound) }

    private var storedBPM = 120

    /// Beats per minute, clamped to `bpmRange`. Changing it while playing keeps the phase: the next click lands
    /// one new interval after the last scheduled one.
    public var bpm: Int {
        get { storedBPM }
        set {
            let clamped = Self.clamp(bpm: newValue)
            guard clamped != storedBPM else { return }
            storedBPM = clamped
            if isPlaying, let player, var schedule = player.schedule {
                schedule.bpm = Double(clamped * ticksPerBeat)
                player.change(schedule: schedule)
            }
        }
    }
    private var storedMeter = Meter(time: "4/4")
    private var storedCountInBars = 1
    private var storedSound = MetronomeSound.click
    private var storedVolume = MetronomeEngine.defaultVolume
    @ObservationIgnored private var soundOverride: MetronomeSound?
    @ObservationIgnored private let defaults: UserDefaults

    // Clamped in explicit setters: under @Observable a `didSet` that reassigns its own property re-enters the
    // macro's setter and recurses forever.
    /// The time signature, such as "6/8". Change it while stopped; `start` sets it.
    public var time: String {
        get { "\(storedMeter.numerator)/\(storedMeter.denominator)" }
        set { storedMeter = Meter(time: newValue) }
    }
    public var meter: Meter { storedMeter }
    /// The number over the line: how many beat lights show.
    public var beatsPerBar: Int { storedMeter.lights }
    public var countInBars: Int {
        get { storedCountInBars }
        set { storedCountInBars = min(max(newValue, Self.countInRange.lowerBound), Self.countInRange.upperBound) }
    }

    /// The sound the metronome plays, kept on this phone. Changing it while playing carries on in the new sound
    /// from the top of a bar, without a count-in. A screen that asks for a sound of its own (`start(sound:)`) overrides it while it plays.
    public var sound: MetronomeSound {
        get { storedSound }
        set {
            guard newValue != storedSound else { return }
            storedSound = newValue
            defaults.set(newValue.rawValue, forKey: Self.soundKey)
            if isPlaying { resume() }
        }
    }
    /// The sound that sounds now. A band counts in with sticks and plays its own drums, so the click runs in eighths as a drum beat does.
    var playingSound: MetronomeSound { band != nil ? .drums : soundOverride ?? storedSound }
    /// The band that plays the song with the click, or nil (PLS-489). Changing it while playing carries on from the top of a bar, without a count-in.
    public private(set) var band: BandArranger?
    /// True while a band plays.
    var bandPlays: Bool { isPlaying && band != nil }

    /// Plays this band from now, or none. It resumes the click from the top of the next bar, as a change of sound does.
    /// A band switched on once the click has passed the song's end plays the song from its top.
    public func setBand(_ arranger: BandArranger?) {
        guard arranger != nil || band != nil else { return }
        let switchedOn = band == nil
        band = arranger
        if isPlaying { resume(bandFromTopPastEnd: switchedOn) }
    }

    /// The volume, 0.1...1, kept on this phone. The gain follows the square of it, so the slider moves the loudness evenly.
    public var volume: Double {
        get { storedVolume }
        set {
            storedVolume = min(max(newValue, Self.volumeRange.lowerBound), Self.volumeRange.upperBound)
            defaults.set(storedVolume, forKey: Self.volumeKey)
            player?.gain = Self.gain(volume: storedVolume)
        }
    }
    public nonisolated static let volumeRange = 0.1...1.0
    /// Where the slider starts: the captain chose 80% when approving the plan; the sounds themselves are louder than before.
    nonisolated static let defaultVolume = 0.8
    nonisolated static func gain(volume: Double) -> Float { Float(volume * volume) }
    nonisolated static let defaultSound = MetronomeSound.click
    nonisolated static let soundKey = "metronomeSound", volumeKey = "metronomeVolume"

    /// This device is erased (`DeviceErase`): the sound and the volume go back to a new install's, and neither is kept.
    public func forgetChoices() {
        sound = Self.defaultSound
        volume = Self.defaultVolume
        // Both setters wrote their value back; a new install keeps none.
        defaults.removeObject(forKey: Self.soundKey)
        defaults.removeObject(forKey: Self.volumeKey)
    }

    private var ticksPerBeat: Int { storedMeter.ticksPerBeat(for: playingSound) }
    /// Where the click stands, including a stop by iOS (a call): one value, moved only by `AudioRun.after`.
    public private(set) var run = AudioRun.stopped
    /// True only while the click sounds; a click iOS stopped reads as stopped, and carries on by itself when iOS says it may.
    public var isPlaying: Bool { run.isSounding }
    /// Who started the click that plays, or stopped. Read it through `isPlaying(for:)` and `songBeat(for:)`.
    public private(set) var state = ClickState.stopped
    /// True while the click plays and `owner` started it: a screen shows and follows only its own click.
    public func isPlaying(for owner: ClickOwner) -> Bool { isPlaying && state.isRunning(for: owner) }

    @ObservationIgnored private let engine: AVAudioEngine
    @ObservationIgnored private let managesSession: Bool
    @ObservationIgnored private var player: ClickPlayer?
    @ObservationIgnored private var follower: Timer?
    @ObservationIgnored private var tapTempo = TapTempo()
    @ObservationIgnored private var configurationObserver: NSObjectProtocol?
    /// The song beats played before the click last resumed from the top of a bar, which start its schedule again at beat 0.
    @ObservationIgnored private var resumedAtSongBeat = 0
    /// The song beats a practice loop plays over and over (PLS-751), or nil while the song plays through. `start` and `stop` end it.
    private(set) var loopBeats: Range<Int>?
    /// The loop's passes played before the click last resumed, which starts its beats again from the loop's first beat.
    @ObservationIgnored private var loopPassesBefore = 0
    /// The beat last heard sounding, read while the engine runs: a route change stops the engine before the click resumes, and a stopped engine has no render time.
    @ObservationIgnored private var lastSounding: BeatPosition?

    /// `engine` is the test rig's hook for offline rendering; `managesSession` is false there, so a test never starts the
    /// Mac's audio output, which takes in nothing while the Mac is in a dark wake (see ios/README.md).
    public init(defaults: UserDefaults = PracticeDefaults.current, engine: AVAudioEngine = AVAudioEngine(), managesSession: Bool = true) {
        self.defaults = defaults
        self.engine = engine
        self.managesSession = managesSession
        storedSound = defaults.string(forKey: Self.soundKey).flatMap(MetronomeSound.init(rawValue:)) ?? Self.defaultSound
        if let saved = defaults.object(forKey: Self.volumeKey) as? Double {
            storedVolume = min(max(saved, Self.volumeRange.lowerBound), Self.volumeRange.upperBound)
        }
        configurationObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.engineConfigurationChanged() }
        }
    }

    /// Starts with these settings (or the current ones), restarting if it is already playing.
    /// `sound` plays instead of the chosen one for this run, as on the drummer's stage panel, which never plays a drum beat.
    public func start(owner: ClickOwner, bpm: Int? = nil, time: String? = nil, countInBars: Int? = nil, sound: MetronomeSound? = nil, band: BandArranger? = nil)
    {
        if run != .stopped { stop() }
        run = run.after(.start)
        self.band = band
        resumedAtSongBeat = 0
        lastSounding = nil
        endLoop()
        soundOverride = sound
        if let bpm { self.bpm = bpm }
        if let time { self.time = time }
        if let countInBars { self.countInBars = countInBars }
        var sampleRate = 48_000.0
        var outputLatency: TimeInterval = 0
        if managesSession {
            PlaybackSession.shared.claim(by: self, onSystemEvent: { [weak self] in self?.systemEvent($0) })
            #if os(iOS)
                let session = AVAudioSession.sharedInstance()
                if session.sampleRate > 0 { sampleRate = session.sampleRate }
                outputLatency = session.outputLatency
            #endif
        }
        guard let player = try? self.player ?? ClickPlayer(engine: engine, sampleRate: sampleRate) else {
            run = run.after(.startFailed)
            releaseSession()
            return
        }
        self.player = player
        player.pattern = MetronomePattern(sound: playingSound, meter: storedMeter)
        player.band = band
        player.loopTicks = nil
        player.gain = Self.gain(volume: storedVolume)
        player.prepare()
        player.outputLatency = outputLatency
        engine.prepare()
        do {
            try engine.start()
            try player.start(schedule: schedule(countInBars: self.countInBars, sampleRate: player.sampleRate))
        } catch {
            engine.stop()
            run = run.after(.startFailed)
            releaseSession()
            return
        }
        run = run.after(.started)
        state = state.after(.start(owner))
        let timer = Timer(timeInterval: Self.schedulingInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPlayer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        follower = timer
    }

    public func stop() {
        follower?.invalidate()
        follower = nil
        player?.stop()
        engine.stop()
        run = run.after(.stop)
        state = state.after(.stopAll)
        endLoop()
        releaseSession()
    }

    /// A screen's own stop, or its leaving: stops the click only when `owner` started it.
    public func stop(for owner: ClickOwner) {
        if run != .stopped, state.after(.ownerLeft(owner)) == .stopped { stop() }
    }

    private func releaseSession() {
        if managesSession { PlaybackSession.shared.release(by: self) }
    }

    /// Tap tempo: sets `bpm` from the recent taps once there are two of them.
    /// Returns the tapped tempo, or nil for a first tap, which only starts the window: a caller saves a tempo only when one comes back,
    /// never the engine's tempo from the last run.
    @discardableResult
    public func tap(at date: Date = .now) -> Int? {
        guard let tapped = tapTempo.tap(at: date.timeIntervalSinceReferenceDate) else { return nil }
        bpm = tapped
        return tapped
    }

    /// The beat sounding at `date` on the audio clock; nil when stopped. Not observable: poll it every frame.
    /// `beatInBar` is the beat light to show: the beat, or in 6/8 the eighth note of the six.
    public func beatPosition(at date: Date = .now) -> BeatPosition? {
        guard isPlaying, var position = player?.currentBeat(at: date) else { return nil }
        position.beatInBar = storedMeter.light(tick: position.beatInBar, sound: playingSound)
        return position
    }

    /// The song beat as `songBeat(at:)` reads it, or nil unless `owner` started the click that plays.
    public func songBeat(for owner: ClickOwner, at date: Date = .now) -> Int? {
        isPlaying(for: owner) ? songBeat(at: date) : nil
    }

    /// The beat of the song sounding at `date`, counted in beat lights from the first beat after the count-in (0 is the first beat of the song);
    /// nil while the click is stopped or counting in. `ChordTimeline` looks the chord up by it.
    public func songBeat(at date: Date = .now) -> Int? {
        rawSongBeat(at: date).map { beat in loopBeats.map { Self.wrapped(beat, in: $0) } ?? beat }
    }

    /// The song beat counted on from the last start or resume, before a loop takes it back to its first beat.
    private func rawSongBeat(at date: Date = .now) -> Int? {
        guard isPlaying, let player, let schedule = player.schedule, let position = player.currentBeat(at: date), !position.isCountIn else { return nil }
        return resumedAtSongBeat + Self.songBeat(index: position.index, countInTicks: schedule.countInBeats, meter: storedMeter, sound: playingSound)
    }

    // MARK: Practice loop (PLS-751)

    /// Plays song beats `beats` over and over: the click, the band and the light go from the range's first beat at the top of the next bar,
    /// and back to it after its last beat with no gap. nil ends the loop, and the song plays on from the next bar of the section it was in.
    public func loop(_ beats: Range<Int>?) {
        let beats = beats.flatMap { $0.isEmpty ? nil : $0 }
        guard beats != loopBeats else { return }
        let carryOn = songBeat()
        loopBeats = beats
        loopPassesBefore = 0
        guard isPlaying, player?.schedule != nil else { return }
        if let beats {
            resume(atSongBeat: beats.lowerBound)
        } else if let carryOn {
            let bar = max(storedMeter.lights, 1)
            resume(atSongBeat: (carryOn / bar + 1) * bar)
        }
    }

    /// How many times the loop has been played through since it started, while `owner`'s click plays it; nil with no loop.
    public func loopPasses(for owner: ClickOwner, at date: Date = .now) -> Int? {
        guard isPlaying(for: owner), let loop = loopBeats else { return nil }
        guard let raw = rawSongBeat(at: date), raw >= loop.lowerBound else { return loopPassesBefore }
        return loopPassesBefore + (raw - loop.lowerBound) / loop.count
    }

    /// `beat` inside `loop`: past its end it counts again from its first beat.
    public nonisolated static func wrapped(_ beat: Int, in loop: Range<Int>) -> Int {
        beat < loop.upperBound ? beat : loop.lowerBound + (beat - loop.lowerBound) % loop.count
    }

    private func endLoop() {
        loopBeats = nil
        loopPassesBefore = 0
    }

    /// The song beat of click step `index` (the count-in's steps come first): a step is a beat light, or a part of one for a drum beat's
    /// eighth notes, and a light is `ticksPerBar / lights` steps.
    public nonisolated static func songBeat(index: Int, countInTicks: Int, meter: Meter, sound: MetronomeSound) -> Int {
        let ticksPerLight = max(meter.ticksPerBar(for: sound) / max(meter.lights, 1), 1)
        return (index - countInTicks) / ticksPerLight
    }

    var isCountingIn: Bool { beatPosition()?.isCountIn == true }

    private func schedule(countInBars: Int, sampleRate: Double) -> ClickSchedule {
        ClickSchedule(
            bpm: Double(bpm * ticksPerBeat), beatsPerBar: storedMeter.ticksPerBar(for: playingSound), countInBars: countInBars, sampleRate: sampleRate,
            startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
    }

    /// Keeps the beat last heard and stops the click once the band is done. The player schedules its own beats.
    private func followPlayer() {
        guard isPlaying, let player, let now = player.currentSampleTime else { return }
        // The band plays the song once, rings the last chord and stops with the click. A loop has no end.
        if loopBeats == nil, let end = player.bandEndSampleTime, now > end + Int64(BandLanes.ringSeconds * player.sampleRate) {
            stop()
            return
        }
        if let beat = player.currentBeat() { lastSounding = beat }
    }

    /// True while iOS holds the audio under a click that `owner` started and that will carry on when iOS offers.
    public func isSuspended(for owner: ClickOwner) -> Bool { run == .suspended && state.isRunning(for: owner) }

    /// A screen moved to another song while its click was stopped by iOS: the click carries on from the top with the new tempo and time,
    /// not the old song's.
    public func retuneSuspended(for owner: ClickOwner, bpm: Int, time: String) {
        guard isSuspended(for: owner) else { return }
        self.bpm = bpm
        self.time = time
        resumedAtSongBeat = 0
        lastSounding = nil
    }

    /// iOS stopped or gave back the audio (`PlaybackSession`'s one observer). A stopped click shows as stopped and keeps its place; when iOS
    /// says it may resume, it carries on from the next bar without a count-in (the captain's answer, carry-on), and otherwise it stays stopped.
    public func systemEvent(_ event: AudioRunEvent) {
        switch event {
        case .systemStopped:
            guard run == .running else { return }
            lastSounding = player?.currentBeat() ?? lastSounding
            run = run.after(event)
        case .systemResumed(let shouldResume):
            guard run == .suspended else { return }
            run = run.after(event)
            if shouldResume, player != nil { resume() } else { stop() }
        default: break
        }
    }

    /// A route or sample-rate change stops the engine; start it again and resume the click without a count-in.
    private func engineConfigurationChanged() {
        guard isPlaying, !engine.isRunning else { return }
        resume()
    }

    /// Carries on from the top of a bar with the current sound, without a count-in, or from song beat `atSongBeat`.
    private func resume(bandFromTopPastEnd: Bool = false, atSongBeat: Int? = nil) {
        guard let player else { return }
        if let atSongBeat {
            resumedAtSongBeat = atSongBeat
        } else if let schedule = player.schedule, let sounding = player.currentBeat() ?? lastSounding, !sounding.isCountIn {
            resumedAtSongBeat += ((sounding.index - schedule.countInBeats) / schedule.beatsPerBar + 1) * storedMeter.lights
        }
        if bandFromTopPastEnd, let band, bandTick(songBeat: resumedAtSongBeat) >= band.totalTicks { resumedAtSongBeat = 0 }
        // The band's first step must be inside the loop: it strikes the chord held there, and the loop wraps the steps after it.
        if let loop = loopBeats, resumedAtSongBeat >= loop.upperBound {
            loopPassesBefore += (resumedAtSongBeat - loop.lowerBound) / loop.count
            resumedAtSongBeat = Self.wrapped(resumedAtSongBeat, in: loop)
        }
        lastSounding = nil
        player.stop()
        player.pattern = MetronomePattern(sound: playingSound, meter: storedMeter)
        player.band = band
        player.loopTicks = loopBeats.map { bandTick(songBeat: $0.lowerBound)..<bandTick(songBeat: $0.upperBound) }
        player.prepare()
        do {
            if !engine.isRunning { try engine.start() }
            try player.start(schedule: schedule(countInBars: 0, sampleRate: player.sampleRate), bandStartTick: bandTick(songBeat: resumedAtSongBeat))
            if run == .starting { run = run.after(.started) }
        } catch {
            stop()
        }
    }

    /// The band's step at the top of song beat `songBeat`.
    private func bandTick(songBeat: Int) -> Int { songBeat * storedMeter.ticksPerBar(for: .drums) / max(storedMeter.lights, 1) }
}
