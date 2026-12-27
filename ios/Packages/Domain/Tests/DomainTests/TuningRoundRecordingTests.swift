// Recorded notes (NSynth, CC BY 4.0, `PraiseLineupTests/Fixtures/Tuner`) played through the real tuner into the tuner's round (`TuningRound`), as
// the Tools page joins them: a picked string finishes and rings on, then the next one is plucked over it.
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
        let tuning = try #require(Tuning.catalog.first { $0.id == step.tuning })
        let finished = try Self.samples(step.finished, at: Double(100 * tuning.notes[step.string]))
        // The next string starts 30 cents flat: it is not tuned yet.
        let next = try Self.samples(step.next, at: Double(100 * tuning.notes[step.string + 1]) - 30)
        let tuner = Tuner(tuning: tuning)
        tuner.markListeningForTests()
        let listener = WindowListener(sampleRate: Self.rate, tuning: tuning, a4: TunerReference.standard)
        var round = TuningRound(notes: tuning.notes)
        var ear = TunerEar()
        var time = 0.0
        var finishedAt: Double?
        var heldAt: Double?
        var shown = false
        func send(_ event: TuningRound.Event) {
            for effect in round.handle(event) {
                switch effect {
                case .listenToAll: tuner.useAuto()
                case .hold(let string):
                    tuner.lock(to: string)
                    if finishedAt != nil, heldAt == nil {
                        heldAt = time
                        #expect(string == step.string + 1)
                    }
                case .finished(let string, let called):
                    if finishedAt == nil { finishedAt = time }
                    #expect(string == step.string && called == step.string + 1)
                }
            }
        }
        send(.pick(step.string))
        var plucks: [Double] = []
        while time < 9, heldAt == nil {
            // The next string is plucked 1.5 seconds after the finish, and again 1.5 seconds later when the first was not taken.
            if let finishedAt, time >= finishedAt + 1.5 * Double(plucks.count + 1), plucks.count < 2 { plucks.append(time) }
            if let finishedAt, !shown, time >= finishedAt + 1 {
                shown = true
                send(.finishShown)
            }
            var chunk = Self.slice(finished, from: time - 0.5)
            if let pluck = plucks.last { for (i, sample) in Self.slice(next, from: time - pluck).enumerated() { chunk[i] += sample } }
            chunk.withUnsafeBufferPointer { listener.append($0.baseAddress!, count: chunk.count) }
            while let heard = listener.next() { tuner.ingest(heard) }
            time += Double(Self.burst) / Self.rate
            if let reading = ear.reading(of: tuner) { send(.heard(reading)) }
        }
        let done = try #require(finishedAt, "the string finishes")
        #expect(round.done == [step.string])
        let pluck = try #require(plucks.first, "held at \(heldAt ?? -1), \((heldAt ?? 0) - done) s after the finish, on the finished string's ring")
        let held = try #require(heldAt, "the next string was plucked at \(plucks) and never held")
        #expect(held > pluck)
    }

    /// One burst of `samples` from `seconds` on, silent outside them.
    private static func slice(_ samples: [Float], from seconds: Double) -> [Float] {
        let start = Int((seconds * rate).rounded())
        return (start..<(start + burst)).map { samples.indices.contains($0) ? samples[$0] : 0 }
    }

    /// The recording at the app's rate, moved to `cents` and to the level the tuner's own fixture tests call quiet (-30 dBFS).
    private static func samples(_ note: Note, at cents: Double) throws -> [Float] {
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
        return moved.map { $0 * 0.0316 / loudest }
    }
}
