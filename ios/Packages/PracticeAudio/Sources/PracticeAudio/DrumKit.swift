import Foundation

/// The metronome's sounds, made in code: no samples, nothing to license. Each voice is one mono buffer of floats,
/// normalised to a peak of 1 (the new click voices to the peak the `Voice` names), so a hit's loudness is its gain.
public enum DrumKit: Sendable {
    public enum Voice: Int, CaseIterable, Hashable, Sendable {
        case clickAccent, clickBeat
        case kick, snare, hat
        case side, shaker, sticks

        /// The player node that plays this voice. One node plays one buffer at a time (a later hit replaces a ringing one),
        /// so voices that ring over each other, or sound at the same moment, each get their own.
        var lane: Int {
            switch self {
            case .clickAccent, .clickBeat: 0
            case .kick: 1
            case .snare: 2
            case .hat: 3
            case .side: 4
            case .shaker: 5
            case .sticks: 6
            }
        }
        static let laneCount = 7
    }

    /// The voice rendered at `sampleRate`, as mono samples.
    public static func render(_ voice: Voice, sampleRate r: Double) -> [Float] {
        switch voice {
        case .clickAccent: click(r, frequency: 1650, peak: 1)
        case .clickBeat: click(r, frequency: 1100, peak: 0.9)
        case .kick: kick(r)
        case .snare: snare(r)
        case .hat: hat(r)
        case .side: sidestick(r)
        case .shaker: shaker(r)
        case .sticks: sticks(r)
        }
    }

    // MARK: Voices

    /// A bright click: a sine and an inharmonic partial with a burst of noise on the front, 120 ms long.
    private static func click(_ r: Double, frequency f: Double, peak: Float) -> [Float] {
        let n = Int((0.12 * r).rounded())
        let z = bandpass(noise(n, seed: 7), r, 3000, 0.8)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / r
            let body = 0.75 * sin(2 * .pi * f * t) * env(t, 0.0008, 0.04) + 0.35 * sin(2 * .pi * 2.42 * f * t) * env(t, 0.0005, 0.012)
            x[i] = Float(body + 1.2 * Double(z[i]) * exp(-t / 0.0015))
        }
        return finish(x, r, peak)
    }

    private static func kick(_ r: Double) -> [Float] {
        let n = Int((0.4 * r).rounded())
        let z = bandpass(noise(n, seed: 3), r, 4000, 0.7)
        var x = [Float](repeating: 0, count: n)
        var phase = 0.0
        let norm = tanh(1.8)
        for i in 0..<n {
            let t = Double(i) / r
            phase += 2 * .pi * (48 + 120 * exp(-t / 0.028)) / r
            let v = sin(phase) * env(t, 0.001, 0.22) + 0.35 * sin(2 * .pi * 260 * t) * env(t, 0.0005, 0.025) + 1.1 * Double(z[i]) * exp(-t / 0.0025)
            x[i] = Float(tanh(1.8 * v) / norm)
        }
        return finish(x, r, 1)
    }

    private static func snare(_ r: Double) -> [Float] {
        let n = Int((0.3 * r).rounded())
        let z = bandpass(noise(n, seed: 5), r, 3500, 0.6)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / r
            let v =
                0.5 * sin(2 * .pi * 190 * t) * env(t, 0.0005, 0.05) + 0.25 * sin(2 * .pi * 330 * t) * env(t, 0.0005, 0.03) + 1.6 * Double(z[i])
                * env(t, 0.0005, 0.075)
            x[i] = Float(v)
        }
        return finish(x, r, 1)
    }

    private static func hat(_ r: Double) -> [Float] {
        let n = Int((0.08 * r).rounded())
        let z = highpass(highpass(noise(n, seed: 9), r, 7000, 0.7), r, 7000, 0.7)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n { x[i] = z[i] * Float(env(Double(i) / r, 0.0003, 0.022)) }
        return finish(x, r, 1)
    }

    private static func sidestick(_ r: Double) -> [Float] {
        let n = Int((0.1 * r).rounded())
        let z = highpass(noise(n, seed: 13), r, 2500, 0.7)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / r
            let v =
                0.6 * sin(2 * .pi * 1750 * t) * env(t, 0.0004, 0.01) + 0.4 * sin(2 * .pi * 760 * t) * env(t, 0.0004, 0.018) + 0.9 * Double(z[i])
                * exp(-t / 0.003)
            x[i] = Float(v)
        }
        return finish(x, r, 1)
    }

    private static func shaker(_ r: Double) -> [Float] {
        let n = Int((0.1 * r).rounded())
        let z = bandpass(noise(n, seed: 17), r, 6500, 1.2)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n { x[i] = z[i] * Float(env(Double(i) / r, 0.01, 0.035)) }
        return finish(x, r, 1)
    }

    /// The drumstick count-in: two clacks on wood.
    private static func sticks(_ r: Double) -> [Float] {
        let n = Int((0.07 * r).rounded())
        let z = highpass(noise(n, seed: 19), r, 3000, 0.7)
        var x = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / r
            let v =
                0.6 * sin(2 * .pi * 2600 * t) * env(t, 0.0003, 0.012) + 0.4 * sin(2 * .pi * 3900 * t) * env(t, 0.0003, 0.008) + 0.8 * Double(z[i])
                * exp(-t / 0.002)
            x[i] = Float(v)
        }
        return finish(x, r, 1)
    }

    // MARK: Helpers

    private static func env(_ t: Double, _ attack: Double, _ decay: Double) -> Double {
        min(t / attack, 1) * exp(-max(t - attack, 0) / decay)
    }

    /// White noise from a fixed seed, so every run of the app and of the tests plays the same sound.
    private static func noise(_ n: Int, seed: UInt32) -> [Float] {
        var state = seed &* 2_654_435_761 | 1
        return (0..<n).map { _ in
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            return Float(state) / Float(UInt32.max) * 2 - 1
        }
    }

    private static func biquad(_ x: [Float], _ r: Double, highpass: Bool, _ f0: Double, _ q: Double) -> [Float] {
        let w = 2 * Double.pi * f0 / r
        let c = cos(w)
        let al = sin(w) / (2 * q)
        let b0 = highpass ? (1 + c) / 2 : al
        let b1 = highpass ? -(1 + c) : 0
        let b2 = highpass ? (1 + c) / 2 : -al
        let a0 = 1 + al
        let a1 = -2 * c
        let a2 = 1 - al
        var y = [Float](repeating: 0, count: x.count)
        var x1 = 0.0
        var x2 = 0.0
        var y1 = 0.0
        var y2 = 0.0
        for i in 0..<x.count {
            let xi = Double(x[i])
            let v = (b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2 = x1
            x1 = xi
            y2 = y1
            y1 = v
            y[i] = Float(v)
        }
        return y
    }

    private static func bandpass(_ x: [Float], _ r: Double, _ f0: Double, _ q: Double) -> [Float] { biquad(x, r, highpass: false, f0, q) }
    private static func highpass(_ x: [Float], _ r: Double, _ f0: Double, _ q: Double) -> [Float] { biquad(x, r, highpass: true, f0, q) }

    /// A 3 ms fade-out so no voice ends on a step, then the whole voice scaled to `peak`.
    private static func finish(_ input: [Float], _ r: Double, _ peak: Float) -> [Float] {
        var x = input
        let fade = Int((0.003 * r).rounded())
        for i in 0..<min(fade, x.count) { x[x.count - 1 - i] *= Float(i) / Float(fade) }
        let loudest = x.reduce(0) { max($0, abs($1)) }
        if loudest > 0 { for i in 0..<x.count { x[i] *= peak / loudest } }
        return x
    }
}
