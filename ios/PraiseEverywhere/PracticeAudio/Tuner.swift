import AVFoundation
import Observation

/// The guitar tuner (PRD 7.3 screen 16, tech spec 8): a microphone tap on an audio engine, YIN on every 2,048-sample
/// window, the reading smoothed over the last three windows. It asks for the microphone only when `start()` runs,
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

    private(set) var status: Status = .idle
    /// What is sounding now; nil in silence.
    private(set) var reading: PitchReading?

    /// `-peState tuner=demo` shows the design's reading (A, 8 cents flat) without asking for the microphone: pictures and the audit.
    static var demoReading: PitchReading? {
        LaunchState.current["tuner"] == "demo" ? PitchReading(frequency: 110 * pow(2, -8.0 / 1_200)) : nil
    }

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let windows = WindowAccumulator()
    @ObservationIgnored private var recent: [PitchReading] = []
    @ObservationIgnored private var quietWindows = 0

    init() {}

    /// Asks for the microphone now, then listens. Safe to call again; a second call while listening does nothing.
    func start() async {
        guard status != .listening else { return }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { status = .denied; return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.record, mode: .measurement, options: [])
        try? session.setActive(true)
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { status = .unavailable; return }
        let detector = PitchDetector(sampleRate: format.sampleRate)
        let windows = self.windows
        windows.reset()
        input.removeTap(onBus: 0)
        // iOS 27's installTap reports an error; its Swift refinement is missing from this SDK, so the imported name is used.
        do {
            try input.__installTap(onBus: 0, bufferSize: AVAudioFrameCount(PitchDetector.windowSize), format: format, error: ()) { [weak self] buffer, _ in
                // The tap runs on an audio thread of its own: gather full windows there and hand each reading to the main actor.
                guard let channel = buffer.floatChannelData?[0] else { return }
                windows.append(channel, count: Int(buffer.frameLength))
                while let window = windows.next() {
                    let reading = detector.reading(in: window)
                    Task { @MainActor [weak self] in self?.ingest(reading) }
                }
            }
        } catch {
            status = .unavailable
            return
        }
        engine.prepare()
        do {
            try engine.start()
            status = .listening
        } catch {
            input.removeTap(onBus: 0)
            status = .unavailable
        }
    }

    func stop() {
        guard status == .listening else { if status != .denied { status = .idle }; return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        status = .idle
        reading = nil
        recent = []
    }

    /// Smooths the display: the newest three readings on the same note are averaged, three quiet windows clear it.
    func ingest(_ new: PitchReading?) {
        guard status == .listening else { return }
        guard let new else {
            quietWindows += 1
            if quietWindows >= 3 { reading = nil; recent = [] }
            return
        }
        quietWindows = 0
        if let last = recent.last, last.midi != new.midi { recent = [] }
        recent = Array((recent + [new]).suffix(3))
        let mean = recent.map(\.frequency).reduce(0, +) / Double(recent.count)
        reading = PitchReading(frequency: mean)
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
