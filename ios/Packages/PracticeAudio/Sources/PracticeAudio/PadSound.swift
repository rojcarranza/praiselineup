import Accelerate
import ChordKit
import Foundation

/// The pad's sound (PLS-329): a soft, held sound in a song's key, made on this device from sine partials, so no recording ships and
/// none is licensed. It is the key's root with its fifth and octaves and no third, so the same pad sits under a major and a minor song.
/// Each voice is tuned a fraction of a hertz apart in the left and right channels, where the two beat slowly against each other, and
/// swells on a slow cycle of its own. Every partial and every swell turns a whole number of times in `loopSeconds`, so the loop's
/// last sample leads into its first as any two samples inside it do, and the loop plays on without a click.
public enum PadSound: Sendable {
    nonisolated static let loopSeconds = 12.0
    /// The root lies from G2 to F♯3 (98 to 185 Hz), under a voice and a guitar and over the bass.
    nonisolated static let lowestRoot = 43
    /// How loud a loop is on average: soft under a band, with room for the swells.
    public nonisolated static let level: Float = 0.12

    /// One voice of the pad: a note `ratio` times the root, its partials falling by `rolloff`, tuned `spread` turns per loop apart
    /// between the channels, and swelling `swells` times a loop by `depth`.
    public struct Voice: Sendable {
        var ratio: Double
        public var level: Float
        var harmonics: Int
        var rolloff: Double
        public var spread: Int
        var swells: Int
        public var depth: Float
        public var phase: Double
    }

    nonisolated static let voices: [Voice] = [
        Voice(ratio: 0.5, level: 0.4, harmonics: 2, rolloff: 2, spread: 1, swells: 1, depth: 0.2, phase: 0.5),
        Voice(ratio: 1, level: 1, harmonics: 6, rolloff: 1.7, spread: 1, swells: 1, depth: 0.25, phase: 0),
        Voice(ratio: 1.5, level: 0.55, harmonics: 4, rolloff: 1.9, spread: 2, swells: 2, depth: 0.35, phase: 0.25),
        Voice(ratio: 2, level: 0.45, harmonics: 3, rolloff: 2, spread: 2, swells: 1, depth: 0.35, phase: 0.75),
        Voice(ratio: 3, level: 0.16, harmonics: 2, rolloff: 2, spread: 3, swells: 3, depth: 0.5, phase: 0.1),
        Voice(ratio: 4, level: 0.09, harmonics: 1, rolloff: 1, spread: 3, swells: 2, depth: 0.6, phase: 0.6),
    ]

    /// The root's pitch class (C is 0) of a key such as "G", "B♭", "Bb" or "F#m"; nil when the key names no note.
    public nonisolated static func pitchClass(ofKey key: String) -> Int? {
        Note.parse(key.trimmingCharacters(in: .whitespaces))?.note.pitchClass
    }

    /// The root's frequency in hertz for a pitch class, in the octave from `lowestRoot`.
    nonisolated static func rootFrequency(pitchClass: Int) -> Double {
        let midi = lowestRoot + ((pitchClass - lowestRoot) % 12 + 12) % 12
        return 440 * pow(2, Double(midi - 69) / 12)
    }

    /// One loop of the pad in a pitch class at `sampleRate`, left and right.
    public nonisolated static func render(pitchClass: Int, sampleRate: Double) -> (left: [Float], right: [Float]) {
        let frames = Int((sampleRate * loopSeconds).rounded())
        let n = vDSP_Length(frames)
        let root = rootFrequency(pitchClass: pitchClass)
        var channels = [[Float](repeating: 0, count: frames), [Float](repeating: 0, count: frames)]
        var turns = [Double](repeating: 0, count: frames)
        var wave = [Float](repeating: 0, count: frames)
        var voice = [Float](repeating: 0, count: frames)
        var swell = [Float](repeating: 0, count: frames)
        for v in voices {
            // Whole turns a loop: the note's own, nearest to its true pitch, then one channel a little under and the other over.
            let centre = (root * v.ratio * loopSeconds).rounded()
            for channel in 0..<2 {
                let turnsPerLoop = centre + Double(2 * channel - 1) * Double(v.spread)
                voice.withUnsafeMutableBufferPointer { out in
                    vDSP_vclr(out.baseAddress!, 1, n)
                    // The fifth harmonic is two octaves and a major third over its note: it is left out, so the pad holds no third.
                    for h in 1...v.harmonics where h % 5 != 0 {
                        sine(turnsPerLoop: turnsPerLoop * Double(h), phase: 0, turns: &turns, into: &wave)
                        var amplitude = v.level / Float(pow(Double(h), v.rolloff))
                        wave.withUnsafeBufferPointer { vDSP_vsma($0.baseAddress!, 1, &amplitude, out.baseAddress!, 1, out.baseAddress!, 1, n) }
                    }
                }
                // The swell: 1 at its top, 1 - depth at its foot, the two channels a quarter turn apart.
                sine(turnsPerLoop: Double(v.swells), phase: v.phase + Double(channel) * 0.25, turns: &turns, into: &swell)
                swell.withUnsafeMutableBufferPointer { s in
                    var half = v.depth / 2
                    var middle = 1 - v.depth / 2
                    vDSP_vsmsa(s.baseAddress!, 1, &half, &middle, s.baseAddress!, 1, n)
                    voice.withUnsafeBufferPointer { a in
                        channels[channel].withUnsafeMutableBufferPointer { c in
                            vDSP_vma(a.baseAddress!, 1, s.baseAddress!, 1, c.baseAddress!, 1, c.baseAddress!, 1, n)
                        }
                    }
                }
            }
        }
        var squares: Float = 0
        for channel in channels.indices {
            var sum: Float = 0
            channels[channel].withUnsafeBufferPointer { vDSP_svesq($0.baseAddress!, 1, &sum, n) }
            squares += sum
        }
        let rms = sqrt(squares / Float(2 * frames))
        if rms > 0 {
            var scale = level / rms
            for channel in channels.indices {
                channels[channel].withUnsafeMutableBufferPointer { vDSP_vsmul($0.baseAddress!, 1, &scale, $0.baseAddress!, 1, n) }
            }
        }
        return (channels[0], channels[1])
    }

    /// sin(2π(turnsPerLoop · n / frames + phase)) for every sample n, from the fraction of a turn each sample is at, worked out in
    /// double precision so a high partial keeps its pitch to the loop's end.
    private nonisolated static func sine(turnsPerLoop: Double, phase: Double, turns: inout [Double], into out: inout [Float]) {
        let count = turns.count
        var start = phase
        var step = turnsPerLoop / Double(count)
        turns.withUnsafeMutableBufferPointer { t in
            vDSP_vrampD(&start, &step, t.baseAddress!, 1, vDSP_Length(count))
            vDSP_vfracD(t.baseAddress!, 1, t.baseAddress!, 1, vDSP_Length(count))
            out.withUnsafeMutableBufferPointer { o in
                vDSP_vdpsp(t.baseAddress!, 1, o.baseAddress!, 1, vDSP_Length(count))
                var two: Float = 2
                vDSP_vsmul(o.baseAddress!, 1, &two, o.baseAddress!, 1, vDSP_Length(count))
                var n = Int32(count)
                vvsinpif(o.baseAddress!, o.baseAddress!, &n)
            }
        }
    }
}
