import AVFoundation
import XCTest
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
        tuner.setReferenceA(440)
        XCTAssertEqual(TunerReference.stored(), 440)
    }

    // MARK: Each tuning, from recordings

    /// The recording of each pitch used for it: acoustic guitar samples for the guitar's pitches and the ukulele (a plucked string of the same pitch,
    /// as no public ukulele recording of single open strings was found), electric bass samples for the bass.
    static func recorded(midi: Int, bass: Bool) -> [Float]? {
        let folder = TunerFixtureTests.folder
        let candidates = [folder, folder.appendingPathComponent("Tunings")].flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".wav") && $0.hasPrefix(bass ? "bass_electronic" : "guitar_acoustic") && Int($0.dropLast(4).split(separator: "-")[1]) == midi }
                .map { dir.appendingPathComponent($0) }
        }
        // Instrument 030's notes at 59 and 64 sit an octave off their labels, and are not in the folder.
        return candidates.sorted { $0.lastPathComponent < $1.lastPathComponent }.first.map { TunerFixtureTests.load($0) }
    }

    func testEachStringOfEachTuningReadsItselfInAutoFromARecording() throws {
        var heardCount = 0
        for tuning in Tuning.catalog {
            for (index, midi) in tuning.notes.enumerated() {
                let samples = try XCTUnwrap(Self.recorded(midi: midi, bass: tuning.instrument == .bass4 || tuning.instrument == .bass5), "\(tuning.id) string \(index): no recording of pitch \(midi)")
                let run = TunerFixtureTests.play(TunerFixtureTests.heard(samples, peak: nil), tuning: tuning)
                let target = try XCTUnwrap(run.tuner.target, "\(tuning.id) string \(index)")
                XCTAssertEqual(target.string, index, "\(tuning.id) string \(index): " + TunerFixtureTests.strip(run.frames))
                // The sample library's D2 sits 26 cents sharp of its label: the recording is of the pitch itself, give or take that.
                XCTAssertEqual(target.cents, 0, accuracy: 30, "\(tuning.id) string \(index): the recording is of the pitch itself")
                heardCount += 1
            }
        }
        XCTAssertEqual(heardCount, Tuning.catalog.reduce(0) { $0 + $1.stringCount })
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

    func testTheNoteIsAtTheStringsPitchAndFadesToSilence() {
        let samples = ReferenceTone.samples(frequency: 110, sampleRate: 44_100)
        XCTAssertEqual(samples.count, Int(ReferenceTone.seconds * 44_100))
        XCTAssertEqual(samples.last ?? 1, 0, accuracy: 0.001)
        let reading = PitchDetector(sampleRate: 44_100, range: 60...1_300).frequency(in: Array(samples[4_410..<(4_410 + 4_096)]))
        XCTAssertEqual(try XCTUnwrap(reading), 110, accuracy: 0.5)
        XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 2, 1, "never past full scale")
    }
}
