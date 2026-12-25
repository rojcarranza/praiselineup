// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.

import AVFoundation
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-844 piece 3, the captain's "selecting what to tune ... is it electric, acoustic, ukulele"): the tuner is set to an instrument and one of its
/// fixed tunings, remembers the choice, starts from My part, measures against A4 from 430 to 450 Hz, names any note in Chromatic, and plays a string's note
/// with listening paused. Recorded notes (NSynth, CC BY 4.0, `Fixtures/Tuner/README.md`) go through the tuner window by window as the microphone tap hands them over.
@MainActor
final class TunerInstrumentTests: XCTestCase {
    private func defaults() throws -> UserDefaults { try XCTUnwrap(UserDefaults(suiteName: "TunerInstrumentTests-\(UUID().uuidString)")) }

    // MARK: The choice

    func testEachInstrumentOffersItsTuningsAndChromaticNone() {
        XCTAssertEqual(TunerKind.allCases.map(\.rawValue), ["acousticGuitar", "electricGuitar", "bass4", "bass5", "ukulele", "chromatic"])
        XCTAssertEqual(TunerKind.acousticGuitar.tunings.count, 7)
        XCTAssertEqual(TunerKind.electricGuitar.tunings, TunerKind.acousticGuitar.tunings, "acoustic and electric share their strings")
        XCTAssertEqual(TunerKind.bass4.tunings.map(\.name), ["Standard", "Drop D", "Half step down"])
        XCTAssertEqual(TunerKind.bass5.tunings.map(\.name), ["Standard"])
        XCTAssertEqual(TunerKind.ukulele.tunings.map(\.name), ["Standard (high G)", "Low G"])
        XCTAssertTrue(TunerKind.chromatic.tunings.isEmpty)
        XCTAssertNil(TunerKind.chromatic.headstock, "Chromatic has no headstock")
        XCTAssertEqual(TunerKind.acousticGuitar.headstock, .threePlusThree)
        XCTAssertEqual(TunerKind.electricGuitar.headstock, .sixInLine)
    }

    func testTheTunerStartsOnWhatMyPartPlays() {
        XCTAssertEqual(TunerKind.starting(for: .guitar), .acousticGuitar)
        XCTAssertEqual(TunerKind.starting(for: .bass), .bass4)
        XCTAssertEqual(TunerKind.starting(for: .ukulele), .ukulele)
        XCTAssertEqual(TunerKind.starting(for: .vocals), .acousticGuitar, "a part with no string instrument starts on the common one")
    }

    func testTheChoiceIsKeptAndAFallbackKeepsAnUnknownTuningOut() throws {
        let defaults = try defaults()
        XCTAssertNil(TunerChoice.stored(in: defaults), "nothing chosen yet: My part decides")
        TunerChoice(kind: .bass4, tuning: Tuning.named("bass4.dropD")!).store(in: defaults)
        XCTAssertEqual(TunerChoice.stored(in: defaults), TunerChoice(kind: .bass4, tuning: Tuning.named("bass4.dropD")!))
        defaults.set("ukulele.lowG", forKey: "tunerTuning")
        XCTAssertEqual(TunerChoice.stored(in: defaults)?.tuning.id, "bass4.standard", "a kept tuning of another instrument falls back to the standard one")
        TunerChoice.forget(in: defaults)
        XCTAssertNil(TunerChoice.stored(in: defaults))
    }

    func testPickingAnInstrumentChangesWhatTheTunerMeasuresAgainst() {
        let tuner = Tuner()
        tuner.use(.ukulele, tuning: Tuning.named("ukulele.lowG"))
        XCTAssertEqual(tuner.kind, .ukulele)
        XCTAssertEqual(tuner.tuning.id, "ukulele.lowG")
        tuner.use(.electricGuitar)
        XCTAssertEqual(tuner.tuning, .guitarStandard, "an instrument's own standard tuning unless one is named")
        XCTAssertEqual(tuner.kind.headstock, .sixInLine)
    }

    func testHeadstocksPutEveryStringOnItsOwnPeg() {
        for kind in TunerKind.allCases {
            guard let layout = kind.headstock else { continue }
            let pegs = (0..<kind.standardTuning.stringCount).map { layout.peg(ofString: $0) }
            XCTAssertEqual(Set(pegs.map { "\($0.left)-\($0.row)" }).count, pegs.count, "\(kind): two strings share a peg")
            XCTAssertTrue(pegs.allSatisfy { $0.row >= 0 && $0.row < layout.rows }, "\(kind)")
        }
        // The 3+3 guitar keeps the layout the tuner always drew: low E at the bottom left, high E at the bottom right.
        XCTAssertEqual(HeadstockLayout.threePlusThree.peg(ofString: 0).left, true)
        XCTAssertEqual(HeadstockLayout.threePlusThree.peg(ofString: 0).row, 2)
        XCTAssertEqual(HeadstockLayout.threePlusThree.peg(ofString: 5).left, false)
        XCTAssertEqual(HeadstockLayout.threePlusThree.peg(ofString: 5).row, 2)
    }

    func testTwoStringsOfOneNameAreToldApartByLowAndHigh() {
        XCTAssertEqual(Tuning.guitarStandard.pegName(ofString: 0), "low E")
        XCTAssertEqual(Tuning.guitarStandard.pegName(ofString: 5), "high E")
        XCTAssertEqual(Tuning.guitarStandard.pegName(ofString: 1), "A")
        XCTAssertEqual(Tuning.named("guitar.dropD")!.pegName(ofString: 0), "low D", "Drop D has two Ds")
        XCTAssertEqual(Tuning.named("guitar.dadgad")!.pegName(ofString: 0), "D2", "three Ds are told apart by octave")
        XCTAssertEqual(Tuning.named("guitar.dadgad")!.pegName(ofString: 2), "D3")
    }

    // MARK: Chromatic

    func testChromaticNamesAnyNoteAndItsCentsFromThatNote() {
        let reading = StringReading(frequency: 261.63 * pow(2, 20.0 / 1_200), tuning: .chromatic)
        XCTAssertEqual(reading.name, "C")
        XCTAssertEqual(reading.octave, 4)
        XCTAssertEqual(reading.cents, 20, accuracy: 0.1)
        XCTAssertEqual(reading.centsText, "20 cents sharp")
        XCTAssertEqual(StringReading(frequency: 466.16, tuning: .chromatic).name, "B♭")
        XCTAssertEqual(StringReading(frequency: 432, tuning: .chromatic, a4: 432).cents, 0, accuracy: 0.01, "A4 moves Chromatic's notes too")
    }

    func testChromaticFollowsARecordedNoteInAuto() throws {
        let note = try XCTUnwrap(TunerFixtureTests.notes.first { $0.name == "guitar_acoustic_030-045-100" })
        let run = TunerFixtureTests.play(TunerFixtureTests.heard(note.samples, peak: nil), tuning: .chromatic)
        let target = try XCTUnwrap(run.tuner.target)
        XCTAssertEqual(target.name, "A")
        XCTAssertEqual(target.octave, 2)
        XCTAssertEqual(target.cents, 0, accuracy: 15)
    }

    // MARK: Reference pitch

    func testAStringTunedToA432ReadsInTuneAtA432AndSharpAtA440() throws {
        let note = try XCTUnwrap(TunerFixtureTests.notes.first { $0.name == "guitar_acoustic_030-045-100" })
        let flat = TunerFixtureTests.detuned(note.samples, cents: -31.77)
        let at432 = try XCTUnwrap(TunerFixtureTests.play(TunerFixtureTests.heard(flat, peak: nil), a4: 432).tuner.target)
        let at440 = try XCTUnwrap(TunerFixtureTests.play(TunerFixtureTests.heard(flat, peak: nil), a4: 440).tuner.target)
        XCTAssertEqual(at432.cents, 0, accuracy: 6, "the A the guitar was tuned to is in tune at 432")
        XCTAssertEqual(at440.cents, -31.77, accuracy: 6, "and 32 cents flat at 440")
    }

    func testTheTunerKeepsA4InsideItsRangeAndOnTheDevice() throws {
        let tuner = Tuner()
        tuner.setReferenceA(425)
        XCTAssertEqual(tuner.referenceA, 430)
        tuner.setReferenceA(460)
        XCTAssertEqual(tuner.referenceA, 450)
        // The person's A4 is what the next launch starts on (`Tuner.restored()` reads the device's setting).
        defer { TunerReference.forget() }
        tuner.setReferenceA(432)
        XCTAssertEqual(Tuner.restored().referenceA, 432)
    }

    // MARK: Each tuning, from recordings

    /// The recording of each pitch used for it: acoustic guitar samples for the guitar's pitches and the ukulele (a plucked string of the same pitch,
    /// as no public ukulele recording of single open strings was found), electric bass samples for the bass.
    /// How far each recording sits from the pitch in its file name, in cents, read from its spectrum (a 32,768-sample Hann window, the peak
    /// between two bins found by interpolation) apart from the tuner. The sample library's notes are not tuned to A = 440 Hz.
    static let recordedOffsets: [Bool: [Int: Double]] = [
        false: [
            38: 4, 39: 0, 40: 6, 43: -12, 44: -11, 45: -10, 48: -10, 49: 5, 50: 5, 53: -12, 54: 2, 55: -1, 57: -5, 58: 1, 59: 9, 60: -4, 62: -3, 63: 4, 64: -2,
            67: 0, 69: 11,
        ],
        true: [23: 4, 26: 7, 27: 6, 28: 7, 32: 1, 33: 3, 37: 0, 38: 1, 42: -5, 43: 1],
    ]
    static func recorded(midi: Int, bass: Bool) -> [Float]? {
        let folder = TunerFixtureTests.folder
        let candidates = [folder, folder.appendingPathComponent("Tunings")].flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter {
                $0.hasSuffix(".wav") && $0.hasPrefix(bass ? "bass_electronic" : "guitar_acoustic") && Int($0.dropLast(4).split(separator: "-")[1]) == midi
            }
            .map { dir.appendingPathComponent($0) }
        }
        // Instrument 030's notes at 59 and 64 sit an octave off their labels, and are not in the folder.
        return candidates.sorted { $0.lastPathComponent < $1.lastPathComponent }.first.map { TunerFixtureTests.load($0) }
    }

    func testEachStringOfEachTuningReadsItselfInAutoFromARecording() throws {
        try SlowTests.tuner.skipUnlessAsked()
        var heardCount = 0
        for tuning in Tuning.catalog {
            for (index, midi) in tuning.notes.enumerated() {
                let samples = try XCTUnwrap(
                    Self.recorded(midi: midi, bass: tuning.instrument == .bass4 || tuning.instrument == .bass5),
                    "\(tuning.id) string \(index): no recording of pitch \(midi)")
                let run = TunerFixtureTests.play(TunerFixtureTests.heard(samples, peak: nil), tuning: tuning)
                let target = try XCTUnwrap(run.tuner.target, "\(tuning.id) string \(index)")
                XCTAssertEqual(target.string, index, "\(tuning.id) string \(index): " + TunerFixtureTests.strip(run.frames))
                // What the screen showed while the note rang, not its last number: a plucked string glides a few cents as it dies away.
                let shown = run.frames.filter { $0.ringing && $0.string == index }.compactMap(\.cents).sorted()
                let median = try XCTUnwrap(shown.isEmpty ? nil : shown[shown.count / 2], "\(tuning.id) string \(index) was never shown")
                let bass = tuning.instrument == .bass4 || tuning.instrument == .bass5
                let offset = try XCTUnwrap(Self.recordedOffsets[bass]?[midi], "\(tuning.id) string \(index): no measured pitch for \(midi)")
                XCTAssertEqual(median, offset, accuracy: 6, "\(tuning.id) string \(index): the recording sits \(offset) cents from its pitch")
                heardCount += 1
            }
        }
        XCTAssertEqual(heardCount, Tuning.catalog.reduce(0) { $0 + $1.stringCount })
    }

    /// Intent (PLS-844 piece 3, a reviewer's finding): the demo reading sits on the chosen tuning's second string, so the name above the meter is the string
    /// that lights: A1 on a bass, C4 on a ukulele, A2 on a guitar, and Chromatic names the A2 of a guitar's A string.
    func testTheDemoReadingIsOnTheSecondStringOfTheChosenTuning() throws {
        func demo(_ id: String) throws -> StringReading {
            try XCTUnwrap(Tuner.demo(state: "demo", tuning: try XCTUnwrap(Tuning.catalog.first { $0.id == id })), id).target
        }
        let bass = try demo("bass4.standard")
        let ukulele = try demo("ukulele.standard")
        let guitar = try demo("guitar.standard")
        XCTAssertEqual(["\(bass.name)\(bass.octave)", "\(ukulele.name)\(ukulele.octave)", "\(guitar.name)\(guitar.octave)"], ["A1", "C4", "A2"])
        XCTAssertEqual([bass.string, ukulele.string, guitar.string], [1, 1, 1])
        let chromatic = try XCTUnwrap(Tuner.demo(state: "demo", tuning: .chromatic)).target
        XCTAssertEqual("\(chromatic.name)\(chromatic.octave)", "A2")
        XCTAssertNil(Tuner.demo(state: nil, tuning: .guitarStandard), "no demo without the launch state")
    }

    // MARK: Hear the note

    func testPlayingANotePausesListeningAndTheTunerDoesNotReadItsOwnTone() async throws {
        let tuner = Tuner()
        tuner.markListeningForTests()
        var played: [Double] = []
        let release = AsyncStream<Void>.makeStream()
        tuner.tonePlayer = { frequency in
            played.append(frequency)
            for await _ in release.stream { break }
        }
        tuner.playNote(ofString: 1)
        XCTAssertEqual(tuner.playingString, 1)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(played, [110], "the A string of a standard guitar at A = 440")
        let t0 = Date()
        for i in 0..<8 { tuner.ingest(PitchReading(frequency: 110), at: t0.addingTimeInterval(Double(i) * 0.05)) }
        XCTAssertNil(tuner.target, "its own tone is not read")
        release.continuation.yield()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertNil(tuner.playingString, "the note ended: listening is back")
        for i in 0..<8 { tuner.ingest(PitchReading(frequency: 110), at: t0.addingTimeInterval(1 + Double(i) * 0.05)) }
        XCTAssertNotNil(tuner.target)
    }

    func testTappingTheSameStringAgainStopsTheNoteAndLeavingTheTunerStopsIt() async throws {
        let tuner = Tuner()
        tuner.markListeningForTests()
        tuner.tonePlayer = { _ in try? await Task.sleep(for: .seconds(30)) }
        tuner.playNote(ofString: 0)
        tuner.playNote(ofString: 0)
        XCTAssertNil(tuner.playingString)
        tuner.playNote(ofString: 2)
        tuner.stop()
        XCTAssertNil(tuner.playingString, "leaving the page stops the note")
    }

    /// Intent (gate review, retune-during-note): choosing Auto or tapping a string while a note sounds in the strum check ends the note before the microphone reopens.
    func testClosingTheStrumCheckEndsANoteThatIsSounding() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        tuner.openStrum()
        tuner.tonePlayer = { _ in try? await Task.sleep(for: .seconds(30)) }
        tuner.playNote(ofString: 0)
        XCTAssertEqual(tuner.playingString, 0)
        tuner.closeStrum()
        XCTAssertNil(tuner.playingString)
        tuner.stop()
    }

    func testTheNoteIsAtTheStringsPitchAndFadesToSilence() {
        let samples = ReferenceTone.samples(frequency: 110, sampleRate: 44_100)
        XCTAssertEqual(samples.count, Int(ReferenceTone.seconds * 44_100))
        XCTAssertEqual(samples.last ?? 1, 0, accuracy: 0.001)
        let reading = PitchDetector(sampleRate: 44_100, range: 60...1_300).frequency(in: Array(samples[4_410..<(4_410 + 4_096)]))
        XCTAssertEqual(try XCTUnwrap(reading), 110, accuracy: 0.5)
        XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 2, 1, "never past full scale")
    }

    // MARK: Chromatic hold, a call during a note, the strum's second partial

    func testChromaticStartsItsInTuneHoldAgainForEachNote() {
        let tuner = Tuner(tuning: .chromatic)
        tuner.markListeningForTests()
        for i in 0..<80 { tuner.ingest(Heard(frequency: 220, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.midi, 57)
        XCTAssertTrue(tuner.isInTune, "an A held in tune for 0.8 s")
        // The E above it, plucked: the first window that names it.
        var firstOfTheNextNote: Bool?
        for i in 80..<100 {
            tuner.ingest(Heard(frequency: 329.63, level: 0.02, fresh: i == 80 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01))
            if tuner.target?.midi == 64, firstOfTheNextNote == nil { firstOfTheNextNote = tuner.isInTune }
        }
        XCTAssertEqual(firstOfTheNextNote, false, "the next note is not in tune the moment it is named: its half second starts then")
    }

    func testACallDuringTheNoteEndsTheNoteAndTheTunerListensAgainWhenIOSGivesTheAudioBack() async throws {
        let tuner = Tuner()
        tuner.markListeningForTests()
        // An open tap, so the note takes the session and closes the microphone as it does on the device.
        let engine = AVAudioEngine()
        let node = AVAudioMixerNode()
        engine.attach(node)
        try tuner.listen(to: node, format: try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)))
        tuner.tonePlayer = { _ in try? await Task.sleep(for: .seconds(30)) }
        tuner.playNote(ofString: 0)
        XCTAssertEqual(tuner.playingString, 0)
        PlaybackSession.shared.interruptionBegan()
        XCTAssertNil(tuner.playingString, "the note ended with the call")
        XCTAssertEqual(tuner.phase, .suspended, "the tuner waits for iOS to give the audio back, as for any call")
        PlaybackSession.shared.interruptionEnded(shouldResume: true)
        XCTAssertEqual(tuner.phase, .asking, "the tuner heard the audio come back, so it listens again")
        tuner.stop()
        XCTAssertEqual(tuner.phase, .off)
    }
}
