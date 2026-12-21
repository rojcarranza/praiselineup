import Accelerate
import ChordKit
import Foundation

/// Finds the key of a recording by matching the song's own chart against what is heard (PLS-272, option B).
///
/// The recording's twelve pitch classes are measured (`ChromaAnalyzer`); the chart's chords give the same twelve numbers in the
/// key they are written in (`profile(of:)`); the chart is then tried in all 12 keys, and the key whose chart sounds most like the
/// recording wins (`estimate`). The leader confirms the answer before it is kept, since a live version or a cover can sit in another key.
enum KeyFinder {
    /// The weight of each pitch class the chart's chords play, one count for every time a chord is written.
    static func profile(of chart: ChordProSong) -> [Double] {
        var weights = [Double](repeating: 0, count: 12)
        for section in chart.sections {
            for symbol in section.lines.flatMap({ $0.segments.compactMap(\.chord) }) {
                guard let chord = Chord.parse(symbol) else { continue }
                for (interval, weight) in tones(of: chord) { weights[(chord.root.pitchClass + interval) % 12] += weight }
                if let bass = chord.bass { weights[bass.pitchClass] += 0.6 }
            }
        }
        return weights
    }

    /// The semitones above the root a chord sounds, with how much each matters to the key.
    static func tones(of chord: Chord) -> [(Int, Double)] {
        let q = chord.quality.lowercased()
        var third = 4
        var fifth = 7
        var tones: [(Int, Double)] = []
        if q.hasPrefix("dim") || q.hasPrefix("°") {
            third = 3
            fifth = 6
        } else if q.hasPrefix("aug") || q.hasPrefix("+") {
            fifth = 8
        } else if chord.isMinor {
            third = 3
        }
        tones.append((0, 1))
        if q.contains("sus2") { tones.append((2, 0.7)) } else if q.contains("sus") { tones.append((5, 0.7)) } else { tones.append((third, 0.7)) }
        tones.append((fifth, 0.8))
        if q.contains("maj7") || q.contains("maj9") {
            tones.append((11, 0.4))
        } else if q.contains("7") || (q.contains("9") && !q.contains("add") && !q.contains("6/")) || (q.contains("11") && !q.contains("add"))
            || (q.contains("13") && !q.contains("add"))
        {
            tones.append((10, 0.4))
        }
        if q.contains("6") || q.contains("13") { tones.append((9, 0.4)) }
        if q.contains("9") || q.contains("add2") || q.contains("add9") { tones.append((2, 0.4)) }
        if q.contains("add11") || q.contains("11") { tones.append((5, 0.3)) }
        return tones
    }

    struct Candidate: Equatable {
        /// The recording's key in the design's spelling, "E♭" or "F♯m".
        var key: String
        /// How alike the chart in that key and the recording are, -1 to 1.
        var score: Double
    }

    struct Estimate: Equatable {
        /// All 12 keys, best first.
        var candidates: [Candidate]
        var best: Candidate { candidates[0] }
        /// How far the best key is ahead of the next one.
        var margin: Double { candidates[0].score - candidates[1].score }
        /// Enough ahead to offer the key as the answer; otherwise the sheet says it is not sure and offers the runners-up.
        var isClear: Bool { best.score >= 0.45 && margin >= 0.04 }
    }

    /// `heard` and `chart` are 12 pitch-class weights, C first. Nil when either holds nothing to compare.
    static func estimate(heard: [Double], chart: [Double], writtenKey: String) -> Estimate? {
        guard heard.count == 12, chart.count == 12, heard.contains(where: { $0 > 0 }), chart.contains(where: { $0 > 0 }) else { return nil }
        let candidates = (0..<12).compactMap { shift -> Candidate? in
            // Playing the chart `shift` semitones higher moves the chart's pitch class p to p + shift.
            let moved = (0..<12).map { chart[(($0 - shift) % 12 + 12) % 12] }
            guard let score = correlation(heard, moved) else { return nil }
            return Candidate(key: KeyNames.shifted(writtenKey, by: shift), score: score)
        }
        guard candidates.count == 12 else { return nil }
        return Estimate(candidates: candidates.sorted { $0.score > $1.score })
    }

    private static func correlation(_ a: [Double], _ b: [Double]) -> Double? {
        let ma = a.reduce(0, +) / 12
        let mb = b.reduce(0, +) / 12
        var dot = 0.0
        var na = 0.0
        var nb = 0.0
        for i in 0..<12 {
            let x = a[i] - ma
            let y = b[i] - mb
            dot += x * y
            na += x * x
            nb += y * y
        }
        guard na > 0, nb > 0 else { return nil }
        return dot / (na * nb).squareRoot()
    }
}

/// Measures how much of each of the 12 pitch classes a recording holds. Feed it mono samples in any block size; it takes
/// 8,192-sample frames every 4,096 samples, weighs the spectrum's peaks into pitch classes and keeps the total.
/// Safe to feed from an audio thread and read from another.
final class ChromaAnalyzer: @unchecked Sendable {
    static let frameSize = 8_192
    static let hop = 4_096
    /// Frames quieter than this (RMS) are silence and add nothing.
    static let silence: Float = 0.003
    static let lowest = 130.0, highest = 2_500.0

    let sampleRate: Double
    private let lock = NSLock()
    private var pending: [Float] = []
    private var total = [Double](repeating: 0, count: 12)
    private var analysedSamples = 0
    private let window: [Float]
    private let setup: FFTSetup?
    private let log2n = vDSP_Length(13)
    /// The pitch class and weight each FFT bin adds to, or nil outside the range.
    private let bins: [(pitchClass: Int, weight: Double)?]

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        var w = [Float](repeating: 0, count: Self.frameSize)
        vDSP_hann_window(&w, vDSP_Length(Self.frameSize), Int32(vDSP_HANN_NORM))
        window = w
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        bins = (0..<(Self.frameSize / 2)).map { k in
            let f = Double(k) * sampleRate / Double(Self.frameSize)
            guard f >= Self.lowest, f <= Self.highest else { return nil }
            let exact = 69 + 12 * log2(f / 440)
            let near = exact.rounded()
            // A peak between two semitones tells nothing about either.
            let weight = pow(max(0, cos(Double.pi * (exact - near))), 2)
            return (((Int(near) % 12) + 12) % 12, weight)
        }
    }

    deinit { if let setup { vDSP_destroy_fftsetup(setup) } }

    /// Seconds of sound heard so far, silence included.
    var seconds: Double { lock.withLock { Double(analysedSamples) / sampleRate } }

    /// The 12 pitch-class weights so far, C first.
    var chroma: [Double] { lock.withLock { total } }

    func append(_ samples: UnsafeBufferPointer<Float>) {
        lock.withLock {
            pending.append(contentsOf: samples)
            analysedSamples += samples.count
            while pending.count >= Self.frameSize {
                analyse(Array(pending.prefix(Self.frameSize)))
                pending.removeFirst(Self.hop)
            }
        }
    }

    private func analyse(_ frame: [Float]) {
        guard let setup else { return }
        var rms: Float = 0
        vDSP_rmsqv(frame, 1, &rms, vDSP_Length(frame.count))
        guard rms > Self.silence else { return }
        var windowed = [Float](repeating: 0, count: Self.frameSize)
        vDSP_vmul(frame, 1, window, 1, &windowed, 1, vDSP_Length(Self.frameSize))
        let half = Self.frameSize / 2
        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { r in
            imaginary.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                windowed.withUnsafeBufferPointer { w in
                    w.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half)) }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }
        // Square-rooting the peaks keeps one loud bass note from drowning the chord; each frame counts the same however loud.
        var frameChroma = [Double](repeating: 0, count: 12)
        for k in 1..<half { if let bin = bins[k] { frameChroma[bin.pitchClass] += bin.weight * Double(magnitudes[k]).squareRoot() } }
        let sum = frameChroma.reduce(0, +)
        guard sum > 0 else { return }
        for p in 0..<12 { total[p] += frameChroma[p] / sum }
    }
}
