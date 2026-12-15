// Moved from ios/README.md, where this suite was described (README line 99):
//
// the screen kept awake while the app is on screen and auto-lock in the background, the pad (`PadTests`: each starter
// song's key gives a pad strongest on its root with no third and nothing near full scale, the loop joins without a
// click, and rendered offline through its own engine the pad follows the sample lineup from D to D to C, playing on
// into the song in the same key, sounding both keys halfway across and never going quiet, then fading out; stopping
// the click leaves the pad its audio session; `PlaybackSessionTests`: it also leaves another sound its session, and a
// key listen ending under a playing holder brings playback back; a call, Siri or an alarm (`AudioRunTests`, with the
// pad's in `PadTests`; the captain's answer `resume: carry-on`): one interruption reaches every holder and listener
// once, the click shows as stopped and carry on by themselves only when iOS offers to resume, with the tempo and time
// of the song shown then, the pad stays on and carries on on iOS's offer, and the tuner closes its microphone for the
// call, listens again when iOS gives the audio back and ends a listen that its page left during the microphone
// question)

import Accelerate
import AVFoundation
import Foundation
import Testing
@testable import PraiseLineup

/// Intent (the captain's pick, PLS-329): "Pads in the song's key. A soft pad, made on the device, follows each setlist song's key and
/// fades across on a song change." The pad is made from the app's own code, so the tests read what it renders: each starter song's key
/// gives a pad on that key's root that a band can play over in major or minor, the loop plays on without a click, and the pad rendered
/// offline through its own engine crosses from one lineup song's key to the next with no gap.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(2)))
struct PadTests {
    private nonisolated static let sampleRate = 48_000.0

    /// The keys the starter songs are in, as their charts name them.
    nonisolated static let starterKeys = Array(Set(StarterLibrary.songs.map(\.key))).sorted()

    // MARK: The sound

    /// Making and reading a loop needs no main actor, and keeps off it so that other tests are not left waiting for it. `@concurrent`:
    /// a synchronous `nonisolated` test would still run on the suite's main actor.
    @Test(arguments: starterKeys)
    @concurrent nonisolated func aSongsKeyGivesASoftPadOnItsRootWithNoThird(key: String) async throws {
        let root = try #require(PadSound.pitchClass(ofKey: key), "\(key) names no note")
        let loop = PadSound.render(pitchClass: root, sampleRate: Self.sampleRate)
        let energy = Self.pitchClassEnergy(Array(loop.left.prefix(Int(Self.sampleRate))))
        let strongest = try #require(energy.indices.max { energy[$0] < energy[$1] })
        #expect(strongest == root, "a pad for \(key) sounds strongest on \(KeyNames.name(pitchClass: strongest))")
        // No third: the same pad sits under a song in the major key and one in the minor key on that root.
        for third in [3, 4] {
            let share = energy[(root + third) % 12] / energy[root]
            // No third, even a harmonic's: 40 dB under the root at most.
            #expect(share < 0.0001, "a pad for \(key) holds a third (\(third) semitones) at \(share) of its root")
        }
        // Soft: far from full scale, so it sits under the band and never clips.
        let peak = max(loop.left.map(abs).max() ?? 0, loop.right.map(abs).max() ?? 0)
        #expect(peak < 0.8, "a pad for \(key) peaks at \(peak)")
    }

    /// A step from the loop's last sample to its first no bigger than the steps inside it, in both channels: no click each time it loops.
    @Test @concurrent nonisolated func theLoopPlaysOnWithoutAClick() async throws {
        let loop = PadSound.render(pitchClass: try #require(PadSound.pitchClass(ofKey: "D")), sampleRate: Self.sampleRate)
        for samples in [loop.left, loop.right] {
            let largestStep = zip(samples.dropFirst(), samples).map { abs($0 - $1) }.max() ?? 0
            let join = abs(samples[0] - samples[samples.count - 1])
            #expect(join <= largestStep, "the loop's join steps \(join), the largest step inside it \(largestStep)")
        }
    }

    // MARK: Following the setlist

    /// This Sunday's sample lineup: Holy, Holy, Holy in D, Come Thou Fount in D, then It Is Well with My Soul in C. The pad comes in on D,
    /// plays on unbroken into the next song in D, crosses to C with both keys sounding halfway and never a quiet moment, and fades out.
    @Test func thePadFollowsTheLineupAndFadesAcrossOnASongChange() async throws {
        let keys = try ["holy", "fount", "well"].map { id in try #require(SampleChurch.songs.first { $0.id == id }?.key) }
        #expect(keys == ["D", "D", "C"], "the sample lineup's keys changed: \(keys)")
        let d = try #require(PadSound.pitchClass(ofKey: keys[0])), c = try #require(PadSound.pitchClass(ofKey: keys[2]))
        // The pad swells as it plays, so a gap is measured against the quietest tenth of a second either key's loop has of its own.
        let ownQuietest = try #require([d, c].map { pitchClass in
            let loop = PadSound.render(pitchClass: pitchClass, sampleRate: Self.sampleRate)
            return Self.quietestWindow(zip(loop.left, loop.right).map(+))
        }.min())
        let rig = try OfflinePad(sampleRate: Self.sampleRate)

        rig.pad.start(key: keys[0])
        try await rig.settle()
        try rig.render(seconds: PadEngine.fadeIn + 1)
        #expect(rig.pad.key == "D")
        let first = Self.pitchClassEnergy(rig.last(seconds: 1))
        #expect(first.indices.max { first[$0] < first[$1] } == d)

        // The next song is in the same key: the pad plays on, never dipping.
        rig.pad.follow(key: keys[1])
        try await rig.settle()
        let handedOver = rig.pad.loopsHandedOver
        try rig.render(seconds: 1)
        #expect(rig.pad.loopsHandedOver == handedOver, "a song in the same key started the pad again")
        #expect(Self.quietestWindow(rig.last(seconds: 1)) > 0.95 * ownQuietest, "the pad dipped on a song in the same key")

        // It Is Well is in C: the pad crosses over `crossfade` seconds, with no gap.
        rig.pad.follow(key: keys[2])
        try await rig.settle()
        #expect(rig.pad.key == "C")
        try rig.render(seconds: PadEngine.crossfade / 2)
        let halfway = Self.pitchClassEnergy(rig.last(seconds: 0.5))
        #expect(halfway[d] > 0.2 * halfway[c] && halfway[c] > 0.2 * halfway[d], "halfway both keys sound: D \(halfway[d]), C \(halfway[c])")
        try rig.render(seconds: PadEngine.crossfade / 2 + 1)
        let crossing = rig.last(seconds: PadEngine.crossfade + 1)
        #expect(Self.quietestWindow(crossing) > 0.8 * ownQuietest, "the pad went quiet crossing from D to C")
        let after = Self.pitchClassEnergy(rig.last(seconds: 1))
        #expect(after.indices.max { after[$0] < after[$1] } == c)
        #expect(after[d] < 0.05 * after[c], "D still sounds under C: \(after[d] / after[c])")

        rig.pad.stop()
        #expect(!rig.pad.isOn)
        try rig.render(seconds: PadEngine.fadeOut + 0.5)
        #expect(Self.rms(rig.last(seconds: 0.4)) < 0.001, "the pad still sounds after fading out")
    }

    /// The click claims the audio session for the length of a song in stage mode and lets it go at each song change; letting the session
    /// go stops every engine still playing, so the pad holds its own claim and the session goes only when both are done.
    @Test func stoppingTheClickLeavesThePadItsSession() {
        var calls: [String] = []
        let session = PlaybackSession(activate: { _ in calls.append("active") }, deactivate: { calls.append("inactive") })
        let click = NSObject(), pad = NSObject()
        session.claim(by: pad)
        session.claim(by: click)
        session.release(by: click)
        #expect(!calls.contains("inactive"), "stopping the click let the session go under the pad")
        session.claim(by: click)
        session.release(by: pad)
        session.release(by: click)
        #expect(calls.last == "inactive")
        #expect(calls.filter { $0 == "inactive" }.count == 1)
    }

    /// Source: the captain's answer `resume: carry-on` (PLS-492 change 26): after a call the pad carries on when iOS says it may, and
    /// stays on, awaiting the next song, when it does not.
    @Test func aCallSuspendsThePadAndItCarriesOnWhenIOSOffersToResume() async throws {
        let rig = try OfflinePad(sampleRate: Self.sampleRate)
        rig.pad.start(key: "G")
        try await rig.settle()
        #expect(rig.pad.run == .running)
        rig.pad.systemEvent(.systemStopped)
        #expect(rig.pad.run == .suspended)
        #expect(rig.pad.isOn, "the pad stays on through a call")
        rig.engine.stop()
        rig.pad.systemEvent(.systemResumed(shouldResume: true))
        #expect(rig.pad.run == .running)
        #expect(rig.engine.isRunning)
        rig.pad.systemEvent(.systemStopped)
        rig.engine.stop()
        rig.pad.systemEvent(.systemResumed(shouldResume: false))
        #expect(!rig.engine.isRunning, "the pad carried on without iOS's offer")
        rig.pad.follow(key: "G")
        #expect(rig.engine.isRunning, "the next song did not bring the pad back")
    }

    // MARK: Reading the sound

    private static func rms(_ samples: [Float]) -> Float {
        sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
    }

    /// The loudness of the quietest tenth of a second.
    private static func quietestWindow(_ samples: [Float]) -> Float {
        let window = Int(sampleRate / 10)
        return stride(from: 0, to: samples.count - window + 1, by: window).map { rms(Array(samples[$0..<($0 + window)])) }.min() ?? 0
    }

    /// The energy at each pitch class (C is 0): the spectrum of the samples under a Hann window, each frequency from C1 to B7 counted
    /// with the semitone nearest it, so a partial tuned a little off the equal-tempered pitch, as a harmonic is, still counts.
    nonisolated static func pitchClassEnergy(_ samples: [Float]) -> [Double] {
        let log2n = vDSP_Length(ceil(log2(Double(samples.count))))
        let n = 1 << Int(log2n)
        var frame = [Float](repeating: 0, count: n)
        let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: samples.count, isHalfWindow: false)
        vDSP.multiply(samples, window, result: &frame[0..<samples.count])
        var re = [Float](repeating: 0, count: n / 2), im = re
        let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        defer { vDSP_destroy_fftsetup(setup) }
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                frame.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(n / 2)) }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
            }
        }
        var energy = [Double](repeating: 0, count: 12)
        for bin in 1..<n / 2 {
            let midi = Int((69 + 12 * log2(Double(bin) * sampleRate / Double(n) / 440)).rounded())
            guard (24..<108).contains(midi) else { continue }
            energy[midi % 12] += Double(re[bin] * re[bin] + im[bin] * im[bin])
        }
        return energy
    }
}

/// The pad on an engine rendering offline, one tick of its fades at a time, keeping the left and right channels summed.
@MainActor
private final class OfflinePad {
    let engine = AVAudioEngine()
    let pad: PadEngine
    let sampleRate: Double
    private let block: AVAudioPCMBuffer
    private let taken = TakenHits()
    private var listening = false
    private(set) var samples: [Float] = []

    init(sampleRate: Double) throws {
        self.sampleRate = sampleRate
        let frames = AVAudioFrameCount(sampleRate * PadEngine.tickInterval)
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: frames)
        block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        pad = PadEngine(engine: engine, managesSession: false, ticksItself: false)
    }

    isolated deinit { taken.stopListening() }

    /// Waits for the loop being made, then for the nodes to take every loop handed to them. Call it right after each start or follow.
    func settle() async throws {
        // Before the first loop is handed over: the nodes are made as the pad starts, and the loop follows once it is rendered.
        if !listening {
            for node in pad.playerNodes { try taken.listen(to: node) }
            listening = true
        }
        await pad.rendering?.value
        try taken.wait(for: pad.loopsHandedOver)
    }

    func render(seconds: Double) throws {
        var left = Int(seconds * sampleRate)
        while left > 0 {
            let frames = AVAudioFrameCount(min(left, Int(block.frameCapacity)))
            let status = try engine.renderOffline(frames, to: block)
            guard status == .success else { throw OfflineClick.RenderError.status(status) }
            let l = block.floatChannelData![0], r = block.floatChannelData![1]
            for i in 0..<Int(block.frameLength) { samples.append(l[i] + r[i]) }
            pad.advance(by: Double(block.frameLength) / sampleRate)
            left -= Int(block.frameLength)
        }
    }

    func last(seconds: Double) -> [Float] { Array(samples.suffix(Int(seconds * sampleRate))) }
}
