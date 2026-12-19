// the click's drift (rendered offline, each block only once the player nodes have taken every click handed to them,
// since a node takes them in on a queue of its own in real time)
//
// the player rendered offline (key and tempo change while playing, the loop never goes quiet)

import XCTest
import AVFoundation
import AudioToolbox
@testable import PraiseLineup

final class MetronomeTests: XCTestCase {
    private let sampleRate = 48_000.0
    private var oneMillisecond: Int64 { Int64(sampleRate / 1000) }

    // Intent: plan PRE-9 and tech spec 16, "the click drifts less than 1 millisecond over 10 minutes in an offline test",
    // and "beat callbacks match the rendered clicks": every click lands within 1 ms of its scheduled sample and
    // beat(atSampleTime:) names the count-in bar and the accents at the rendered onsets.
    func testClickDriftsLessThanOneMillisecondOverTenMinutesOffline() throws {
        let rig = try OfflineClick(sampleRate: sampleRate)
        let schedule = ClickSchedule(bpm: 72, beatsPerBar: 3, countInBars: 1, sampleRate: sampleRate,
                                     startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
        try rig.start(schedule)
        try rig.render(seconds: 600)
        XCTAssertEqual(rig.renderedFrames, 28_800_000)

        var expected = 0
        while schedule.sampleTime(ofBeat: expected) < rig.renderedFrames { expected += 1 }
        XCTAssertLessThanOrEqual(abs(rig.onsets.count - expected), 1, "rendered \(rig.onsets.count) clicks, expected \(expected)")

        var maxDeviation: Int64 = 0
        for (index, onset) in rig.onsets.enumerated() {
            maxDeviation = max(maxDeviation, abs(onset - schedule.sampleTime(ofBeat: index)))
        }
        XCTAssertLessThan(maxDeviation, oneMillisecond,
                          "largest deviation \(maxDeviation) samples over \(rig.onsets.count) clicks in 10 minutes")
        print("Metronome drift: largest deviation \(maxDeviation) samples over \(rig.onsets.count) clicks in 10 minutes")

        // Beat callbacks: the count-in bar, then bar 1, read back at the rendered onsets and at the scheduled times.
        for index in 0..<6 {
            for time in [rig.onsets[index], schedule.sampleTime(ofBeat: index)] {
                let beat = try XCTUnwrap(schedule.beat(atSampleTime: time))
                XCTAssertEqual(beat.index, index)
                XCTAssertEqual(beat.beatInBar, index % 3)
                XCTAssertEqual(beat.isCountIn, index < 3)
                XCTAssertEqual(beat.isAccent, index % 3 == 0)
            }
        }
        // The player's own clock works in manual rendering: it sits within one block of the rendered frames.
        let now = try XCTUnwrap(rig.player.currentSampleTime)
        XCTAssertLessThanOrEqual(abs(now - rig.renderedFrames), Int64(rig.blockFrames))
        XCTAssertEqual(rig.player.currentBeat()?.index, schedule.beat(atSampleTime: now)?.index)
        rig.player.stop()
        XCTAssertNil(rig.player.currentBeat())
    }

    // Intent: changing tempo while playing keeps the phase (the next click lands one new interval after the last)
    // and never schedules a beat twice, so no two clicks come closer than the new interval allows.
    func testTempoChangeKeepsPhaseAndNeverDoublesAClick() throws {
        let rig = try OfflineClick(sampleRate: sampleRate)
        var schedule = ClickSchedule(bpm: 60, beatsPerBar: 4, countInBars: 0, sampleRate: sampleRate,
                                     startSampleTime: Int64(ClickPlayer.startDelay * sampleRate))
        try rig.start(schedule)
        try rig.render(seconds: 5)
        let changeFrame = rig.renderedFrames
        // The last beat handed to the node before the change: the new schedule continues from it.
        let anchor = rig.player.nextBeatIndex - 1
        schedule.bpm = 90
        rig.player.change(schedule: schedule)
        try rig.render(seconds: 10)

        let onsets = rig.onsets
        let oldInterval = Int64(60 / 60 * sampleRate), newInterval = Int64(60 / 90 * sampleRate)
        let intervals = zip(onsets.dropFirst(), onsets).map { $0 - $1 }
        XCTAssertGreaterThan(intervals.count, 15)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(intervals.min()), Int64(Double(newInterval) * 0.8), "two clicks too close together")

        let before = onsets.filter { $0 < changeFrame }
        for interval in zip(before.dropFirst(), before).map({ $0 - $1 }) {
            XCTAssertEqual(interval, oldInterval, accuracy: oneMillisecond)
        }
        let after = Array(onsets.drop(while: { $0 < changeFrame }))
        let afterIntervals = zip(after.dropFirst(), after).map { $0 - $1 }
        // The beat already scheduled before the change may still be an old interval away; from then on it is 90 bpm.
        XCTAssertLessThanOrEqual(try XCTUnwrap(afterIntervals.first), oldInterval + oneMillisecond)
        for interval in afterIntervals.dropFirst() {
            XCTAssertEqual(interval, newInterval, accuracy: oneMillisecond, "intervals after the change: \(afterIntervals)")
        }

        // Beat indices carry on across the change: from the anchor beat on, onset n is still beat n on the
        // player's schedule, and the next beat sits exactly one new interval after the anchor.
        let changed = try XCTUnwrap(rig.player.schedule)
        XCTAssertEqual(changed.bpm, 90)
        XCTAssertGreaterThanOrEqual(anchor, 0)
        XCTAssertEqual(changed.sampleTime(ofBeat: anchor + 1) - onsets[anchor], newInterval, accuracy: oneMillisecond)
        for (index, onset) in onsets.enumerated().dropFirst(anchor) {
            XCTAssertEqual(changed.beat(atSampleTime: onset)?.index, index, "onset \(onset)")
        }
        XCTAssertEqual(changed.beat(atSampleTime: onsets[anchor + 1])?.beatInBar, (anchor + 1) % 4)
    }

    // Intent: the bug behind the tempo-change test's rare failure on a busy machine, where one click came 1,085 samples
    // late with only its tail heard: a player node takes each buffer in on a queue of its own, so the rig must not render
    // a hit's block before the node has it. Beat 0 here is handed over just before the block it falls in.
    func testAHitHandedOverJustBeforeItsBlockSoundsOnItsSample() throws {
        let rig = try OfflineClick(sampleRate: sampleRate)
        let schedule = ClickSchedule(bpm: 120, beatsPerBar: 4, countInBars: 0, sampleRate: sampleRate, startSampleTime: 1_000)
        try rig.start(schedule)
        try rig.render(seconds: 2)
        XCTAssertEqual(rig.onsets.count, 4, "onsets \(rig.onsets)")
        for (index, onset) in rig.onsets.enumerated() {
            XCTAssertEqual(onset, schedule.sampleTime(ofBeat: index), accuracy: oneMillisecond, "beat \(index)")
        }
    }

    // Intent (the plan's change 19): one tap must not save an unrelated tempo, so the engine answers no tempo until two taps are in.
    @MainActor func testTheFirstTapGivesCallersNoTempoAndLeavesTheEngineTempo() throws {
        let suite = "metronome-tests-first-tap"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let engine = MetronomeEngine(defaults: defaults, engine: AVAudioEngine(), managesSession: false)
        engine.bpm = 97
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        XCTAssertNil(engine.tap(at: start))
        XCTAssertEqual(engine.bpm, 97)
        XCTAssertEqual(engine.tap(at: start.addingTimeInterval(0.5)), 120)
        XCTAssertEqual(engine.bpm, 120)
    }

    // Intent: tap tempo as in the design kit: taps within 2.5 s, the last five, bpm from their average interval,
    // clamped to 30...250; a single tap only starts the window.
    func testTapTempoAveragesRecentTaps() {
        var taps = TapTempo()
        XCTAssertNil(taps.tap(at: 0))
        XCTAssertEqual(taps.tap(at: 0.5), 120)
        XCTAssertEqual(taps.tap(at: 1.0), 120)
        XCTAssertEqual(taps.tap(at: 1.5), 120)
        XCTAssertEqual(taps.tap(at: 2.0), 120)
        // A sixth tap drops the first: the last five run 0.5 to 2.4, 0.475 s apart.
        XCTAssertEqual(taps.tap(at: 2.4), 126)
        // Taps older than 2.5 s fall out of the window: only 2.0 and 2.4 remain with this one.
        XCTAssertEqual(taps.tap(at: 4.0), 60)
        // A long pause starts over.
        XCTAssertNil(taps.tap(at: 10))
        XCTAssertEqual(taps.tap(at: 10.25), 240)
        XCTAssertEqual(taps.tap(at: 10.45), 250, "clamped at the top")

        var slow = TapTempo()
        XCTAssertNil(slow.tap(at: 0))
        XCTAssertEqual(slow.tap(at: 2.4), 30, "clamped at the bottom")

        XCTAssertEqual(MetronomeEngine.clamp(bpm: 300), 250)
        XCTAssertEqual(MetronomeEngine.clamp(bpm: 10), 30)
    }

    // Intent: ClickSchedule names the count-in bar, then bars of accent and beats, from any sample time.
    func testCountInThenAccentPattern() {
        let schedule = ClickSchedule(bpm: 120, beatsPerBar: 4, countInBars: 1, sampleRate: sampleRate, startSampleTime: 4_800)
        XCTAssertEqual(schedule.samplesPerBeat, 24_000)
        XCTAssertNil(schedule.beat(atSampleTime: 0))
        XCTAssertNil(schedule.beat(atSampleTime: 4_799))
        for index in 0..<12 {
            let time = schedule.sampleTime(ofBeat: index)
            XCTAssertEqual(time, 4_800 + Int64(index) * 24_000)
            for probe in [time, time + 1, schedule.sampleTime(ofBeat: index + 1) - 1] {
                let beat = schedule.beat(atSampleTime: probe)
                XCTAssertEqual(beat?.index, index)
                XCTAssertEqual(beat?.beatInBar, index % 4)
                XCTAssertEqual(beat?.isCountIn, index < 4, "beat \(index)")
                XCTAssertEqual(beat?.isAccent, index % 4 == 0, "beat \(index)")
            }
        }

        // Two bars of count-in at 3/4, then the song.
        let waltz = ClickSchedule(bpm: 90, beatsPerBar: 3, countInBars: 2, sampleRate: sampleRate, startSampleTime: 4_800)
        XCTAssertEqual(waltz.countInBeats, 6)
        XCTAssertEqual(waltz.beat(index: 5), BeatPosition(index: 5, beatInBar: 2, isCountIn: true))
        XCTAssertEqual(waltz.beat(index: 6), BeatPosition(index: 6, beatInBar: 0, isCountIn: false))
        XCTAssertTrue(waltz.beat(index: 6).isAccent)
        XCTAssertFalse(waltz.beat(index: 7).isAccent)

        // No count-in: beat 0 is the first song beat. Beat times come from the index, so an odd tempo never drifts.
        let odd = ClickSchedule(bpm: 71, beatsPerBar: 4, countInBars: 0, sampleRate: sampleRate, startSampleTime: 4_800)
        XCTAssertFalse(odd.beat(index: 0).isCountIn)
        XCTAssertEqual(odd.sampleTime(ofBeat: 1_000), 4_800 + Int64((1_000 * 60 / 71 * sampleRate).rounded()))
        for index in 0..<1_000 {
            XCTAssertEqual(odd.beat(atSampleTime: odd.sampleTime(ofBeat: index))?.index, index)
            XCTAssertEqual(odd.beat(atSampleTime: odd.sampleTime(ofBeat: index + 1) - 1)?.index, index)
        }
    }
}

/// Renders the click offline, block by block, scheduling one lookahead ahead before every block as the live engine
/// does, and finds every click onset: the first sample over a small threshold after at least 10 ms under it.
///
/// A player node hands each buffer it is given to its audio unit on a queue of its own, in real time, and a unit that
/// gets a buffer after its sample has rendered plays it from the next block, without its start. Live, the lookahead is
/// 0.35 s of real time, far more than the queue needs. Offline, 0.35 s of audio renders in well under a millisecond, so
/// on a busy machine a click could reach its unit late. Before every block the rig waits until the units have taken
/// every hit the player has handed over.
final class OfflineClick {
    let engine = AVAudioEngine()
    let player: ClickPlayer
    let sampleRate: Double
    let blockFrames: AVAudioFrameCount
    private(set) var renderedFrames: Int64 = 0
    private(set) var onsets: [Int64] = []
    private let block: AVAudioPCMBuffer
    private let threshold: Float = 0.005
    private let quietFrames: Int
    private var quietRun: Int
    /// The left channel of everything rendered, when asked to keep it.
    private(set) var samples: [Float] = []
    private let keepsSamples: Bool
    private let taken = TakenHits()

    init(sampleRate: Double, blockFrames: AVAudioFrameCount = 4_096, keepsSamples: Bool = false) throws {
        self.keepsSamples = keepsSamples
        self.sampleRate = sampleRate
        self.blockFrames = blockFrames
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: blockFrames)
        player = try ClickPlayer(engine: engine, sampleRate: sampleRate)
        for node in player.allNodes { try taken.listen(to: node) }
        block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: blockFrames))
        quietFrames = Int(sampleRate * 0.01)
        quietRun = quietFrames
        try engine.start()
    }

    deinit { taken.stopListening() }

    func start(_ schedule: ClickSchedule) throws { try player.start(schedule: schedule) }

    func render(seconds: Double) throws {
        let target = renderedFrames + Int64(seconds * sampleRate)
        let lookahead = Int64(ClickPlayer.lookahead * sampleRate)
        while renderedFrames < target {
            player.scheduleBeats(until: renderedFrames + lookahead)
            try taken.wait(for: player.hitsHandedOver)
            let frames = min(blockFrames, AVAudioFrameCount(target - renderedFrames))
            let status = try engine.renderOffline(frames, to: block)
            guard status == .success else { throw RenderError.status(status) }
            scan()
            renderedFrames += Int64(block.frameLength)
        }
    }

    private func scan() {
        let samples = block.floatChannelData![0]
        if keepsSamples { self.samples.append(contentsOf: UnsafeBufferPointer(start: samples, count: Int(block.frameLength))) }
        for i in 0..<Int(block.frameLength) {
            if abs(samples[i]) > threshold {
                if quietRun >= quietFrames { onsets.append(renderedFrames + Int64(i)) }
                quietRun = 0
            } else {
                quietRun += 1
            }
        }
    }

    enum RenderError: Error {
        case status(AVAudioEngineManualRenderingStatus)
        /// The player's audio units had not taken every hit handed over within 10 seconds.
        case hitsNotTaken(handedOver: Int, taken: Int)
    }
}

/// Counts the hits the player nodes' audio units have taken in. A unit says so for every slice it is given
/// (`kAudioUnitProperty_ScheduleAudioSlice`), on its node's own queue, once the slice is in place for its render.
final class TakenHits {
    private let arrived = DispatchSemaphore(value: 0)
    private var taken = 0
    private var units: [AudioUnit] = []
    private static let listener: AudioUnitPropertyListenerProc = { context, _, _, _, _ in
        Unmanaged<TakenHits>.fromOpaque(context).takeUnretainedValue().arrived.signal()
    }

    func listen(to node: AVAudioPlayerNode) throws {
        let bridge = try XCTUnwrap(node.auAudioUnit as? AUAudioUnitV2Bridge, "the player node's audio unit is not a version 2 unit")
        let status = AudioUnitAddPropertyListener(bridge.audioUnit, kAudioUnitProperty_ScheduleAudioSlice, Self.listener,
                                                  Unmanaged.passUnretained(self).toOpaque())
        XCTAssertEqual(status, noErr, "listening for the slices a player node's unit takes")
        units.append(bridge.audioUnit)
    }

    func stopListening() {
        for unit in units {
            AudioUnitRemovePropertyListenerWithUserData(unit, kAudioUnitProperty_ScheduleAudioSlice, Self.listener,
                                                        Unmanaged.passUnretained(self).toOpaque())
        }
        units = []
    }

    /// Returns once the units have taken `handedOver` hits in all. The wait is on the system's uptime clock, which stops
    /// while the computer sleeps, so a sleep cannot use up the 10 seconds.
    func wait(for handedOver: Int) throws {
        while taken < handedOver {
            guard arrived.wait(timeout: .now() + 10) == .success else {
                throw OfflineClick.RenderError.hitsNotTaken(handedOver: handedOver, taken: taken)
            }
            taken += 1
        }
    }
}
