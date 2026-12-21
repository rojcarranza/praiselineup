import Accelerate
import ChordKit
import Foundation

/// What the tuner heard: the fundamental, the nearest note and how far from it in cents.
public struct PitchReading: Equatable, Sendable {
    /// MIDI note numbers of the guitar's open strings, low E to high E.
    static let guitarStrings = Tuning.guitarStandard.notes
    static let inTuneCents = 4.0

    var frequency: Double
    /// The nearest note as a MIDI number (A4 = 69).
    var midi: Int
    /// -50 to 50; negative is flat.
    public var cents: Double

    init(frequency: Double) {
        self.frequency = frequency
        let exact = 69 + 12 * log2(frequency / 440)
        midi = Int(exact.rounded())
        cents = (exact - Double(midi)) * 100
    }

    /// "A", "E♭": the design's spelling of the twelve notes.
    public var noteName: String { KeyNames.name(pitchClass: ((midi % 12) + 12) % 12) }
    public var octave: Int { midi / 12 - 1 }
    public var isInTune: Bool { abs(cents) < Self.inTuneCents }
    /// Which open string this note is nearest to, 0 (low E) to 5 (high E).
    var nearestString: Int {
        Self.guitarStrings.indices.min { abs(Self.guitarStrings[$0] - midi) < abs(Self.guitarStrings[$1] - midi) } ?? 0
    }
}

/// YIN pitch detection (de Cheveigné and Kawahara, 2002) on 2,048-sample windows (tech spec 8): the difference function
/// over half the window, its cumulative mean normalised form, the first dip under the threshold, then a parabola
/// through that dip for a fraction of a sample, which is what keeps the reading inside 2 cents.
public struct PitchDetector: Sendable {
    static let windowSize = 2_048

    public var sampleRate: Double
    /// The YIN absolute threshold; dips under it count as the period.
    var threshold: Float = 0.12
    var minFrequency: Double = 60
    var maxFrequency: Double = 1_300
    /// Windows quieter than this (RMS) are silence.
    public var silence: Float = 0.004

    /// Searches only the pitches of `range`, so a window never reads a pitch the chosen tuning has no string near.
    init(sampleRate: Double, range: ClosedRange<Double> = 60...1_300) {
        self.sampleRate = sampleRate
        minFrequency = range.lowerBound
        maxFrequency = range.upperBound
    }

    /// The fundamental in hertz, or nil when the window holds no clear pitch. `floor` is the room's learned loudness floor (RMS)
    /// in place of the fixed `silence`: a window quieter than it is silence.
    func frequency(in samples: [Float], floor: Float? = nil) -> Double? {
        let count = samples.count
        guard count >= 64 else { return nil }
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(count))
        guard rms > (floor ?? silence) else { return nil }

        let half = count / 2
        let minLag = max(2, Int(sampleRate / maxFrequency))
        let maxLag = min(half - 1, Int(sampleRate / minFrequency))
        guard maxLag > minLag + 2 else { return nil }

        // d(τ): the squared distance between the window's first half and the same half shifted by τ.
        var difference = [Float](repeating: 0, count: maxLag + 2)
        samples.withUnsafeBufferPointer { p in
            for lag in 1..<(maxLag + 2) {
                var d: Float = 0
                vDSP_distancesq(p.baseAddress!, 1, p.baseAddress! + lag, 1, &d, vDSP_Length(half))
                difference[lag] = d
            }
        }
        // d'(τ): each value over the running mean of those before it, so a short lag never wins by being short.
        var normalised = [Float](repeating: 1, count: difference.count)
        var running: Float = 0
        for lag in 1..<difference.count {
            running += difference[lag]
            normalised[lag] = running > 0 ? difference[lag] * Float(lag) / running : 1
        }
        // The first dip under the threshold, followed to its bottom.
        var lag = minLag
        var found: Int?
        while lag < maxLag {
            if normalised[lag] < threshold {
                while lag + 1 < maxLag, normalised[lag + 1] < normalised[lag] { lag += 1 }
                found = lag
                break
            }
            lag += 1
        }
        guard let bottom = found else { return nil }
        // A dip still falling at the last lag searched has its bottom beyond the range (a hum under the lowest string): the edge lag is not a period,
        // and the parabola's clamped shift would turn it into a pitch at the range's lower end.
        guard normalised[bottom + 1] >= normalised[bottom] else { return nil }
        // A parabola through the dip and its neighbours puts the period between samples.
        let a = normalised[bottom - 1]
        let b = normalised[bottom]
        let c = normalised[bottom + 1]
        let denominator = a - 2 * b + c
        let shift = denominator != 0 ? (a - c) / (2 * denominator) : 0
        let period = Double(bottom) + Double(max(-1, min(1, shift)))
        let frequency = sampleRate / period
        guard frequency >= minFrequency, frequency <= maxFrequency else { return nil }
        return frequency
    }

    public func reading(in samples: [Float]) -> PitchReading? {
        frequency(in: samples).map(PitchReading.init(frequency:))
    }
}
