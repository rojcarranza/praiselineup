// Recorded notes (NSynth, CC BY 4.0, `PraiseLineupTests/Fixtures/Tuner`) with the tuner's own chime mixed in as a microphone beside the speaker hears it,
// played through the real tuner and the tuner's round (`TuningRound`) as the Tools page joins them.
//
// Intent (the plan's goal): the chime plays "once per string until it is heard out of tune again", and "with the microphone left open the app took the
// chime for another string in 9 of 15 recorded cases, with the skip in 0. ... Test with the recorded notes and the chime mixed in."

import Foundation
import Testing

@testable import Domain
@testable import PracticeAudio

@MainActor @Suite(.serialized) struct FinishChimeRecordingTests {
    private typealias Recordings = TuningRoundRecordingTests

    /// One recording for each string of a guitar that lasts long enough to finish, with its own pitch: the middle of what the tuner reads over it.
    private nonisolated static let strings = [
        Recordings.Note(file: "guitar_acoustic_010-040-050", cents: 4_005.9), Recordings.Note(file: "guitar_acoustic_014-045-025", cents: 4_491.3),
        Recordings.Note(file: "guitar_acoustic_010-050-050", cents: 5_005), Recordings.Note(file: "guitar_acoustic_010-055-075", cents: 5_499),
        Recordings.Note(file: "guitar_acoustic_010-059-127", cents: 5_909.1), Recordings.Note(file: "guitar_acoustic_014-064-025", cents: 6_398),
    ]

    struct Case: Sendable, CustomTestStringConvertible {
        var string: Int
        /// The chime's loudness over the string's, in decibels.
        var chime: Double
        var isPicked: Bool
        var testDescription: String { "string \(string), the chime \(chime) dB over it, \(isPicked ? "picked" : "Auto")" }
    }

    nonisolated static let cases = (0..<5).flatMap { string in
        [0.0, 10, 20].flatMap { chime in [true, false].map { Case(string: string, chime: chime, isPicked: $0) } }
    }

    /// The next string, 40 cents flat, is plucked 0.25, 0.7 or 1.2 seconds after the finish. Until then only the finished string may be named; once it is
    /// played the tuner reads it, and reads it flat.
    @Test(arguments: cases) func theChimeIsNeverTakenForAString(of play: Case) async throws {
        for pluck in [0.25, 0.7, 1.2] {
            let bench = Bench(chimeLoudness: play.chime)
            if play.isPicked { bench.send(.pick(play.string)) }
            let first = try Self.sound(play.string)
            await bench.hear(for: 4) {
                $0 < 0.5 ? nil : (first, $0 - 0.5)
            } until: {
                bench.finishedAt != nil
            }
            let finish = try #require(bench.finishedAt, "the string finishes")
            let next = try Self.sound(play.string + 1, cents: -40)
            bench.readings = []
            await bench.hear(for: 2.2) { $0 < finish + pluck ? (first, $0 - 0.5) : (next, $0 - finish - pluck) }
            let before = bench.readings.filter { $0.at < finish + pluck }
            #expect(before.allSatisfy { $0.string == play.string }, "\(before.filter { $0.string != play.string })")
            let after = bench.readings.filter { $0.at > finish + pluck + 1 }
            #expect(!after.isEmpty)
            #expect(after.allSatisfy { $0.string == play.string + 1 && abs($0.cents + 40) < 12 }, "plucked after \(pluck) s: \(after)")
            #expect(bench.speaker.played.map(\.note) == [bench.tuner.tuning.notes[play.string]], "one chime")
            #expect(bench.round.done == [play.string])
        }
    }

    /// Six strings, each let ring until the next: six chimes, the last with every string's note.
    @Test func aRoundOfSixStringsSoundsOnceForEach() async throws {
        let bench = Bench(chimeLoudness: 10)
        bench.send(.pick(0))
        for string in 0..<6 {
            let sound = try Self.sound(string)
            let start = bench.time
            await bench.hear(for: 3.5) { (sound, $0 - start) }
        }
        let notes = [40, 45, 50, 55, 59, 64]
        #expect(bench.speaker.played == notes.map { FinishChime(note: $0, strings: $0 == 64 ? notes : nil, a4: 440) })
        #expect(bench.round.phase == .allDone(last: 5))
    }

    /// In tune, plucked again in tune, then turned 30 cents sharp and back.
    @Test func aStringSoundsAgainOnlyAfterItWasOutOfTune() async throws {
        let bench = Bench(chimeLoudness: 10)
        bench.send(.pick(1))
        var chimes: [Int] = []
        for cents in [0.0, 0, 30, 0] {
            // The A is tapped again each time, or the round would go on to the D.
            bench.send(.pick(1))
            let sound = try Self.sound(1, cents: cents)
            let start = bench.time
            await bench.hear(for: 3) { (sound, $0 - start) }
            chimes.append(bench.speaker.played.count)
        }
        #expect(chimes == [1, 1, 1, 2])
    }

    private static func sound(_ string: Int, cents: Double = 0) throws -> [Float] {
        try Recordings.samples(strings[string], at: Double(100 * Tuning.guitarStandard.notes[string]) + cents)
    }

    /// The tuner and its round in front of a microphone, on a clock of samples: what the speaker plays reaches the microphone too.
    @MainActor private final class Bench {
        final class Speaker: ChimeSpeaker {
            private(set) var played: [FinishChime] = []
            private var waiting: CheckedContinuation<Void, Never>?
            var isSounding: Bool { waiting != nil }
            func play(_ chime: FinishChime) async {
                played.append(chime)
                await withCheckedContinuation { waiting = $0 }
            }
            func stop() {
                waiting?.resume()
                waiting = nil
            }
        }

        let tuner = Tuner(tuning: .guitarStandard)
        let speaker = Speaker()
        private(set) var round = TuningRound(notes: Tuning.guitarStandard.notes)
        private(set) var time = 0.0
        private(set) var finishedAt: Double?
        /// What the tuner named after each burst.
        var readings: [(at: Double, string: Int, cents: Double)] = []
        private var ear = TunerEar()
        private var shownUntil: Double?
        private var chime: (samples: [Float], from: Double)?
        private let chimeLoudness: Float
        private let listener = WindowListener(sampleRate: Recordings.rate, tuning: .guitarStandard, a4: TunerReference.standard)

        init(chimeLoudness: Double) {
            self.chimeLoudness = 0.0316 * Float(pow(10, chimeLoudness / 20))
            tuner.chimeSpeaker = speaker
            tuner.markListeningForTests()
        }

        func send(_ event: TuningRound.Event) {
            for effect in round.handle(event) {
                switch effect {
                case .listenToAll: tuner.useAuto()
                case .hold(let string): tuner.lock(to: string)
                case .finished(let string, let next):
                    finishedAt = time
                    shownUntil = time + 1
                    tuner.playFinish(ofString: string, isLast: next == nil)
                }
            }
        }

        /// Plays `string` (its samples and how far into them, by the clock) and the chime over it into the tuner.
        func hear(for seconds: Double, _ string: (Double) -> ([Float], Double)?, until isOver: () -> Bool = { false }) async {
            let end = time + seconds
            while time < end, !isOver() {
                await playChime()
                var burst = string(time).map { Recordings.slice($0.0, from: $0.1) } ?? Array(repeating: 0, count: Recordings.burst)
                if let chime { for (i, sample) in Recordings.slice(chime.samples, from: time - chime.from).enumerated() { burst[i] += sample } }
                burst.withUnsafeBufferPointer { listener.append($0.baseAddress!, count: burst.count) }
                while let heard = listener.next() { tuner.ingest(heard) }
                time += Double(Recordings.burst) / Recordings.rate
                if let shownUntil, time >= shownUntil {
                    self.shownUntil = nil
                    send(.finishShown)
                }
                if tuner.chime == .silent, let target = tuner.target { readings.append((time, target.string, target.cents)) }
                send(ear.reading(of: tuner).map { .heard($0) } ?? .quiet)
            }
        }

        /// Starts what the tuner has just asked for, and ends what has sounded to its end.
        private func playChime() async {
            if case .sounding = tuner.chime, chime == nil {
                while !speaker.isSounding { await Task.yield() }
                let samples = speaker.played.last!.samples()
                let loudest = stride(from: 0, to: samples.count - 2_048, by: 512).map { WindowAccumulator.rms(samples[$0..<($0 + 2_048)]) }.max() ?? 1
                chime = (samples.map { $0 * chimeLoudness / loudest }, time)
            }
            if let playing = chime, time - playing.from >= Double(playing.samples.count) / Recordings.rate {
                chime = nil
                speaker.stop()
                for _ in 0..<1_000 { if case .sounding = tuner.chime { await Task.yield() } }
            }
        }
    }
}
