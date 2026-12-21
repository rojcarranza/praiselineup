import Foundation

/// Gathers the tap's buffers, whatever size the hardware delivers, into windows of `size` samples that start every `hop` samples.
/// Used from the tap's thread only.
public final class WindowAccumulator: @unchecked Sendable {
    private var samples: [Float] = []
    private let size: Int
    private let hop: Int
    private var windowsMade = 0

    /// A hop equal to the size gives whole windows that do not overlap.
    init(size: Int = PitchDetector.windowSize, hop: Int? = nil) {
        self.size = size
        self.hop = hop ?? size
    }

    /// The sample count at the end of the window `next()` last returned.
    var endSample: Int { (windowsMade - 1) * hop + size }

    public func reset() {
        samples.removeAll(keepingCapacity: true)
        windowsMade = 0
    }

    public func append(_ pointer: UnsafePointer<Float>, count: Int) {
        samples.append(contentsOf: UnsafeBufferPointer(start: pointer, count: count))
    }

    public func next() -> [Float]? {
        guard samples.count >= size else { return nil }
        let window = Array(samples.prefix(size))
        samples.removeFirst(hop)
        windowsMade += 1
        return window
    }

    public static func rms<S: Sequence>(_ values: S) -> Float where S.Element == Float {
        var sum: Float = 0
        var count = 0
        for v in values {
            sum += v * v
            count += 1
        }
        return count == 0 ? 0 : (sum / Float(count)).squareRoot()
    }
}

/// The tap's side of the tuner: gathers the microphone's buffers into windows, learns the room's floor, and has YIN read each window within the chosen
/// tuning's range. Used from the tap's thread only (and by tests, which feed it recordings in place of the microphone).
public final class WindowListener: @unchecked Sendable {
    /// YIN's dip threshold for a plucked string: a weak low-string fundamental in a room's noise dips less deeply than the 0.12 of clean tones, and 0.2
    /// keeps those readings without more octave misreads than the follower folds (measured on the acoustic guitar fixtures).
    static let threshold: Float = 0.2
    private let windows: WindowAccumulator
    private let detector: PitchDetector
    private let room: RoomFloor
    private let sampleRate: Double

    /// Present while the strum check is open: the strum is read from the same samples.
    private let strum: StrumCapture?

    /// `strum` opens the strum check: each window also looks for a strum of all the tuning's strings.
    init(sampleRate: Double, tuning: Tuning, a4: Double, strum: Bool = false) {
        self.sampleRate = sampleRate
        self.strum =
            strum && !tuning.isChromatic
            ? StrumCapture(strings: tuning.notes.indices.map { tuning.frequency(ofString: $0, a4: a4) }, sampleRate: sampleRate) : nil
        windows = WindowAccumulator(size: tuning.windowSize, hop: Tuning.hop)
        var detector = PitchDetector(sampleRate: sampleRate, range: tuning.searchRange(a4: a4))
        detector.threshold = Self.threshold
        self.detector = detector
        room = RoomFloor(windowsPerSecond: sampleRate / Double(Tuning.hop))
    }

    public func append(_ pointer: UnsafePointer<Float>, count: Int) {
        windows.append(pointer, count: count)
        strum?.append(pointer, count: count)
    }

    /// The next window's facts, or nil until enough samples have arrived.
    public func next() -> Heard? {
        guard let window = windows.next() else { return nil }
        let level = WindowAccumulator.rms(window)
        // The detector reads against the floor as it stood: this window teaches the room only when it finds no pitch.
        let frequency = detector.frequency(in: window, floor: room.floor)
        let floor = room.update(level: level, pitched: frequency != nil)
        var heard = Heard(
            frequency: frequency, level: level,
            fresh: WindowAccumulator.rms(window.suffix(Tuning.hop)), floor: floor, at: Double(windows.endSample) / sampleRate)
        heard.strum = strum?.window(heard, endSample: windows.endSample, hop: Tuning.hop)
        return heard
    }
}
