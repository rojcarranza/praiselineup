// Recorded notes (NSynth, CC BY 4.0, `PraiseLineupTests/Fixtures/Tuner`) played through the real tuner into the tuner's round (`TuningRound`), as
// the Tools page joins them: a picked string finishes and rings on, then the next one, the same one or a loud room sounds over it.
//
// Intent (the goal of the owner's ask "i know when to move to other string to tune"): after a finish the tuner goes to the next string only when
// that is heard, "except that a new pluck at the next string's own pitch counts as the next string even at one of those multiples; tests cover
// Drop D, DADGAD, Open D, Open G and bass Drop D".

import AVFoundation
import Testing

@testable import Domain
@testable import PracticeAudio

@MainActor @Suite(.serialized) struct TuningRoundRecordingTests {
    private static let rate = 48_000.0
    /// The app's tap brings about a tenth of a second at a time.
    private static let burst = 4_800

    /// A recorded note and its own pitch, in cents above MIDI note 0: the middle of what the tuner reads over its first four seconds.
    struct Note: Sendable {
        var file: String
        var cents: Double
    }

    struct Step: Sendable, CustomTestStringConvertible {
        var tuning: String
        var string: Int
        var finished: Note
        var next: Note
        var testDescription: String { "\(tuning) from string \(string)" }
    }

    // The low D is a low E tuned down: the one recorded low D glides for its whole length and never holds in tune.
    private nonisolated static let lowE = Note(file: "guitar_acoustic_010-040-050", cents: 4_005.9)
    private nonisolated static let a = Note(file: "guitar_acoustic_014-045-025", cents: 4_491)

    /// The step of each tuning whose next string is 1.5 times the finished one, and one in standard tuning, where it is not.
    nonisolated static let steps = [
        Step(tuning: "guitar.dropD", string: 0, finished: lowE, next: a),
        Step(tuning: "guitar.dadgad", string: 0, finished: lowE, next: a),
        Step(tuning: "guitar.openD", string: 0, finished: lowE, next: a),
        Step(
            tuning: "guitar.openG", string: 1, finished: Note(file: "Tunings/guitar_acoustic_014-043-075", cents: 4_291.3),
            next: Note(file: "guitar_acoustic_010-050-050", cents: 5_005)),
        Step(
            tuning: "bass4.dropD", string: 0, finished: Note(file: "Tunings/bass_electronic_018-026-075", cents: 2_601.2),
            next: Note(file: "Tunings/bass_electronic_018-033-075", cents: 3_300.8)),
        Step(tuning: "guitar.standard", string: 0, finished: lowE, next: a),
    ]

    @Test(arguments: steps) func theTunerGoesToTheNextStringWhenItIsPluckedAndNotForTheFinishedOnesRing(step: Step) throws {
        let notes = try Self.tuning(step.tuning).notes
        // The next string starts 30 cents flat: it is not tuned yet. It is plucked 1.5 seconds after the finish, and again 1.5 seconds later when the
        // first was not taken.
        let next = try Self.samples(step.next, at: Double(100 * notes[step.string + 1]) - 30)
        let heard = try Self.play(step, over: [(1.5, next), (3, next)], for: 5)
        let held = try #require(heard.holds.first, "the next string is held")
        #expect(held.string == step.string + 1)
        #expect(held.after > 1.5, "not on the finished string's ring")
        #expect(heard.round.done == [step.string])
    }

    /// The approved design: "a finished string played again" shows it is in tune, and a string that only rings on never does.
    @Test(arguments: steps) func theFinishedStringRingingOnStaysOnTheCallUntilItIsPluckedAgain(step: Step) throws {
        let notes = try Self.tuning(step.tuning).notes
        let again = try Self.samples(step.finished, at: Double(100 * notes[step.string]))
        let heard = try Self.play(step, over: [(2, again)], stopsTheRing: true, for: 3)
        #expect(heard.holds.isEmpty)
        let phases = heard.phases.filter { $0.after > 1.05 }
        #expect(phases.filter { $0.after <= 2 }.allSatisfy { $0.phase == .calling(step.string + 1) }, "\(phases)")
        #expect(phases.contains { $0.after > 2 && $0.phase == .again(step.string) }, "\(phases)")
    }

    /// A room over the low D makes the tuner read it at 1.5 times its pitch, the A's own: no new pluck, so no A. These are the parts of the recording
    /// that do so.
    @Test(arguments: [10.0, 44, 48]) func aRoomThatMakesTheLowDReadAsTheADoesNotHoldTheA(second: Double) throws {
        let room = try Self.samples(Note(file: "Rooms/demand-ohallway-first60s", cents: 0), at: 0, loudness: 0.03)
        let step = Step(tuning: "guitar.dropD", string: 0, finished: Note(file: "guitar_acoustic_015-040-075", cents: 4_000), next: Self.a)
        #expect(try Self.play(step, over: [(0.4, Array(room[Int(second * Self.rate)...]))], for: 4).holds.isEmpty)
    }

    private struct Played {
        var round: TuningRound
        /// Seconds after the finish.
        var holds: [(after: Double, string: Int)] = []
        var phases: [(after: Double, phase: TuningRound.Phase)] = []
    }

    private static func tuning(_ id: String) throws -> Tuning { try #require(Tuning.catalog.first { $0.id == id }) }

    /// Picks the step's string and plays its recording; from each time after the finish on, the sound beside it over that, one at a time;
    /// `stopsTheRing` when it is the same string, which its new pluck stops. It ends at the first hold after the finish, or `seconds` after the finish.
    private static func play(_ step: Step, over sounds: [(after: Double, samples: [Float])], stopsTheRing: Bool = false, for seconds: Double) throws -> Played {
        let tuning = try tuning(step.tuning)
        let finished = try samples(step.finished, at: Double(100 * tuning.notes[step.string]))
        let tuner = Tuner(tuning: tuning)
        tuner.markListeningForTests()
        let listener = WindowListener(sampleRate: rate, tuning: tuning, a4: TunerReference.standard)
        var played = Played(round: TuningRound(notes: tuning.notes))
        var ear = TunerEar()
        var time = 0.0
        var finishedAt: Double?
        var shown = false
        func send(_ event: TuningRound.Event) {
            for effect in played.round.handle(event) {
                switch effect {
                case .listenToAll: tuner.useAuto()
                case .hold(let string):
                    tuner.lock(to: string)
                    if let finishedAt { played.holds.append((time - finishedAt, string)) }
                case .finished: finishedAt = finishedAt ?? time
                }
            }
        }
        send(.pick(step.string))
        while time < (finishedAt.map { $0 + seconds } ?? 4), played.holds.isEmpty {
            var chunk = slice(finished, from: time - 0.5)
            if let finishedAt {
                if !shown, time >= finishedAt + 1 {
                    shown = true
                    send(.finishShown)
                }
                if let sound = sounds.last(where: { time >= finishedAt + $0.after }) {
                    if stopsTheRing { chunk = Array(repeating: 0, count: burst) }
                    for (i, sample) in slice(sound.samples, from: time - finishedAt - sound.after).enumerated() { chunk[i] += sample }
                }
            }
            chunk.withUnsafeBufferPointer { listener.append($0.baseAddress!, count: chunk.count) }
            while let heard = listener.next() { tuner.ingest(heard) }
            time += Double(burst) / rate
            if let reading = ear.reading(of: tuner) { send(.heard(reading)) }
            if let finishedAt { played.phases.append((time - finishedAt, played.round.phase)) }
        }
        _ = try #require(finishedAt, "the string finishes")
        return played
    }

    /// One burst of `samples` from `seconds` on, silent outside them.
    private static func slice(_ samples: [Float], from seconds: Double) -> [Float] {
        let start = Int((seconds * rate).rounded())
        return (start..<(start + burst)).map { samples.indices.contains($0) ? samples[$0] : 0 }
    }

    /// The recording at the app's rate, moved to `cents` and to `loudness`: by default the level the tuner's own fixture tests call quiet (-30 dBFS).
    private static func samples(_ note: Note, at cents: Double, loudness: Float = 0.0316) throws -> [Float] {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../PraiseLineupTests/Fixtures/Tuner").standardizedFileURL
        let file = try AVAudioFile(forReading: folder.appending(path: note.file + ".wav"))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let read = Array(UnsafeBufferPointer(start: try #require(buffer.floatChannelData)[0], count: Int(buffer.frameLength)))
        let step = file.processingFormat.sampleRate / rate * pow(2, (cents - note.cents) / 1_200)
        let moved = (0..<Int(Double(read.count - 2) / step)).map { i in
            let at = Double(i) * step
            let share = Float(at - at.rounded(.down))
            return read[Int(at)] * (1 - share) + read[Int(at) + 1] * share
        }
        let loudest = stride(from: 0, to: moved.count - 2_048, by: 512).map { WindowAccumulator.rms(moved[$0..<($0 + 2_048)]) }.max() ?? 1
        return moved.map { $0 * loudness / loudest }
    }
}
