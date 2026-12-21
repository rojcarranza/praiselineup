// the sounds (the new click at least 5 dB louder than the old, nothing past full scale, every drum hit on its
// scheduled sample over 10 minutes)

import AVFoundation
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// PLS-67: the metronome's sound choice, drum beats and volume.
final class MetronomeSoundTests: XCTestCase {
    private let sampleRate = 48_000.0

    // MARK: Louder

    /// The click as it was before PLS-67 (a 40 ms sine burst: 1,200 Hz at 0.9 on beat 1, 900 Hz at 0.65 after), kept
    /// here as the reference the new click is measured against.
    private func previousClick(accent: Bool) -> [Float] {
        let frames = Int(0.04 * sampleRate)
        let attack = 0.002 * sampleRate
        let decay = 0.006 * sampleRate
        let release = 0.004 * sampleRate
        return (0..<frames).map { i in
            let t = Double(i)
            let envelope = min(t / attack, 1) * exp(-max(t - attack, 0) / decay) * min(Double(frames - i) / release, 1)
            let level: Float = accent ? 0.9 : 0.65
            return level * Float(envelope * sin(2 * .pi * (accent ? 1200.0 : 900.0) * t / sampleRate))
        }
    }

    /// One bar of `pattern` at `bpm` added up at full volume with no engine, every hit at its step.
    private func bar(of pattern: MetronomePattern, bpm: Double, previous: Bool = false) -> [Float] {
        let ticksPerBeat = pattern.meter.ticksPerBeat(for: pattern.sound)
        let ticks = pattern.meter.beatsPerBar * ticksPerBeat
        let step = 60 / bpm / Double(ticksPerBeat) * sampleRate
        var mix = [Float](repeating: 0, count: Int(Double(ticks) * step) + Int(0.5 * sampleRate))
        for tick in 0..<ticks {
            let at = Int((Double(tick) * step).rounded())
            var hits: [(samples: [Float], gain: Float)] = []
            if previous {
                hits.append((samples: previousClick(accent: tick == 0), gain: 1.0))
            } else {
                for hit in pattern.hits(tick: tick) { hits.append((samples: DrumKit.render(hit.voice, sampleRate: sampleRate), gain: hit.gain)) }
            }
            for hit in hits { for (i, v) in hit.samples.enumerated() where at + i < mix.count { mix[at + i] += hit.gain * v } }
        }
        return mix
    }

    /// How loud a phone speaker plays it: the energy over a 400 Hz high-pass, in decibels.
    private func loudness(_ x: [Float]) -> Double {
        let w = 2 * Double.pi * 400 / sampleRate
        let c = cos(w)
        let al = sin(w) / (2 * 0.707)
        let b0 = (1 + c) / 2
        let b1 = -(1 + c)
        let b2 = b0
        let a0 = 1 + al
        let a1 = -2 * c
        let a2 = 1 - al
        var x1 = 0.0
        var x2 = 0.0
        var y1 = 0.0
        var y2 = 0.0
        var energy = 0.0
        for sample in x {
            let xi = Double(sample)
            let y = (b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2 = x1
            x1 = xi
            y2 = y1
            y1 = y
            energy += y * y
        }
        return 10 * log10(energy / Double(x.count))
    }

    // Intent: PLS-67 (captain: "increase the sound a bit"; piece 1 is done when an offline test shows the new click at
    // least 5 dB louder). One bar of 4/4 at 80 bpm in the new click against the same bar in the old one.
    func testNewClickIsAtLeastFiveDecibelsLouderThanTheOldOne() {
        let pattern = MetronomePattern(sound: .click, meter: Meter(time: "4/4"))
        let gain = loudness(bar(of: pattern, bpm: 80)) - loudness(bar(of: pattern, bpm: 80, previous: true))
        print("New click is \(gain) dB louder than the old one")
        XCTAssertGreaterThanOrEqual(gain, 5)
    }

    // Intent: PLS-67 "never past full scale": every sound in every time signature, at the slowest and fastest tempo and
    // full volume, rendered through the real engine, peaks at or under 1.0 and is not silent.
    func testNoSoundGoesPastFullScale() throws {
        for sound in MetronomeSound.allCases {
            for time in ["2/4", "3/4", "4/4", "6/8"] {
                for bpm in [30.0, 250] {
                    let meter = Meter(time: time)
                    let rig = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
                    rig.player.pattern = MetronomePattern(sound: sound, meter: meter)
                    rig.player.gain = MetronomeEngine.gain(volume: 1)
                    let ticks = Double(meter.ticksPerBeat(for: sound))
                    try rig.start(
                        ClickSchedule(
                            bpm: bpm * ticks, beatsPerBar: meter.ticksPerBar(for: sound), countInBars: 1, sampleRate: sampleRate,
                            startSampleTime: Int64(ClickPlayer.startDelay * sampleRate)))
                    try rig.render(seconds: 20)
                    let peak = rig.samples.reduce(0) { max($0, abs($1)) }
                    XCTAssertLessThanOrEqual(peak, 1.0, "\(sound) in \(time) at \(bpm) peaks at \(peak)")
                    XCTAssertGreaterThan(peak, 0.2, "\(sound) in \(time) at \(bpm) is silent")
                }
            }
        }
    }

    // Intent: PLS-67 question 5, "a volume slider beside the sound choice": the slider's setting is the gain the mixer applies.
    func testVolumeSetsTheMixerGain() throws {
        let quiet = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
        let loud = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
        quiet.player.gain = MetronomeEngine.gain(volume: 0.5)
        loud.player.gain = MetronomeEngine.gain(volume: 1)
        for rig in [quiet, loud] {
            try rig.start(
                ClickSchedule(bpm: 100, beatsPerBar: 4, countInBars: 0, sampleRate: sampleRate, startSampleTime: Int64(ClickPlayer.startDelay * sampleRate)))
            try rig.render(seconds: 3)
        }
        let ratio = quiet.samples.reduce(0) { max($0, abs($1)) } / loud.samples.reduce(0) { max($0, abs($1)) }
        XCTAssertEqual(ratio, MetronomeEngine.gain(volume: 0.5), accuracy: 0.01)
        XCTAssertEqual(MetronomeEngine.gain(volume: 1), 1)
        XCTAssertLessThan(MetronomeEngine.gain(volume: MetronomeEngine.volumeRange.lowerBound), 0.05)
    }

    // Intent: PLS-67 question 3, "one choice on this phone": the sound and volume are kept in the phone's own settings and
    // come back on the next launch; an unknown or missing value falls back to the new click at 80%.
    @MainActor func testSoundAndVolumeAreKeptOnThisPhone() throws {
        let suite = "metronome-sound-tests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = MetronomeEngine(defaults: defaults)
        XCTAssertEqual(first.sound, .click)
        XCTAssertEqual(first.volume, MetronomeEngine.defaultVolume)
        XCTAssertEqual(first.volume, 0.8, "PLS-67: the captain chose 80% as the starting volume")
        first.sound = .soft
        first.volume = 0.4
        let second = MetronomeEngine(defaults: defaults)
        XCTAssertEqual(second.sound, .soft)
        XCTAssertEqual(second.volume, 0.4, accuracy: 0.0001)
        second.volume = 7
        XCTAssertEqual(second.volume, 1, "clamped at the top")
        second.volume = 0
        XCTAssertEqual(second.volume, MetronomeEngine.volumeRange.lowerBound, "never silent: the slider stops short of mute")

        defaults.set("kazoo", forKey: MetronomeEngine.soundKey)
        XCTAssertEqual(MetronomeEngine(defaults: defaults).sound, .click)
    }

    // Intent: PLS-67 question 4, "the drummer's stage panel: the louder click, never a drum beat": a sound asked for by the
    // screen plays instead of the chosen one for that run only.
    // The metronome plays on an offline engine, without the audio session: the Mac's audio output takes in nothing while
    // the Mac is in a dark wake, and a simulator app that starts it then is aborted 9 seconds later (ios/README.md).
    @MainActor func testAScreenCanAskForTheClickWhateverIsChosen() throws {
        let suite = "metronome-sound-tests-stage"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let offline = AVAudioEngine()
        try offline.enableManualRenderingMode(
            .offline, format: XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)),
            maximumFrameCount: 4_096)
        let engine = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        engine.sound = .drums
        XCTAssertEqual(engine.playingSound, .drums)
        engine.start(owner: .tools, bpm: 90, time: "4/4", countInBars: 0, sound: .click)
        XCTAssertTrue(engine.isPlaying, "the click started")
        XCTAssertEqual(engine.playingSound, .click)
        XCTAssertEqual(engine.sound, .drums, "the chosen sound is untouched")
        engine.stop()
        engine.start(owner: .tools, bpm: 90, time: "4/4", countInBars: 0)
        XCTAssertTrue(engine.isPlaying, "the chosen sound started")
        XCTAssertEqual(engine.playingSound, .drums)
        engine.stop()
    }

    // MARK: Drum beats

    // Intent: PLS-67 question 2, "two big beats a bar, each split into three eighth notes", and its assumption that 6/8 keeps
    // six beat lights with 1 and 4 drawn larger; the other signatures keep one light a beat, a drum beat playing eighths between.
    func testSixEightCountsTwoBigBeatsAndKeepsSixLights() {
        let six = Meter(time: "6/8")
        XCTAssertTrue(six.isCompound)
        XCTAssertEqual(six.beatsPerBar, 2)
        XCTAssertEqual(six.lights, 6)
        XCTAssertEqual(six.lightGroup, 3)
        for sound in MetronomeSound.allCases {
            XCTAssertEqual(six.ticksPerBar(for: sound), 6)
            XCTAssertEqual((0..<6).map { six.light(tick: $0, sound: sound) }, [0, 1, 2, 3, 4, 5])
        }
        let four = Meter(time: "4/4")
        XCTAssertFalse(four.isCompound)
        XCTAssertEqual(four.lights, 4)
        XCTAssertEqual(four.lightGroup, 0)
        XCTAssertEqual(four.ticksPerBar(for: .click), 4)
        XCTAssertEqual(four.ticksPerBar(for: .drums), 8)
        XCTAssertEqual((0..<8).map { four.light(tick: $0, sound: .drums) }, [0, 0, 1, 1, 2, 2, 3, 3])
        XCTAssertEqual(Meter(time: "3/4").ticksPerBar(for: .soft), 6)
        XCTAssertEqual(Meter(time: "2/4").lights, 2)
    }

    private func voices(_ sound: MetronomeSound, _ time: String, _ tick: Int) -> Set<DrumKit.Voice> {
        Set(MetronomePattern(sound: sound, meter: Meter(time: time)).hits(tick: tick).map(\.voice))
    }

    // Intent: PLS-67 question 1, "a drum beat with kick, snare and hi-hat, in a normal and a soft version": the kick on 1 (and 3
    // in four), the snare on 2 and 4 (2 and 3 in three), the hi-hat on every eighth; the soft beat swaps in a side stick and a shaker.
    func testDrumBeatPatternsForEachTimeSignature() {
        let fourBar: [Set<DrumKit.Voice>] = [[.kick, .hat], [.hat], [.snare, .hat], [.hat], [.kick, .hat], [.hat], [.snare, .hat], [.hat]]
        XCTAssertEqual((0..<8).map { voices(.drums, "4/4", $0) }, fourBar)
        XCTAssertEqual((0..<6).map { voices(.drums, "3/4", $0) }, [[.kick, .hat], [.hat], [.snare, .hat], [.hat], [.snare, .hat], [.hat]])
        XCTAssertEqual((0..<4).map { voices(.drums, "2/4", $0) }, [[.kick, .hat], [.hat], [.snare, .hat], [.hat]])
        XCTAssertEqual((0..<6).map { voices(.drums, "6/8", $0) }, [[.kick, .hat], [.hat], [.hat], [.snare, .hat], [.hat], [.hat]])
        XCTAssertEqual(
            (0..<8).map { voices(.soft, "4/4", $0) },
            [[.kick, .shaker], [.shaker], [.side, .shaker], [.shaker], [.kick, .shaker], [.shaker], [.side, .shaker], [.shaker]])
        XCTAssertEqual((0..<6).map { voices(.soft, "6/8", $0) }, [[.kick, .shaker], [.shaker], [.shaker], [.side, .shaker], [.shaker], [.shaker]])
    }

    // Intent: the captain's count-in report: every sound counts in a full bar of drumsticks in the song's meter, the first
    // a little louder. A drum beat steps in eighths so it sticks on the beats; the click steps once a beat; 6/8 sticks every eighth.
    func testCountInsAreSticksForEverySound() {
        func countIn(_ sound: MetronomeSound, _ time: String, _ tick: Int) -> [Hit] {
            MetronomePattern(sound: sound, meter: Meter(time: time)).countInHits(tick: tick)
        }
        XCTAssertEqual(countIn(.drums, "4/4", 0), [Hit(voice: .sticks, gain: 0.7)])
        XCTAssertEqual(countIn(.drums, "4/4", 1), [])
        XCTAssertEqual(countIn(.soft, "4/4", 2), [Hit(voice: .sticks, gain: 0.5)])
        XCTAssertEqual((0..<6).map { countIn(.drums, "6/8", $0).count }, [1, 1, 1, 1, 1, 1])
        for (time, beats) in [("4/4", 4), ("3/4", 3), ("2/2", 2), ("6/8", 6)] {
            let hits = (0..<Meter(time: time).ticksPerBar(for: .click)).map { countIn(.click, time, $0) }
            XCTAssertEqual(hits.count, beats, time)
            XCTAssertEqual(hits.map { $0.first?.voice }, Array(repeating: .sticks, count: beats), time)
            XCTAssertEqual(hits.first?.first?.gain, 0.7, time)
        }
        XCTAssertEqual(MetronomePattern(sound: .click, meter: Meter(time: "4/4")).hits(tick: 0).map(\.voice), [.clickAccent])
        XCTAssertEqual(MetronomePattern(sound: .click, meter: Meter(time: "4/4")).hits(tick: 1).map(\.voice), [.clickBeat])
    }

    // Intent: the captain's report, count 1 never sounded. Through the real engine started as the song page starts it,
    // a tap on the output sees every count-in stick: starting the 20 player nodes took longer than beat 0's head start.
    // PLS-825: nor does a held main thread cost a stick. The test runner held it about half a second after a run's first
    // click started, while it recorded the audio session's main-thread warning, and on a busy Mac the second stick was lost.
    @MainActor func testLiveCountInReachesTheOutputInFull() throws {
        // A Mac in a dark wake takes no sound in: opening its output aborts the app 9 s later (PLS-826). The scheme's pre-action
        // (Tools/audio_output_probe.py) sets this when a silent clip on the Mac did not finish; the in-memory twin below still runs.
        try XCTSkipIf(
            UserDefaults.standard.bool(forKey: "plMacOutputStalled"),
            "the Mac's audio output takes nothing in (a dark wake): opening it would abort the app after 9 s")
        assertCountInReachesTheTap(makeEngine: { AVAudioEngine() }, managesSession: true)
    }

    // Intent: PLS-826, "a silent check every run": the same count-in check on the in-memory engine, which opens no audio output, so it
    // runs in a dark wake too. It fails on the engine before the busy-app fix (PLS-825); the dropped count 1 shows only on the live test.
    @MainActor func testSilentCountInReachesTheOutputInFull() throws {
        assertCountInReachesTheTap(makeEngine: { SilentAudioEngine() }, managesSession: false)
    }

    @MainActor private func assertCountInReachesTheTap(
        makeEngine: () -> AVAudioEngine, managesSession: Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        for sound in MetronomeSound.allCases {
            let engine = makeEngine()
            let suite = "count-in-live-\(sound.rawValue)"
            let defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            let metronome = MetronomeEngine(defaults: defaults, engine: engine, managesSession: managesSession)
            metronome.volume = 0.1
            _ = engine.mainMixerNode
            let tap = LiveTap()
            metronome.start(owner: .song, bpm: 100, time: "4/4", countInBars: 1, sound: sound)
            XCTAssertTrue(metronome.isPlaying, file: file, line: line)
            engine.mainMixerNode.installTap(onBus: 0, bufferSize: 512, format: engine.mainMixerNode.outputFormat(forBus: 0), block: tap.block)
            // Held past the second stick's time.
            Thread.sleep(forTimeInterval: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(1.8))
            metronome.stop()
            engine.mainMixerNode.removeTap(onBus: 0)
            let (samples, rate) = tap.result()
            // At 100 BPM the sticks fall 0.6 s apart from 0.05-0.2 s after the tap starts and the song's first beat 2.4 s after the first stick,
            // so the first 2.2 s hold exactly the count-in.
            let counted = LiveTap.onsets(samples, rate: rate).filter { $0 < 2.2 }
            XCTAssertEqual(counted.count, 4, "\(sound) counted in \(counted)", file: file, line: line)
        }
    }

    // Intent: PLS-67 piece 2 "every hit lands within 1 ms over 10 minutes". Rendered through the real engine, the output is
    // compared with the same hits added up at the times the schedule gives them: a hit even one sample off leaves a large
    // difference at its onset, so the largest difference must stay far below a hit's own size.
    func testEveryDrumHitLandsOnItsStepOverTenMinutes() throws {
        try assertHitsLand(sound: .drums, time: "4/4", bpm: 80, countInBars: 1, seconds: 600)
        try assertHitsLand(sound: .soft, time: "6/8", bpm: 76, countInBars: 2, seconds: 600)
    }

    func testEveryHitLandsInThreeFourTwoFourAndSixEight() throws {
        try assertHitsLand(sound: .drums, time: "3/4", bpm: 133, countInBars: 1, seconds: 60)
        try assertHitsLand(sound: .soft, time: "2/4", bpm: 250, countInBars: 1, seconds: 60)
        try assertHitsLand(sound: .click, time: "6/8", bpm: 200, countInBars: 1, seconds: 60)
        try assertHitsLand(sound: .drums, time: "4/4", bpm: 250, countInBars: 1, seconds: 60)
        try assertHitsLand(sound: .click, time: "4/4", bpm: 30, countInBars: 1, seconds: 60)
    }

    // Intent: tempo change while a drum beat plays keeps the bar's place (PLS-67 keeps today's tempo behaviour): the hits
    // after the change are the same table, one new step apart.
    func testTempoChangeInADrumBeatKeepsTheBar() throws {
        let meter = Meter(time: "4/4")
        let rig = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
        rig.player.pattern = MetronomePattern(sound: .drums, meter: meter)
        var schedule = ClickSchedule(
            bpm: 120, beatsPerBar: 8, countInBars: 0, sampleRate: sampleRate, startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
        try rig.start(schedule)
        try rig.render(seconds: 4)
        schedule.bpm = 180
        rig.player.change(schedule: schedule)
        try rig.render(seconds: 4)
        let changed = try XCTUnwrap(rig.player.schedule)
        XCTAssertEqual(changed.beat(index: rig.player.nextBeatIndex).beatInBar, rig.player.nextBeatIndex % 8)
        XCTAssertGreaterThan(rig.samples.suffix(Int(sampleRate)).reduce(0) { max($0, abs($1)) }, 0.1, "the beat carried on")
    }

    private func assertHitsLand(
        sound: MetronomeSound, time: String, bpm: Double, countInBars: Int, seconds: Double,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let meter = Meter(time: time)
        let pattern = MetronomePattern(sound: sound, meter: meter)
        let ticksPerBeat = Double(meter.ticksPerBeat(for: sound))
        let schedule = ClickSchedule(
            bpm: bpm * ticksPerBeat, beatsPerBar: meter.ticksPerBar(for: sound), countInBars: countInBars,
            sampleRate: sampleRate, startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
        let rig = try OfflineClick(sampleRate: sampleRate, keepsSamples: true)
        rig.player.pattern = pattern
        try rig.start(schedule)
        try rig.render(seconds: seconds)

        var expected = [Float](repeating: 0, count: rig.samples.count)
        var voices: [DrumKit.Voice: [Float]] = [:]
        var index = 0
        var hitCount = 0
        while schedule.sampleTime(ofBeat: index) < Int64(expected.count) {
            let position = schedule.beat(index: index)
            let at = Int(schedule.sampleTime(ofBeat: index))
            for hit in position.isCountIn ? pattern.countInHits(tick: position.beatInBar) : pattern.hits(tick: position.beatInBar) {
                let voice = voices[hit.voice] ?? DrumKit.render(hit.voice, sampleRate: sampleRate)
                voices[hit.voice] = voice
                for (i, v) in voice.enumerated() where at + i < expected.count { expected[at + i] += hit.gain * v }
                hitCount += 1
            }
            index += 1
        }
        // The engine's mixer places a mono voice in the stereo output at a fixed level; find it, then compare.
        var dot = 0.0
        var norm = 0.0
        for i in 0..<expected.count {
            dot += Double(rig.samples[i]) * Double(expected[i])
            norm += Double(expected[i]) * Double(expected[i])
        }
        let level = Float(dot / norm)
        XCTAssertGreaterThan(level, 0.4, "the mix is missing hits", file: file, line: line)
        var worst: Float = 0
        for i in 0..<expected.count { worst = max(worst, abs(rig.samples[i] - level * expected[i])) }
        print("\(sound) \(time) at \(bpm): \(hitCount) hits in \(seconds) s, mixer level \(level), largest difference from the schedule \(worst)")
        XCTAssertLessThan(worst, 0.002, "a hit is off its step: largest difference \(worst) over \(hitCount) hits", file: file, line: line)
    }
}

private final class LiveTap: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var rate = 48_000.0
    var block: AVAudioNodeTapBlock {
        { [self] buffer, _ in
            lock.lock()
            defer { lock.unlock() }
            rate = buffer.format.sampleRate
            samples.append(contentsOf: UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        }
    }
    func result() -> ([Float], Double) {
        lock.lock()
        defer { lock.unlock() }
        return (samples, rate)
    }

    /// Times in seconds where a hit starts: the first sample over 2% of the peak after 10 ms of quiet.
    static func onsets(_ samples: [Float], rate: Double) -> [Double] {
        let threshold = max((samples.map(abs).max() ?? 0) * 0.02, 1e-5)
        var out: [Double] = []
        var quiet = Int(rate * 0.01)
        for (i, x) in samples.enumerated() {
            if abs(x) > threshold {
                if quiet >= Int(rate * 0.01) { out.append(Double(i) / rate) }
                quiet = 0
            } else {
                quiet += 1
            }
        }
        return out
    }
}
