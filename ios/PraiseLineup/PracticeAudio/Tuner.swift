import AVFoundation
import Observation

/// What the tuner tells a person about the string they are tuning: which string, how many cents flat (negative) or
/// sharp (positive) of that string's own pitch, and so which way to turn the peg. Cents are measured against the string,
/// never the nearest semitone, so a low E 70 cents flat reads 70 flat (Tighten), not E♭ 30 sharp.
struct StringReading: Equatable {
    static let names = ["E", "A", "D", "G", "B", "E"]
    static let octaves = [2, 2, 3, 3, 3, 4]
    /// Standard tuning at A = 440 Hz, low E to high E.
    static let frequencies = PitchReading.guitarStrings.map { 440 * pow(2, Double($0 - 69) / 12) }
    /// Spoken names for the string buttons.
    static let pegNames = ["low E", "A", "D", "G", "B", "high E"]
    /// The same names in the person's language, for what is shown or spoken.
    static func pegName(_ index: Int) -> String {
        switch index { case 0: String(localized: "low E"); case 5: String(localized: "high E"); default: pegNames[index] }
    }

    var string: Int
    var cents: Double

    init(string: Int, cents: Double) { self.string = string; self.cents = cents }

    /// `lockedTo` is the string the person tapped; nil is Auto, which takes the string nearest in pitch.
    init(frequency: Double, lockedTo: Int? = nil) {
        let index = lockedTo ?? Self.nearestString(to: frequency)
        self.init(string: index, cents: Self.cents(frequency, from: index))
    }

    static func cents(_ frequency: Double, from string: Int) -> Double { 1_200 * log2(frequency / frequencies[string]) }

    static func nearestString(to frequency: Double) -> Int {
        frequencies.indices.min { abs(cents(frequency, from: $0)) < abs(cents(frequency, from: $1)) } ?? 0
    }

    var name: String { Self.names[string] }
    var octave: Int { Self.octaves[string] }
    var isFlat: Bool { cents < 0 }
    /// "Tighten" for a flat string, "Loosen" for a sharp one.
    var instruction: String { isFlat ? String(localized: "Tighten") : String(localized: "Loosen") }
    var centsText: String {
        let count = Int(abs(cents).rounded())
        return isFlat ? String(localized: "\(count) cents flat") : String(localized: "\(count) cents sharp")
    }
}

/// In tune is not an instant: the reading has to stay inside the window for `hold` seconds, and once there it ends
/// only past the window plus `margin` cents, so the words do not flicker at the edge.
struct InTuneHold: Equatable {
    var window = 4.0
    var hold: TimeInterval = 0.5
    var margin = 2.0
    private(set) var isInTune = false
    private var since: Date?

    /// Feeds one reading (nil in silence) and returns whether the string is in tune now.
    @discardableResult
    mutating func update(cents: Double?, at now: Date) -> Bool {
        guard let cents else { reset(); return false }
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

    mutating func reset() { isInTune = false; since = nil }
}

/// The guitar tuner (PRD 7.3 screen 16, tech spec 8): a microphone tap on an audio engine, YIN on every 2,048-sample
/// window, the reading steadied to the middle of the last five windows and measured against the string. It asks for the microphone only when `start()` runs,
/// which the Tuner page calls when it opens, never at launch.
@Observable @MainActor
final class Tuner {
    enum Status: Equatable {
        /// Not listening.
        case idle
        case listening
        /// The person said no to the microphone.
        case denied
        /// No input on this device.
        case unavailable
    }

    /// When the microphone is open, as one value moved only by `ListenPhase.after`.
    private(set) var phase = ListenPhase.off
    /// What the Tuner page shows: listening only while the microphone is open; asking and a stop by iOS read as not listening.
    var status: Status {
        switch phase {
        case .off, .asking, .suspended: .idle
        case .listening: .listening
        case .denied: .denied
        case .unavailable: .unavailable
        }
    }
    /// What is sounding now; nil in silence.
    private(set) var reading: PitchReading?
    /// The string the person tapped to tune; nil is Auto.
    private(set) var lockedString: Int?
    /// What is sounding, against the string being tuned; nil in silence.
    private(set) var target: StringReading?
    /// Held inside the window for half a second (see `InTuneHold`).
    private(set) var isInTune = false
    /// Strings that reached in tune since the Tuner opened.
    private(set) var tuned: Set<Int> = []
    /// Counts each arrival in tune, for the haptic tap.
    private(set) var inTuneCount = 0
    /// The line VoiceOver reads, refreshed at most once a second.
    private(set) var spoken = ""

    /// `-plState tuner=demo` shows the design's reading (A, 8 cents flat) without asking for the microphone: pictures and the audit.
    static var demoTarget: StringReading? {
        LaunchState.current["tuner"] == "demo" ? StringReading(string: 1, cents: -8) : nil
    }

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let windows = WindowAccumulator()
    @ObservationIgnored private var recent: [Double] = []
    @ObservationIgnored private var quietWindows = 0
    @ObservationIgnored private var hold = InTuneHold()
    @ObservationIgnored private var lastSpoken = Date.distantPast
    @ObservationIgnored private var holdString: Int?
    /// Counts each permission ask, so only the latest one goes on to open the microphone once the answer comes.
    @ObservationIgnored private var askCount = 0

    init() {}

    /// Asks for the microphone now, then listens. Safe to call again; a second call while listening or asking does nothing. A `stop()`
    /// during the permission question ends the listen before it starts.
    func start() async {
        guard phase != .listening, phase != .asking else { return }
        phase = phase.after(.want)
        await askAndListen()
    }

    /// The permission answer and the engine, for `phase == .asking`: after `want`, and after iOS gave the audio back.
    /// An older ask still waiting on the same question (the page was left and opened again, or a call came and went) does nothing,
    /// so the tap is never put on twice.
    private func askAndListen() async {
        askCount += 1
        let ask = askCount
        let granted = await AVAudioApplication.requestRecordPermission()
        guard ask == askCount, phase == .asking else { return }
        guard granted else { phase = phase.after(.refused); return }
        phase = phase.after(.granted)
        PlaybackSession.shared.startListening(by: self, onSystemEvent: { [weak self] in self?.systemEvent($0) })
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { PlaybackSession.shared.stopListening(by: self); phase = phase.after(.failed); return }
        do {
            try listen(to: input, format: format)
        } catch {
            PlaybackSession.shared.stopListening(by: self)
            phase = phase.after(.failed)
            return
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            PlaybackSession.shared.stopListening(by: self)
            phase = phase.after(.failed)
        }
    }

    /// iOS stopped or gave back the audio (`PlaybackSession`'s one observer). The microphone closes for a call, and opens again when iOS
    /// says it may and the Tuner page is still wanted.
    func systemEvent(_ event: AudioRunEvent) {
        switch event {
        case .systemStopped:
            guard phase == .listening || phase == .asking else { return }
            // The session keeps the tuner as a listener through the call, so it still hears when iOS gives the audio back.
            if phase == .listening {
                engine.inputNode.removeTap(onBus: 0)
                engine.stop()
            }
            phase = phase.after(.systemStopped)
        case .systemResumed(let shouldResume):
            guard phase == .suspended else { return }
            phase = phase.after(.systemResumed(shouldResume: shouldResume))
            if phase == .asking { Task { await askAndListen() } }
        default: break
        }
    }

    private func closeMicrophone() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        PlaybackSession.shared.stopListening(by: self)
    }

    /// Puts the tap on `node`: the microphone's input in `start()`, and an engine that plays a recording in the unit tests.
    func listen(to node: AVAudioNode, format: AVAudioFormat) throws {
        windows.reset()
        node.removeTap(onBus: 0)
        // iOS 27's installTap reports an error; its Swift refinement is missing from this SDK, so the imported name is used.
        try node.__installTap(onBus: 0, bufferSize: AVAudioFrameCount(PitchDetector.windowSize), format: format, error: (),
                              block: Self.tap(windows: windows, detector: PitchDetector(sampleRate: format.sampleRate), tuner: self))
    }

    /// The tap runs on an audio thread of its own: gather full windows there and hand each reading to the main actor.
    /// Made outside the main actor, so the closure does not take on its isolation and trap on the audio thread.
    nonisolated private static func tap(windows: WindowAccumulator, detector: PitchDetector, tuner: Tuner) -> AVAudioNodeTapBlock {
        { [weak tuner] buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            windows.append(channel, count: Int(buffer.frameLength))
            while let window = windows.next() {
                let reading = detector.reading(in: window)
                Task { @MainActor [weak tuner] in tuner?.ingest(reading) }
            }
        }
    }

    func stop() {
        defer { clearSession() }
        if phase == .listening || phase == .suspended { closeMicrophone() }
        // Also after a resume that is still asking: the tuner is a listener again by then, and the session must not stay recording.
        else { PlaybackSession.shared.stopListening(by: self) }
        phase = phase.after(.unwant)
    }

    #if DEBUG
    /// Lets unit tests feed readings without the microphone.
    func markListeningForTests() { phase = .listening }
    #endif

    /// Tapping a string locks the tuner to it until `useAuto()`.
    func lock(to string: Int) {
        guard lockedString != string else { return }
        lockedString = string
        recent = []
        restart()
    }

    func useAuto() {
        guard lockedString != nil else { return }
        lockedString = nil
        recent = []
        restart()
    }

    /// Steadies the display: the middle of the last five readings, so one stray window does not move it. A reading far
    /// from the middle (a different string plucked) starts afresh. Three quiet windows clear it. `now` is injectable for tests.
    func ingest(_ new: PitchReading?, at now: Date = .now) {
        guard status == .listening else { return }
        guard let new else {
            quietWindows += 1
            if quietWindows >= 3 { restart() }
            return
        }
        quietWindows = 0
        if let middle = Self.median(recent), abs(1_200 * log2(new.frequency / middle)) > 200 { recent = [] }
        recent = Array((recent + [new.frequency]).suffix(5))
        let frequency = Self.median(recent) ?? new.frequency
        reading = PitchReading(frequency: frequency)
        let target = StringReading(frequency: frequency, lockedTo: lockedString)
        if holdString != target.string { hold.reset(); holdString = target.string }
        let wasInTune = hold.isInTune
        isInTune = hold.update(cents: target.cents, at: now)
        self.target = target
        if isInTune && !wasInTune { tuned.insert(target.string); inTuneCount += 1 }
        if now.timeIntervalSince(lastSpoken) >= 1 {
            lastSpoken = now
            let peg = StringReading.pegName(target.string)
            spoken = isInTune ? String(localized: "\(peg) string, in tune") : String(localized: "\(peg) string, \(target.instruction.lowercased()), \(target.centsText)")
        }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }

    /// Back to listening for a string: no reading, no hold.
    private func restart() {
        reading = nil; target = nil; recent = []; quietWindows = 0
        hold.reset(); holdString = nil; isInTune = false
        lastSpoken = .distantPast; spoken = ""
    }

    /// Leaving the Tuner forgets the check marks and the lock.
    private func clearSession() {
        restart(); tuned = []; lockedString = nil
    }
}

/// Gathers the tap's buffers, whatever size the hardware delivers, into whole 2,048-sample windows.
/// Used from the tap's thread only.
final class WindowAccumulator: @unchecked Sendable {
    private var samples: [Float] = []
    private let size = PitchDetector.windowSize

    func reset() { samples.removeAll(keepingCapacity: true) }

    func append(_ pointer: UnsafePointer<Float>, count: Int) {
        samples.append(contentsOf: UnsafeBufferPointer(start: pointer, count: count))
    }

    func next() -> [Float]? {
        guard samples.count >= size else { return nil }
        let window = Array(samples.prefix(size))
        samples.removeFirst(size)
        return window
    }
}
