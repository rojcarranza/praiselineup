// The sound of a finished string in the tuner: that it is the approved one, when it may sound, and what the tuner hears meanwhile. Recorded notes with
// the chime mixed in are in the Domain package's `FinishChimeRecordingTests`.

import AVFoundation
import Testing

@testable import PracticeAudio

/// Intent (the plan's goal): the tuner "plays the sound the owner chose on the plan card ... at the chosen loudness ... the last string gets the
/// longer sound", and "the recipes are the functions in that card's own script".
struct FinishChimeTests {
    struct Approved: Sendable, CustomTestStringConvertible {
        var chime: FinishChime
        var count: Int
        /// The approved script's own output at some samples, at 70 percent loudness.
        var samples: [Int: Float]
        var testDescription: String { "note \(chime.note), A4 \(chime.a4), \(chime.strings == nil ? "one string" : "the last string")" }
    }

    private static let guitar = [40, 45, 50, 55, 59, 64]

    @Test(arguments: [
        Approved(
            chime: FinishChime(note: 40, a4: 440), count: 26_400,
            samples: [30: 0.009262, 1_000: -0.212345, 5_000: -0.043432, 12_000: 0.082098, 26_000: -0.002178]),
        Approved(
            chime: FinishChime(note: 59, a4: 432), count: 26_400,
            samples: [30: -0.015289, 1_000: 0.237659, 5_000: -0.069654, 12_000: -0.108260, 26_000: 0.002339]),
        Approved(
            chime: FinishChime(note: 64, strings: guitar, a4: 440), count: 81_600,
            samples: [30: 0.006163, 1_000: -0.141307, 5_000: -0.028903, 20_000: -0.106437, 40_000: 0.138909, 81_000: -0.006598]),
        Approved(
            chime: FinishChime(note: 64, strings: guitar, a4: 432), count: 81_600,
            samples: [30: 0.007691, 1_000: 0.003790, 5_000: -0.159756, 20_000: -0.266081, 40_000: 0.074192, 81_000: -0.003595]),
    ]) func theChimeIsTheApprovedRecipe(approved: Approved) {
        let made = approved.chime.samples()
        #expect(made.count == approved.count)
        for (at, sample) in approved.samples { #expect(abs(made[at] - sample) < 0.00001, "sample \(at): \(made[at])") }
    }
}

/// Intent (the plan's goal and the design `TunerFinish`): the chime sounds only while the tuner listens, the speaker button silences it, and the tuner
/// takes nothing it hears while the chime sounds and 0.15 seconds after it.
@MainActor @Suite(.serialized) struct TunerFinishTests {
    /// Makes no sound; each chime lasts until the test ends it.
    final class Speaker: ChimeSpeaker {
        private(set) var played: [FinishChime] = []
        private var waiting: CheckedContinuation<Void, Never>?
        var isSounding: Bool { waiting != nil }
        func play(_ chime: FinishChime) async {
            played.append(chime)
            await withCheckedContinuation { waiting = $0 }
        }
        func stop() { end() }
        func end() {
            waiting?.resume()
            waiting = nil
        }
    }

    private let speaker = Speaker()

    private func makeTuner(_ tuning: Tuning = .guitarStandard) -> Tuner {
        let tuner = Tuner(tuning: tuning, referenceA: 432)
        tuner.chimeSpeaker = speaker
        tuner.markListeningForTests()
        return tuner
    }

    /// Lets the task that plays the chime, or the one that goes on after it, run.
    private func until(_ holds: () -> Bool) async {
        for _ in 0..<1_000 where !holds() { await Task.yield() }
        #expect(holds())
    }

    private func hear(_ tuner: Tuner, _ hertz: Double, at time: Double) {
        tuner.ingest(Heard(frequency: hertz, level: 0.02, fresh: 0.02, floor: 0.001, at: time))
    }

    @Test func aStringSoundsItsOwnNoteAndTheLastOneEveryString() async {
        let tuner = makeTuner()
        tuner.playFinish(ofString: 1, isLast: false)
        await until { speaker.isSounding }
        tuner.playFinish(ofString: 5, isLast: true)
        await until { speaker.played.count == 2 }
        #expect(speaker.played == [FinishChime(note: 45, a4: 432), FinishChime(note: 64, strings: [40, 45, 50, 55, 59, 64], a4: 432)])
    }

    /// The page's demos show a finish with the microphone closed.
    @Test func nothingSoundsUnlessTheTunerListens() async {
        let tuner = Tuner()
        tuner.chimeSpeaker = speaker
        tuner.playFinish(ofString: 0, isLast: false)
        for _ in 0..<50 { await Task.yield() }
        #expect(speaker.played.isEmpty)
        #expect(tuner.chime == .silent)
    }

    /// A page left in the same moment a string finishes.
    @Test func aChimeSilencedBeforeItStartsNeverSounds() async {
        let tuner = makeTuner()
        tuner.playFinish(ofString: 0, isLast: false)
        tuner.stop()
        for _ in 0..<50 { await Task.yield() }
        #expect(speaker.played.isEmpty)
    }

    @Test func theSpeakerButtonSilencesTheChimeAndIsRemembered() async throws {
        let kept = PracticeDefaults.current
        defer { PracticeDefaults.current = kept }
        PracticeDefaults.current = try #require(UserDefaults(suiteName: "finish-chime-\(UUID().uuidString)"))
        #expect(Tuner.restored().isSoundOn, "on until the person turns it off")
        let tuner = makeTuner()
        tuner.playFinish(ofString: 0, isLast: false)
        await until { speaker.isSounding }
        tuner.setSound(on: false)
        #expect(!speaker.isSounding, "a chime that sounds stops")
        tuner.playFinish(ofString: 1, isLast: false)
        for _ in 0..<50 { await Task.yield() }
        #expect(speaker.played.count == 1)
        #expect(!Tuner.restored().isSoundOn)
    }

    /// The low E finishes at 1 s; its chime ends at 1.6 s of what the microphone brought. Until 1.85 s (0.15 s, and the 0.1 s a phone may hand over late)
    /// a G, which could be the chime's, is not read.
    @Test func whatTheTunerHearsDuringTheChimeAndJustAfterItIsDropped() async {
        let tuner = makeTuner()
        hear(tuner, 80.9, at: 1)
        tuner.playFinish(ofString: 0, isLast: false)
        await until { speaker.isSounding }
        for i in 1...60 { hear(tuner, 192.4, at: 1 + Double(i) * 0.01) }
        speaker.end()
        await until { tuner.chime == .fading(until: 1.6 + 0.1 + 0.15) }
        for i in 1...24 { hear(tuner, 192.4, at: 1.6 + Double(i) * 0.01) }
        #expect(tuner.target?.string != 3)
        #expect(tuner.chime != .silent)
        for i in 26...60 { hear(tuner, 192.4, at: 1.6 + Double(i) * 0.01) }
        #expect(tuner.target?.string == 3)
    }

    /// Headphones pulled out mid-chime can keep the player from ever saying it is done.
    @Test func aPlayerThatNeverEndsDoesNotLeaveTheTunerDeaf() async {
        let tuner = makeTuner()
        tuner.playFinish(ofString: 0, isLast: false)
        await until { speaker.isSounding }
        for i in 1...200 { hear(tuner, 192.4, at: Double(i) * 0.01) }
        #expect(tuner.target?.string == 3)
        speaker.end()
    }

    /// The real player, into memory instead of the Mac's speaker: it lasts as long as its chime, and stops at once when told to.
    @Test func thePlayerReturnsOnceTheChimeIsHeardOrStopped() async {
        let player = DeviceChimeSpeaker { SilentAudioEngine() }
        let clock = ContinuousClock()
        let whole = await clock.measure { await player.play(FinishChime(note: 40, a4: 440)) }
        #expect(whole > .seconds(0.5))
        let engine = SilentAudioEngine()
        let stopped = DeviceChimeSpeaker { engine }
        var isOver = false
        let playing = Task {
            await stopped.play(FinishChime(note: 64, strings: [40, 45, 50, 55, 59, 64], a4: 440))
            isOver = true
        }
        while !engine.attachedNodes.contains(where: { ($0 as? AVAudioPlayerNode)?.isPlaying == true }) { await Task.yield() }
        #expect(!isOver)
        stopped.stop()
        #expect(!engine.isRunning, "silent by the time stop returns")
        await playing.value
    }
}
