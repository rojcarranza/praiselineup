import AVFoundation
import ChordKit
import Observation

/// What the tuner tells a person about the string they are tuning: which string, how many cents flat (negative) or
/// sharp (positive) of that string's own pitch, and so which way to turn the peg. Cents are measured against the string,
/// never the nearest semitone, so a low E 70 cents flat reads 70 flat (Tighten), not E♭ 30 sharp. Chromatic, which has no strings,
/// is the exception: its cents are against the nearest note.
public struct StringReading: Equatable, Sendable {
    /// The standard guitar's strings at A = 440 Hz, low E to high E.
    static let frequencies = (0..<6).map { Tuning.guitarStandard.frequency(ofString: $0, a4: TunerReference.standard) }

    public var string: Int
    public var cents: Double
    public var tuning = Tuning.guitarStandard
    /// The note a Chromatic tuner heard, as a MIDI number; nil for a string of a tuning.
    var midi: Int?

    public init(string: Int, cents: Double, tuning: Tuning = .guitarStandard, midi: Int? = nil) {
        self.string = string
        self.cents = cents
        self.tuning = tuning
        self.midi = midi
    }

    /// `lockedTo` is the string the person tapped; nil is Auto, which takes the string nearest in pitch.
    public init(frequency: Double, lockedTo: Int? = nil, tuning: Tuning = .guitarStandard, a4: Double = TunerReference.standard) {
        if tuning.isChromatic {
            let exact = 69 + 12 * log2(frequency / a4)
            let note = Int(exact.rounded())
            self.init(string: 0, cents: (exact - Double(note)) * 100, tuning: tuning, midi: note)
            return
        }
        let index = lockedTo ?? Self.nearestString(to: frequency, in: tuning, a4: a4)
        self.init(string: index, cents: Self.cents(frequency, from: index, in: tuning, a4: a4), tuning: tuning)
    }

    public static func cents(_ frequency: Double, from string: Int, in tuning: Tuning = .guitarStandard, a4: Double = TunerReference.standard) -> Double {
        1_200 * log2(frequency / tuning.frequency(ofString: string, a4: a4))
    }

    static func nearestString(to frequency: Double, in tuning: Tuning = .guitarStandard, a4: Double = TunerReference.standard) -> Int {
        tuning.notes.indices.min { abs(cents(frequency, from: $0, in: tuning, a4: a4)) < abs(cents(frequency, from: $1, in: tuning, a4: a4)) } ?? 0
    }

    public var name: String { midi.map { KeyNames.name(pitchClass: (($0 % 12) + 12) % 12) } ?? tuning.noteName(ofString: string) }
    public var octave: Int { midi.map { $0 / 12 - 1 } ?? tuning.octave(ofString: string) }
    /// What VoiceOver and the words under the meter call the string: "A", "low E", or for Chromatic the note with its octave.
    public var pegName: String { midi != nil ? "\(name)\(octave)" : tuning.pegName(ofString: string) }
    public var isFlat: Bool { cents < 0 }
    /// "Tighten" for a flat string, "Loosen" for a sharp one.
    public var instruction: String { Self.instruction(flat: isFlat) }
    public var centsText: String { Self.centsText(Int(abs(cents).rounded()), flat: isFlat) }
    public static func instruction(flat: Bool) -> String { flat ? String(localized: "Tighten") : String(localized: "Loosen") }
    public static func centsText(_ count: Int, flat: Bool) -> String {
        flat ? String(localized: "\(count) cents flat") : String(localized: "\(count) cents sharp")
    }
}

/// In tune is not an instant: the reading has to stay inside the window for `hold` seconds, and once there it ends
/// only past the window plus `margin` cents, so the words do not flicker at the edge.
public struct InTuneHold: Equatable, Sendable {
    public var window = 4.0
    public var hold: TimeInterval = 0.5
    public var margin = 2.0
    public private(set) var isInTune = false
    private var since: Date?

    public init() {}

    /// Feeds one reading (nil in silence) and returns whether the string is in tune now.
    @discardableResult
    public mutating func update(cents: Double?, at now: Date) -> Bool {
        guard let cents else {
            reset()
            return false
        }
        let off = abs(cents)
        if isInTune {
            if off > window + margin { reset() }
        } else if off < window {
            if let start = since { if now.timeIntervalSince(start) >= hold { isInTune = true } } else { since = now }
        } else {
            since = nil
        }
        return isInTune
    }

    public mutating func reset() {
        isInTune = false
        since = nil
    }

    /// The readings stopped: the half second starts again at the next one, and a string already in tune stays in tune.
    mutating func interrupt() { since = nil }
}

/// The tuner (PRD 7.3 screen 16, tech spec 8): a microphone tap on an audio engine, YIN on a window every 512 samples (2,048 samples long, 4,096 for bass),
/// the string followed through its ring by a `NoteFollower` and measured against the chosen tuning's string. It asks for the microphone only when its
/// page shows (`page(shows:)`), never at launch.
@Observable @MainActor
public final class Tuner {
    public enum Status: Equatable, Sendable {
        /// Not listening.
        case idle
        case listening
        /// The person said no to the microphone.
        case denied
        /// No input on this device.
        case unavailable
    }

    /// When the microphone is open, as one value moved only by `ListenPhase.after`.
    public private(set) var phase = ListenPhase.off
    /// What the Tuner page shows: listening only while the microphone is open; asking and a stop by iOS read as not listening.
    public var status: Status {
        switch phase {
        case .off, .asking, .suspended: .idle
        case .listening: .listening
        case .denied: .denied
        case .unavailable: .unavailable
        }
    }
    /// What is sounding now, or the last note's last reading once it has died away (`isHeld`); nil until a string settles.
    public private(set) var reading: PitchReading?
    /// The shown reading is the last one. It starts when no string sounds and stays until a pluck starts a new note or the string's own pitch is measured again, so sound above the room floor alone does not end it; `quietSeconds` without a measurement clears it.
    public private(set) var isHeld = false
    /// Seconds without a window that read the shown note's own pitch, after which the last reading is cleared.
    static let quietSeconds: TimeInterval = 10
    /// When a window last read the shown note's own pitch.
    private var lastMeasured: TimeInterval?
    /// What the person tunes, and what A4 is.
    public private(set) var kind: TunerKind
    public private(set) var tuning: Tuning
    public private(set) var referenceA: Double
    /// The string the person tapped to tune; nil is Auto.
    public private(set) var lockedString: Int?
    /// What the last note read, against the string being tuned (kept through silence, see `isHeld`); nil until a first note settles.
    public private(set) var target: StringReading?
    /// The number and the trail the page draws (see `TunerDisplay`); both stay through silence.
    public private(set) var display = TunerDisplay()
    /// Held inside the window for half a second (see `InTuneHold`).
    public private(set) var isInTune = false
    /// Notes a pluck began, counted once their string is known (`NoteFollower.plucks`, over every follower the tuner has had).
    public private(set) var plucks = 0
    /// Counts the times the page was left or covered, which forgets the lock: what goes with the lock starts again then too.
    public private(set) var sessionsEnded = 0
    /// Counts each arrival in tune.
    public private(set) var inTuneCount = 0
    /// The reading VoiceOver's line is made from, refreshed at most once a second so that a line is not cut off by the next one.
    public private(set) var spoken: StringReading?
    /// The strum check, moved only by `after(_:)` through `openStrum`, `closeStrum` and a strum the microphone hears.
    public private(set) var strum = StrumState.off
    /// The string whose note "Hear the note" is playing; listening is paused while it is.
    public private(set) var playingString: Int?
    /// Whether a finished string sounds (`playFinish`). The person's choice, kept on the device.
    public private(set) var isSoundOn: Bool

    /// `-plState tuner=demo` (live), `demo-held` (the string went quiet) or `demo-intune` show the design's readings (the A string) without asking for
    /// the microphone: pictures and the audit. The page's other demos are `TunerDemo`'s.
    public struct Demo: Sendable {
        public var target: StringReading
        public var isHeld: Bool
        public var isInTune: Bool
        public var display: TunerDisplay
    }

    /// The demo a test launch asks for, if any: `demo-strum` (`showDemoState`), or one `TunerDemo` reads. Set once at start-up (`AppDependencies`).
    public nonisolated(unsafe) static var demoState: String?

    /// The demo reading is on the tuning's second string (the A of a guitar or bass, the C of a ukulele), so its name matches the string that lights;
    /// Chromatic, which has no strings, names the A2 of a guitar's A string.
    public static func demo(state: String? = demoState, tuning: Tuning) -> Demo? {
        guard let state else { return nil }
        let end = state == "demo-intune" ? 1.0 : (state == "demo-held" ? -7.0 : -12.0)
        var display = TunerDisplay()
        // A firm pluck starts sharp and settles: 4 seconds of readings every 0.1 s.
        for i in 0...40 {
            let t = Double(i) / 40 * TunerDisplay.trailSeconds
            let cents = end + (34 - end) * exp(-t * 1.6) + sin(t * 7) * 4 * exp(-t * 0.8)
            display.measure(cents: i == 40 ? end : cents, at: t)
        }
        display.advance(at: TunerDisplay.trailSeconds + 1)
        let target =
            tuning.isChromatic
            ? StringReading(string: 0, cents: end, tuning: tuning, midi: 45)
            : StringReading(string: min(1, tuning.stringCount - 1), cents: end, tuning: tuning)
        return Demo(target: target, isHeld: state == "demo-held", isInTune: state == "demo-intune", display: display)
    }

    /// The microphone every tuner opens.
    static var microphone = TunerMicrophone.device
    @ObservationIgnored let engine = AVAudioEngine()
    @ObservationIgnored private nonisolated(unsafe) var configurationObserver: NSObjectProtocol?
    @ObservationIgnored private var follower: NoteFollower
    @ObservationIgnored private var noteTask: Task<Void, Never>?
    /// Plays a note's frequency and returns when it ends; a unit test puts one that does not make sound in its place.
    @ObservationIgnored var tonePlayer: @MainActor (Double) async -> Void = { await ReferenceTone.play(frequency: $0) }
    @ObservationIgnored var chimeSpeaker: any ChimeSpeaker = DeviceChimeSpeaker()
    @ObservationIgnored private var chimeTask: Task<Void, Never>?
    /// While it is not `silent` the tuner drops what it hears: left to listen, it takes its own chime for another string.
    @ObservationIgnored private(set) var chime = ChimePhase.silent
    /// The time of the last window from the tap that is on now.
    @ObservationIgnored private var lastHeard: TimeInterval = 0
    /// Which tap's windows count: one still queued from a tap that was replaced or closed carries the old listener's clock and is dropped.
    @ObservationIgnored private(set) var tapGeneration = 0
    @ObservationIgnored private var tapSource: (node: AVAudioNode, format: AVAudioFormat)?
    @ObservationIgnored private var hold = InTuneHold()
    @ObservationIgnored private var lastSpoken = Date.distantPast
    @ObservationIgnored private var holdString: Int?
    /// Counts each permission ask, so only the latest one goes on to open the microphone once the answer comes.
    @ObservationIgnored private var askCount = 0
    @ObservationIgnored private var pageShows = false
    @ObservationIgnored private var inFront = true

    /// `kind` is the instrument; left out it follows the tuning's instrument (a guitar is the acoustic one).
    public init(kind: TunerKind? = nil, tuning: Tuning = .guitarStandard, referenceA: Double = TunerReference.standard, isSoundOn: Bool = true) {
        self.kind = kind ?? TunerKind(instrument: tuning.instrument)
        self.isSoundOn = isSoundOn
        self.tuning = tuning
        self.referenceA = referenceA
        follower = NoteFollower(strings: tuning.isChromatic ? [] : Self.frequencies(of: tuning, a4: referenceA))
        configurationObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.engineConfigurationChanged() }
        }
    }

    deinit { if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) } }

    /// The tuner as the person left it: their kept instrument, tuning, A4 and sound.
    public static func restored() -> Tuner {
        let choice = TunerChoice.stored()
        return Tuner(
            kind: choice?.kind, tuning: choice?.tuning ?? .guitarStandard, referenceA: TunerReference.stored(),
            isSoundOn: TunerSound.stored())
    }

    private static func frequencies(of tuning: Tuning, a4: Double) -> [Double] {
        tuning.notes.indices.map { tuning.frequency(ofString: $0, a4: a4) }
    }

    /// Tunes another tuning from now on. A tap already on the microphone is made again for its range and window.
    public func use(_ tuning: Tuning) {
        guard tuning != self.tuning else { return }
        self.tuning = tuning
        changed()
    }

    /// Tunes another instrument, in one of its tunings or its standard one.
    public func use(_ kind: TunerKind, tuning: Tuning? = nil) {
        let next = tuning ?? kind.standardTuning
        guard kind != self.kind || next != self.tuning else { return }
        self.kind = kind
        self.tuning = next
        changed()
    }

    /// `-plState tuner=demo-strum` shows the strum check with a result, without the microphone: one string off, one not heard, the rest in tune.
    /// It comes after `adoptPart`, whose choice of instrument closes a strum check.
    public func showDemoState() {
        if Self.demoState == "demo-strum" { strum = strum.after(.open).after(.strummed([1, -27, -3, nil, 2, -1].map { StringStrum(cents: $0) })) }
    }

    /// The person's own choice from the picker: used now and kept on the device.
    public func choose(_ kind: TunerKind, tuning: Tuning? = nil) {
        use(kind, tuning: tuning)
        TunerChoice(kind: self.kind, tuning: self.tuning).store()
    }

    private func changed() {
        stopNote()
        lockedString = nil
        strum = strum.after(.close)
        retune()
    }

    /// A4 in hertz, kept on the device between 430 and 450.
    public func setReferenceA(_ hertz: Double) {
        let next = TunerReference.clamped(hertz)
        guard next != referenceA else { return }
        stopNote()
        referenceA = next
        TunerReference.store(next)
        retune()
    }

    private func retune() {
        restart()
        guard let source = tapSource, phase == .listening else { return }
        do {
            try listen(to: source.node, format: source.format)
        } catch {
            closeMicrophone()
            phase = phase.after(.failed)
        }
    }

    /// The Tuner page shows, or is left. Shown, it asks for the microphone, then listens; left, it closes the microphone, also when the
    /// permission question or the start is still waiting.
    public func page(shows: Bool) {
        pageShows = shows
        if shows { listenIfWanted() } else { stop() }
    }

    /// The app is in front, or behind another app or the lock screen, where the page does not show and the microphone would stay open, since
    /// the app may play sound there. The locked string stays for the return.
    public func app(inFront: Bool) {
        self.inFront = inFront
        if inFront {
            // A tuner a call stopped waits for iOS, and one that was refused for the person.
            if phase == .off { listenIfWanted() }
        } else if phase != .suspended {
            close()
        }
    }

    /// The phase moves here and not in the task: a page left before the task runs then finds something to end.
    private func listenIfWanted() {
        guard pageShows, inFront, phase != .listening, phase != .asking else { return }
        phase = phase.after(.want)
        Task { await askAndListen() }
    }

    /// The permission answer and the engine, for `phase == .asking`: after `want`, and after iOS gave the audio back.
    /// An older ask still waiting on the same question (the page was left and opened again, or a call came and went) does nothing,
    /// so the tap is never put on twice.
    private func askAndListen() async {
        askCount += 1
        let ask = askCount
        // A page that was left meanwhile must not raise the microphone question.
        guard phase == .asking else { return }
        let granted = await Self.microphone.ask()
        guard ask == askCount, phase == .asking else { return }
        guard granted else {
            phase = phase.after(.refused)
            return
        }
        phase = phase.after(.granted)
        if !openMicrophone() { phase = phase.after(.failed) }
    }

    /// Takes the audio session for listening and puts the tap on the microphone; false when it could not, with the session given back.
    private func openMicrophone() -> Bool {
        PlaybackSession.shared.startListening(by: self, playsSound: true, onSystemEvent: { [weak self] in self?.systemEvent($0) })
        // The claim a call kept through a note ends here: the tuner is a listener again, and its handler stays with that.
        PlaybackSession.shared.release(by: self)
        let input = Self.microphone.input(engine)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            PlaybackSession.shared.stopListening(by: self)
            return false
        }
        do {
            try listen(to: input, format: format)
        } catch {
            PlaybackSession.shared.stopListening(by: self)
            return false
        }
        do {
            try Self.microphone.start(engine)
        } catch {
            input.removeTap(onBus: 0)
            PlaybackSession.shared.stopListening(by: self)
            return false
        }
        return true
    }

    /// iOS stopped or gave back the audio (`PlaybackSession`'s one observer). The microphone closes for a call, and opens again when iOS
    /// says it may and the Tuner page is still wanted.
    public func systemEvent(_ event: AudioRunEvent) {
        switch event {
        case .systemStopped:
            guard phase == .listening || phase == .asking else { return }
            let wasListening = phase == .listening
            // Before the note that was playing ends with the call: `noteEnded` keeps the claim of a suspended tuner.
            phase = phase.after(.systemStopped)
            stopNote(reopen: false)
            if wasListening { closeInput() }
        case .systemResumed(let shouldResume):
            guard phase == .suspended else { return }
            guard inFront else {
                close()
                return
            }
            phase = phase.after(.systemResumed(shouldResume: shouldResume))
            if phase == .asking { Task { await askAndListen() } }
        default: break
        }
    }

    /// Headphones that come or go stop the engine, because the session plays as well as records; the tap goes on again in the new input's format.
    private func engineConfigurationChanged() {
        guard phase == .listening, playingString == nil, !engine.isRunning else { return }
        closeInput()
        if !openMicrophone() {
            closeMicrophone()
            phase = phase.after(.failed)
        }
    }

    private func closeMicrophone() {
        tapGeneration += 1
        closeInput()
        PlaybackSession.shared.stopListening(by: self)
    }

    /// Takes the tap off the node it was put on and stops the engine. Only `openMicrophone` reads the engine's input node, because reading it makes the
    /// audio unit: a tuner that never opened the microphone, as in the unit tests, must make none, since in a dark wake a made one aborts the app
    /// 9 seconds later (ios/README.md).
    private func closeInput() {
        silenceChime()
        chime = chime.after(.microphoneClosed)
        tapSource?.node.removeTap(onBus: 0)
        Self.microphone.stop(engine)
    }

    /// Puts the tap on `node`: the microphone's input in `openMicrophone()`, and an engine that plays a recording in the unit tests.
    public func listen(to node: AVAudioNode, format: AVAudioFormat) throws {
        tapSource = (node, format)
        // The new tap's clock starts at nothing.
        lastHeard = 0
        silenceChime()
        restart()
        node.removeTap(onBus: 0)
        tapGeneration += 1
        let listener = WindowListener(sampleRate: format.sampleRate, tuning: tuning, a4: referenceA, strum: strum.isOpen)
        // iOS 27's installTap reports an error; its Swift refinement is missing from this SDK, so the imported name is used.
        try node.__installTap(
            onBus: 0, bufferSize: AVAudioFrameCount(PitchDetector.windowSize), format: format, error: (),
            block: Self.tap(listener: listener, tuner: self, generation: tapGeneration))
    }

    /// The tap runs on an audio thread of its own: make the windows there and hand each one's reading to the main actor.
    /// Made outside the main actor, so the closure does not take on its isolation and trap on the audio thread.
    nonisolated private static func tap(listener: WindowListener, tuner: Tuner, generation: Int) -> AVAudioNodeTapBlock {
        { [weak tuner] buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            listener.append(channel, count: Int(buffer.frameLength))
            while let heard = listener.next() {
                Task { @MainActor [weak tuner] in tuner?.ingest(heard, fromTap: generation) }
            }
        }
    }

    func stop() {
        close()
        clearSession()
    }

    private func close() {
        stopNote(reopen: false)
        // A claim kept through a call that ended a note.
        PlaybackSession.shared.release(by: self)
        if phase == .listening || phase == .suspended {
            closeMicrophone()
        }
        // Also after a resume that is still asking: the tuner is a listener again by then, and the session must not stay recording.
        else {
            PlaybackSession.shared.stopListening(by: self)
        }
        phase = phase.after(.unwant)
    }

    #if DEBUG
        /// Lets unit tests feed readings without the microphone.
        func markListeningForTests() { phase = .listening }
    #endif

    /// Tapping a string locks the tuner to it until `useAuto()`.
    public func lock(to string: Int) {
        guard !tuning.isChromatic, tuning.notes.indices.contains(string) else { return }
        // A string tapped in the strum check is to be tuned: the check closes.
        if strum.isOpen { closeStrum() }
        guard lockedString != string else { return }
        lockedString = string
        restart()
    }

    /// Strum all strings: listens for a strum of every string of the tuning and shows each one's distance.
    public func openStrum() {
        guard !tuning.isChromatic, !strum.isOpen else { return }
        stopNote()
        lockedString = nil
        strum = strum.after(.open)
        retune()
    }

    public func closeStrum() {
        guard strum.isOpen else { return }
        // A note that is sounding has closed the microphone: end it first, so `retune` does not put a tap on a session that is playing.
        stopNote()
        strum = strum.after(.close)
        retune()
    }

    /// Plays the string's note through the speaker, or stops it when it is already playing. The microphone is closed while it sounds, so the tuner never
    /// reads its own tone, and opens again when it ends.
    public func playNote(ofString index: Int) {
        guard tuning.notes.indices.contains(index) else { return }
        if playingString == index {
            stopNote()
            return
        }
        stopNote()
        playingString = index
        let wasOpen = tapSource != nil && phase == .listening
        if wasOpen {
            // The tuner holds the session through the note, so a call or Siri still reaches `systemEvent` while it sounds.
            PlaybackSession.shared.claim(by: self, mixesWithOthers: false, onSystemEvent: { [weak self] in self?.systemEvent($0) })
            closeMicrophone()
        }
        restart()
        let frequency = tuning.frequency(ofString: index, a4: referenceA)
        noteTask = Task { [weak self] in
            await self?.tonePlayer(frequency)
            guard !Task.isCancelled else { return }
            self?.noteEnded(reopen: wasOpen)
        }
    }

    /// Ends a note that is playing, and listens again.
    func stopNote(reopen: Bool = true) {
        guard playingString != nil else { return }
        let task = noteTask
        noteTask = nil
        task?.cancel()
        noteEnded(reopen: reopen && tapSource != nil && phase == .listening)
    }

    private func noteEnded(reopen: Bool) {
        guard playingString != nil else { return }
        playingString = nil
        noteTask = nil
        if reopen, phase == .listening, !openMicrophone() {
            closeMicrophone()
            phase = phase.after(.failed)
        }
        // A call that ended a note left the tuner a holder and no longer a listener. Whichever note ends before it listens again, releasing that claim
        // would drop the handler, and the tuner would never hear iOS give the audio back or take it again. `openMicrophone` and `close` end the claim.
        if phase != .suspended, phase != .asking { PlaybackSession.shared.release(by: self) }
    }

    /// A string has just finished: its chime, once. The microphone stays open and what it hears is dropped until the chime has died away. Nothing
    /// sounds unless the tuner listens, so not for the page's demos.
    public func playFinish(ofString string: Int, isLast: Bool) {
        guard isSoundOn, phase == .listening, playingString == nil, tuning.isChromatic || tuning.notes.indices.contains(string) else { return }
        silenceChime()
        // Chromatic has no strings: its round counts by MIDI number.
        let sound = FinishChime(note: tuning.isChromatic ? string : tuning.notes[string], strings: isLast ? tuning.notes : nil, a4: referenceA)
        chime = chime.after(.started(seconds: sound.seconds, at: lastHeard))
        chimeTask = Task { [weak self, chimeSpeaker] in
            // Silenced before this task ran.
            guard !Task.isCancelled else { return }
            await chimeSpeaker.play(sound)
            guard !Task.isCancelled, let self else { return }
            self.chime = self.chime.after(.ended(at: self.lastHeard))
        }
    }

    /// Cuts a chime short; the room still rings with what was heard of it.
    private func silenceChime() {
        chimeTask?.cancel()
        chimeTask = nil
        chimeSpeaker.stop()
        chime = chime.after(.ended(at: lastHeard))
    }

    /// The person's own choice from the page's speaker button: used now and kept on the device.
    public func setSound(on isOn: Bool) {
        isSoundOn = isOn
        TunerSound.store(isOn)
        if !isOn { silenceChime() }
    }

    public func useAuto() {
        guard lockedString != nil else { return }
        lockedString = nil
        restart()
    }

    #if DEBUG
        /// Shows what the note follower makes of one window. `at` times the window for the in-tune hold. A window that finds no pitch counts as
        /// silence here, which unit tests use to feed readings without the microphone.
        func ingest(_ new: PitchReading?, at now: Date = .now) {
            ingest(Heard(frequency: new?.frequency, level: new == nil ? 0 : 0.05, fresh: 0.05, floor: 0.001, at: now.timeIntervalSince1970))
        }
    #endif

    func ingest(_ heard: Heard, fromTap generation: Int) {
        if generation == tapGeneration { ingest(heard) }
    }

    func ingest(_ heard: Heard) {
        guard status == .listening, playingString == nil else { return }
        lastHeard = heard.at
        if chime != .silent {
            chime = chime.after(.heard(at: heard.at))
            guard chime == .silent else { return }
            // What was settled before the chime says nothing of what sounds after it.
            restart()
        }
        if strum.isOpen {
            if let strummed = heard.strum { strum = strum.after(.strummed(strummed)) }
            return
        }
        let now = Date(timeIntervalSince1970: heard.at)
        // The last reading is held through the gaps of playing, not for good: ten seconds with no window reading the shown note's own pitch, whether the
        // room went quiet or only hums above its floor, and the page goes back to waiting for a string.
        if reading != nil, let measured = lastMeasured, heard.at - measured >= Self.quietSeconds {
            restart()
            return
        }
        let settled = follower.plucks
        let followed = follower.handle(heard)
        if follower.plucks != settled { plucks += 1 }
        guard let note = followed else { return }
        // Held stays until a pluck starts a new note or the string's own pitch is measured again; a window that is only above the room floor
        // (a fading string's swell, a voice) does not end it, or the tag and the dimming would blink at the end of a note.
        if note.evidence == .measured || lastMeasured == nil { lastMeasured = heard.at }
        if note.isHeld {
            isHeld = true
        } else if isHeld {
            if case .settling = follower.state { isHeld = false } else if note.evidence == .measured { isHeld = false }
        }
        reading = PitchReading(frequency: note.frequency)
        let target = StringReading(frequency: note.frequency, lockedTo: lockedString, tuning: tuning, a4: referenceA)
        // Chromatic has one target for every note, so its hold is keyed by the note: each note starts its own half second.
        let holdKey = tuning.isChromatic ? target.midi : target.string
        if holdString != holdKey {
            hold.reset()
            display.reset()
            holdString = holdKey
        }
        let wasInTune = hold.isInTune
        // Only a window that read the string says something new: half a second of a kept number must not make it in tune, and the time where no
        // reading could be taken does not count toward the half second.
        switch note.evidence {
        case .measured:
            hold.update(cents: target.cents, at: now)
            display.measure(cents: target.cents, at: heard.at)
        case .kept: break
        case .gap: hold.interrupt()
        }
        if note.evidence != .measured { display.advance(at: heard.at) }
        isInTune = hold.isInTune
        self.target = target
        if isInTune && !wasInTune {
            inTuneCount += 1
        }
        if now.timeIntervalSince(lastSpoken) >= 1 {
            lastSpoken = now
            spoken = target
        }
    }

    /// Back to listening for a string: no reading, no hold.
    private func restart() {
        reading = nil
        target = nil
        isHeld = false
        display.reset()
        lastMeasured = nil
        follower = NoteFollower(
            strings: tuning.isChromatic
                ? [] : lockedString.map { [tuning.frequency(ofString: $0, a4: referenceA)] } ?? Self.frequencies(of: tuning, a4: referenceA))
        hold.reset()
        holdString = nil
        isInTune = false
        lastSpoken = .distantPast
        spoken = nil
    }

    private func clearSession() {
        sessionsEnded += 1
        lockedString = nil
        strum = strum.after(.close)
        restart()
    }
}
