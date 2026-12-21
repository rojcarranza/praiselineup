import Accelerate
import Foundation

/// How far one string sat in a strum, in cents of its own pitch (negative is flat); nil when the strum held no clear pitch near it.
public struct StringStrum: Equatable, Sendable {
    public var cents: Double?
    var isHeard: Bool { cents != nil }
    public var isInTune: Bool { cents.map { abs($0) < PitchReading.inTuneCents } ?? false }

    public init(cents: Double? = nil) {
        self.cents = cents
    }
}

/// Where the strum check stands, as one value moved only by `after(_:)` (the project's state-machine rules): closed, waiting for a strum, or showing the last strum's result.
public enum StrumState: Equatable, Sendable {
    case off
    case waiting
    /// Each string's reading from the last strum, in the order of the tuning; it stays until the next strum.
    case result([StringStrum])

    public enum Move: Equatable, Sendable {
        /// The person chose Strum all strings.
        case open
        /// Back to Auto, or a string was tapped to tune on its own, or the page was left.
        case close
        /// The microphone heard a strum.
        case strummed([StringStrum])
    }

    public func after(_ move: Move) -> StrumState {
        switch (self, move) {
        case (.off, .open): .waiting
        case (_, .close): .off
        case (.waiting, .strummed(let strings)), (.result, .strummed(let strings)): .result(strings)
        default: self
        }
    }

    public var isOpen: Bool { self != .off }
}

/// Reads each open string's pitch from one strum of all of them (tech spec 8). One window of the strum's ring is windowed and transformed to a spectrum; each string's
/// pitch is the strongest peak within 100 cents of it, refined between bins, and a peak must stand well over the spectrum around it to count. A string whose
/// fundamental is weak on a phone microphone is read from its second harmonic when that one stands out; otherwise it is "not heard". Another string's harmonic can sit
/// on a string's pitch (a low E's third is the B), so a string that is not played can still read: this is a check by sight and not a measurement, which is why the
/// tuner offers it beside the string-by-string tuning and not instead of it.
public enum StrumAnalyzer: Sendable {
    /// 32,768 samples, about 0.7 s: a spectrum bin is 1.4 Hz wide before padding, enough to tell a low E's 82 Hz from its neighbours.
    public static let length = 32_768
    private static let log2n: vDSP_Length = 16
    /// How far from its pitch a string is searched, in cents.
    public static let reach = 100.0
    /// A peak must be this many times the median of the spectrum around it (12 dB).
    static let prominence: Float = 4
    /// ...and this fraction of the loudest peak anywhere (34 dB down), so a bump of noise in a sparse spectrum is not a string.
    static let floorBelowLoudest: Float = 0.02

    static func analyze(_ samples: [Float], sampleRate: Double, strings: [Double]) -> [StringStrum] {
        let n = 1 << Int(log2n)
        guard samples.count >= 4_096, let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return strings.map { _ in StringStrum(cents: nil) } }
        defer { vDSP_destroy_fftsetup(setup) }
        let count = min(samples.count, length)
        var window = [Float](repeating: 0, count: count)
        vDSP_hann_window(&window, vDSP_Length(count), Int32(vDSP_HANN_NORM))
        var padded = [Float](repeating: 0, count: n)
        vDSP_vmul(samples, 1, window, 1, &padded, 1, vDSP_Length(count))
        var real = [Float](repeating: 0, count: n / 2)
        var imaginary = [Float](repeating: 0, count: n / 2)
        var magnitudes = [Float](repeating: 0, count: n / 2)
        real.withUnsafeMutableBufferPointer { r in
            imaginary.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                padded.withUnsafeBufferPointer { p in
                    p.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(n / 2)) }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(n / 2))
            }
        }
        magnitudes[0] = 0
        let binWidth = sampleRate / Double(n)
        let loudest = magnitudes.max() ?? 0
        return strings.enumerated().map { index, target in
            if let found = peak(near: target, in: magnitudes, binWidth: binWidth, loudest: loudest) { return StringStrum(cents: 1_200 * log2(found / target)) }
            // The second partial stands in for a weak fundamental, unless it sits on another string's pitch (Drop D's low D is the D an octave up):
            // that peak would be the other string's, so this one reads Not heard.
            let onAnotherString = strings.enumerated().contains { $0.offset != index && abs(1_200 * log2(target * 2 / $0.element)) <= reach }
            if !onAnotherString, let found = peak(near: target * 2, in: magnitudes, binWidth: binWidth, loudest: loudest) {
                return StringStrum(cents: 1_200 * log2(found / (target * 2)))
            }
            return StringStrum(cents: nil)
        }
    }

    /// The frequency of the clear peak within `reach` cents of `target`, or nil.
    private static func peak(near target: Double, in magnitudes: [Float], binWidth: Double, loudest: Float) -> Double? {
        let ratio = pow(2, reach / 1_200)
        let low = Int((target / ratio / binWidth).rounded(.up))
        let high = Int((target * ratio / binWidth).rounded(.down))
        guard low > 1, high < magnitudes.count - 1 else { return nil }
        var best = low
        for bin in low...high where magnitudes[bin] > magnitudes[best] { best = bin }
        // A peak on the edge of the search is the slope of something outside it.
        guard best > low, best < high, magnitudes[best] > loudest * floorBelowLoudest else { return nil }
        let around = magnitudes[max(1, Int(target / 1.25 / binWidth))...min(magnitudes.count - 1, Int(target * 1.25 / binWidth))].sorted()
        guard let median = around.isEmpty ? nil : around[around.count / 2], magnitudes[best] > median * prominence else { return nil }
        let a = log(max(magnitudes[best - 1], 1e-12))
        let b = log(magnitudes[best])
        let c = log(max(magnitudes[best + 1], 1e-12))
        let denominator = a - 2 * b + c
        let shift = denominator != 0 ? Double((a - c) / (2 * denominator)) : 0
        return (Double(best) + max(-0.5, min(0.5, shift))) * binWidth
    }
}

/// The tap's side of the strum check: keeps the last few seconds of the microphone, notices a strum (the newest samples jumping in loudness), and once a clear
/// stretch of its ring has arrived hands it to `StrumAnalyzer`. Used from the tap's thread only.
public final class StrumCapture: @unchecked Sendable {
    /// Seconds after the last jump before the ring is read: the first part of a strum is sharp and unsteady.
    static let skip = 0.12
    private let strings: [Double]
    private let sampleRate: Double
    private var samples: [Float] = []
    /// The index, in all samples ever taken, of `samples[0]`.
    private var base = 0
    private var onset: Int?
    private var lastFresh: Float = 0
    /// False until the first window has been seen: a new capture starts with `lastFresh` at 0 and the room floor at its guess, so a room louder than the
    /// guess would count its first window as a strum.
    private var seeded = false

    init(strings: [Double], sampleRate: Double) {
        self.strings = strings
        self.sampleRate = sampleRate
    }

    public func append(_ pointer: UnsafePointer<Float>, count: Int) {
        samples.append(contentsOf: UnsafeBufferPointer(start: pointer, count: count))
        let keep = Int(sampleRate * 3)
        if samples.count > keep {
            let drop = samples.count - keep
            samples.removeFirst(drop)
            base += drop
        }
    }

    /// After each window: its facts, and the index of its last sample. Returns the strum's reading once there is one.
    public func window(_ heard: Heard, endSample: Int, hop: Int) -> [StringStrum]? {
        defer { lastFresh = heard.fresh }
        guard seeded else {
            seeded = true
            return nil
        }
        if heard.isSounding, heard.fresh > max(lastFresh * NoteFollower.pluckRatio, heard.floor) { onset = endSample - hop }
        guard let onset else { return nil }
        let start = onset + Int(sampleRate * Self.skip)
        guard endSample >= start + StrumAnalyzer.length else { return nil }
        self.onset = nil
        let from = start - base
        guard from >= 0, from + StrumAnalyzer.length <= samples.count else { return nil }
        let strum = StrumAnalyzer.analyze(Array(samples[from..<(from + StrumAnalyzer.length)]), sampleRate: sampleRate, strings: strings)
        // A strum rings several strings: a reading with fewer than two heard is a loud room or a voice, and must not replace the prompt or the last result.
        return strum.filter { $0.cents != nil }.count >= 2 ? strum : nil
    }
}
