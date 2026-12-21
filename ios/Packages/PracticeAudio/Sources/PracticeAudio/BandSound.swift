import Accelerate
import Foundation

/// The band's bass and pad, made in code like the drums, so no recording ships and none is licensed (PLS-489).
/// Each note is rendered once per pitch and length and kept (`BandLanes`).
public enum BandSound: Sendable {
    /// How much quieter than full the band plays, so its loudest moment (a kick, a hat, the bass and the pad at once) stays under full scale at any tempo. The tests render it at 250 bpm.
    nonisolated static let headroom: Float = 0.55
    /// The peak of a bass note and of a pad chord before the band's headroom, so the bass leads and the pad sits under it.
    nonisolated static let bassLevel: Float = 0.45
    nonisolated static let padLevel: Float = 0.2
    /// How long a pad chord's release rings on past its length, into the next chord.
    nonisolated static let padRelease = 0.35
    /// How long a bass note rings on past its length.
    nonisolated static let bassRelease = 0.06

    nonisolated static func frequency(midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    // MARK: Bass

    /// A plucked string held for `seconds`: Karplus-Strong tuned exactly with a first-order all-pass in the loop, a sine under it and a soft saturation.
    /// Mono, peak `bassLevel`.
    public nonisolated static func bass(midi: Int, seconds: Double, sampleRate r: Double) -> [Float] {
        let f = frequency(midi: midi)
        let frames = max(Int(((seconds + bassRelease) * r).rounded()), 1)
        // The loop's delay is the period: a whole number of samples N, half a sample from the averaging filter, and `d` from the all-pass.
        let period = r / f
        let n = max(Int((period - 1).rounded(.down)), 2)
        let d = period - 0.5 - Double(n)
        let c = (1 - d) / (1 + d)
        // The string dies away in about a second and a quarter, whatever its pitch.
        let loss = pow(10, -3 / (1.25 * f))
        var line = [Double](repeating: 0, count: n)
        var state: UInt32 = 0x9E37_79B9 &+ UInt32(truncatingIfNeeded: midi) &* 2_654_435_761 | 1
        var soft = 0.0
        for i in 0..<n {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            let white = Double(state) / Double(UInt32.max) * 2 - 1
            soft += 0.35 * (white - soft)
            line[i] = soft
        }
        let mean = line.reduce(0, +) / Double(n)
        for i in 0..<n { line[i] -= mean }
        var out = [Double](repeating: 0, count: frames)
        var index = 0
        var previous = 0.0
        var x1 = 0.0
        var y1 = 0.0
        for i in 0..<frames {
            let x = line[index]
            out[i] = x
            let averaged = 0.5 * (x + previous)
            previous = x
            let y = c * averaged + x1 - c * y1
            x1 = averaged
            y1 = y
            line[index] = y * loss
            index += 1
            if index == n { index = 0 }
        }
        let loudest = out.reduce(0) { max($0, abs($1)) }
        var samples = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let t = Double(i) / r
            // The sine gives the note its weight; it fades faster than the string.
            let body = 0.8 * out[i] / max(loudest, 1e-9) + 0.45 * sin(2 * .pi * f * t) * exp(-t / 0.5)
            samples[i] = Float(tanh(1.4 * body) / tanh(1.4))
        }
        return finish(samples, r, peak: bassLevel, fade: bassRelease)
    }

    // MARK: Pad

    /// A chord held for `seconds` and then released: each note a few partials, split a hair in pitch between the left and the right channel so the
    /// two beat slowly, with a slow attack. Peak `padLevel`.
    public nonisolated static func pad(midis: [Int], seconds: Double, sampleRate r: Double) -> (left: [Float], right: [Float]) {
        let frames = max(Int(((seconds + padRelease) * r).rounded()), 1)
        let n = vDSP_Length(frames)
        var channels = [[Float]](repeating: [Float](repeating: 0, count: frames), count: 2)
        var phase = [Float](repeating: 0, count: frames)
        var wave = [Float](repeating: 0, count: frames)
        let partials: [(ratio: Double, level: Float)] = [(1, 0.5), (2, 0.2), (3, 0.07), (4, 0.03)]
        for midi in midis {
            let f = frequency(midi: midi)
            for channel in 0..<2 {
                let detune = 1 + (channel == 0 ? -0.0012 : 0.0012)
                for (k, partial) in partials.enumerated() {
                    var start = Float((Double(midi) * 0.37 + Double(channel) * 0.5 + Double(k) * 0.21).truncatingRemainder(dividingBy: 1))
                    var step = Float(f * partial.ratio * detune / r)
                    vDSP_vramp(&start, &step, &phase, 1, n)
                    // Only the fraction of a turn is kept, so a long note stays in tune in single precision.
                    var count = Int32(frames)
                    vvfloorf(&wave, phase, &count)
                    vDSP_vsub(wave, 1, phase, 1, &phase, 1, n)
                    var twoPi = Float(2 * Double.pi)
                    vDSP_vsmul(phase, 1, &twoPi, &phase, 1, n)
                    vvsinf(&wave, phase, &count)
                    var amplitude = partial.level
                    channels[channel].withUnsafeMutableBufferPointer { vDSP_vsma(wave, 1, &amplitude, $0.baseAddress!, 1, $0.baseAddress!, 1, n) }
                }
            }
        }
        // The swell: a slow attack, held, then released over `padRelease`.
        let attack = min(0.18, seconds * 0.4)
        var envelope = [Float](repeating: 1, count: frames)
        let held = Int((seconds * r).rounded())
        for i in 0..<frames {
            let t = Double(i) / r
            var e = attack > 0 ? min(t / attack, 1) : 1
            e = e * e * (3 - 2 * e)
            if i > held { e *= max(0, 1 - Double(i - held) / (padRelease * r)) }
            envelope[i] = Float(e)
        }
        var peak: Float = 0
        for channel in 0..<2 {
            channels[channel].withUnsafeMutableBufferPointer { vDSP_vmul($0.baseAddress!, 1, envelope, 1, $0.baseAddress!, 1, n) }
            var high: Float = 0
            channels[channel].withUnsafeBufferPointer { vDSP_maxmgv($0.baseAddress!, 1, &high, n) }
            peak = max(peak, high)
        }
        if peak > 0 {
            var scale = padLevel / peak
            for channel in 0..<2 { channels[channel].withUnsafeMutableBufferPointer { vDSP_vsmul($0.baseAddress!, 1, &scale, $0.baseAddress!, 1, n) } }
        }
        return (channels[0], channels[1])
    }

    /// A fade-out over its last `fade` seconds so no note ends on a step, then the note scaled to `peak`.
    private nonisolated static func finish(_ input: [Float], _ r: Double, peak: Float, fade: Double) -> [Float] {
        var x = input
        let count = min(Int((fade * r).rounded()), x.count)
        for i in 0..<count { x[x.count - 1 - i] *= Float(i) / Float(max(count, 1)) }
        let loudest = x.reduce(0) { max($0, abs($1)) }
        if loudest > 0 { for i in 0..<x.count { x[i] *= peak / loudest } }
        return x
    }
}
