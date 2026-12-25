// The tuner's listening is checked by four unit suites (PLS-845), and its instruments by two more (PLS-848).
// `TunerFixtureTests` plays 27 recorded acoustic guitar notes (NSynth, CC BY 4.0, in
// `PraiseLineupTests/Fixtures/Tuner` with their README) through the tap's window code at the recorded level, -30 dBFS
// and -42 dBFS with room noise at -66 dBFS, and judges what the tuner shows window by window (no wrong string, blank
// time under 5%, an A 36 cents flat reads Tighten, a note plucked again for 20 s keeps reading), plus synthesised
// plucks for every string of every tuning, a weak low-string fundamental, a high E coming in over a ringing A, a low
// E whose envelope beats, also plucked again while it rings, the reference pitch and a 44.1 kHz tap.
// `NoteFollowerTests` covers the follower's moves (settling, harmonics, a turned peg, takeover, silence) and
// `RoomFloorTests` the learned loudness floor; `TuningsTests` covers the catalog, A4 and the search range.
// `TunerInstrumentTests` reads every string of every tuning in Auto from recorded notes (`Fixtures/Tuner/Tunings`,
// the bass and ukulele being stand-ins: see its README) against each recording's measured pitch, and covers the
// chosen instrument and A4 kept on the device, Chromatic, Hear the note pausing the listening and a call during it;
// `StrumCheckTests` reads strums mixed from the recordings and the check's moves.
//
// All run in the unit run with no setup. `TunerPickerUITests` opens the instrument sheet, a tunings page (Bass 5
// included), the reference pitch, Hear the note and the strum check, and relaunches to see the choice and A4 kept.

import AVFoundation
import XCTest

@testable import ChordKit
@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-844, the captain's "the tuner is not accurate for acoustic guitar and ... the measurement disappears faster"): real recordings of acoustic
/// guitars go through the tuner window by window as the microphone tap hands them over, at the level they were recorded and at the level a phone
/// hears (-30 and -42 dBFS) with room noise at -66 dBFS, and the screen's reading is judged against the string that was played.
/// The recordings are 27 NSynth notes (CC BY 4.0, see `Fixtures/Tuner/README.md`).
@MainActor
final class TunerFixtureTests: XCTestCase {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/Tuner")
    static let rate = 48_000.0
    static let roomNoise: Float = 0.0005
    /// A window is "ringing" when it is 10 dB over the room, the level at which a person still hears the string.
    static let ringing: Float = roomNoise * 3.162

    struct Note {
        var name: String
        var string: Int
        var samples: [Float]
    }

    /// What the screen showed for one window.
    struct Frame {
        var time: Double
        var ringing: Bool
        var string: Int?
        var cents: Double?
        var isHeld: Bool
        /// Loud enough over the room for a pitch to be taken (14 dB), as against merely sounding (8 dB).
        var clear: Bool
    }

    static let notes: [Note] = {
        let files = try! FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".wav") }.sorted()
        return files.map { file in
            let midi = Int(file.dropLast(4).split(separator: "-")[1])!
            return Note(
                name: String(file.dropLast(4)), string: Tuning.guitarStandard.notes.firstIndex(of: midi)!, samples: load(folder.appendingPathComponent(file)))
        }
    }()

    /// The recording at 48 kHz: the files are 16 kHz, and the tuner only meets 44.1 and 48 kHz.
    static func load(_ url: URL) -> [Float] {
        let file = try! AVAudioFile(forReading: url)
        let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try! file.read(into: input)
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(file.length) * rate / file.processingFormat.sampleRate) + 64)!
        let converter = AVAudioConverter(from: file.processingFormat, to: format)!
        var given = false
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            if given {
                status.pointee = .endOfStream
                return nil
            }
            given = true
            status.pointee = .haveData
            return input
        }
        XCTAssertNil(failure)
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }

    /// The recording played `cents` flat (negative) or sharp, by reading it at another speed.
    static func detuned(_ x: [Float], cents: Double) -> [Float] {
        let ratio = pow(2, cents / 1_200)
        return (0..<Int(Double(x.count - 2) / ratio)).map { i in
            let p = Double(i) * ratio
            let j = Int(p)
            let f = Float(p - Double(j))
            return x[j] * (1 - f) + x[j + 1] * f
        }
    }

    /// Scales the recording so its loudest 2,048-sample window has RMS `peak`, then adds the room.
    static func heard(_ x: [Float], peak: Float?, leadIn: Double = 1) -> [Float] {
        var samples = x
        if let peak {
            var loudest: Float = 0
            var i = 0
            while i + 2_048 <= x.count {
                loudest = max(loudest, WindowAccumulator.rms(x[i..<(i + 2_048)]))
                i += 512
            }
            samples = x.map { $0 * peak / loudest }
        }
        // The room before the first pluck: a person opens the tuner, then plays.
        samples = [Float](repeating: 0, count: Int(leadIn * rate)) + samples
        var seed: UInt32 = 7
        return samples.map { v in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return v + roomNoise * 1.732 * (Float(seed) / Float(UInt32.max) * 2 - 1)
        }
    }

    /// Feeds the samples to a tuner as the tap would, in the 4,800-sample buffers iOS delivers, and records what the screen shows after each window.
    static func play(_ samples: [Float], tuning: Tuning = .guitarStandard, a4: Double = 440, rate: Double = rate, lockedTo: Int? = nil) -> (
        frames: [Frame], tuner: Tuner
    ) {
        let tuner = Tuner(tuning: tuning, referenceA: a4)
        tuner.markListeningForTests()
        if let lockedTo { tuner.lock(to: lockedTo) }
        let listener = WindowListener(sampleRate: rate, tuning: tuning, a4: a4)
        var frames: [Frame] = []
        var start = 0
        while start < samples.count {
            let end = min(start + 4_800, samples.count)
            samples[start..<end].withUnsafeBufferPointer { listener.append($0.baseAddress!, count: end - start) }
            while let heard = listener.next() {
                tuner.ingest(heard)
                frames.append(
                    Frame(
                        time: heard.at, ringing: heard.level > ringing, string: tuner.target?.string, cents: tuner.target?.cents, isHeld: tuner.isHeld,
                        clear: heard.isClear))
            }
            start = end
        }
        return (frames, tuner)
    }

    struct Tally {
        var ringing = 0, blank = 0, wrong = 0
        var wrongNotes: [String] = []
        var blankFraction: Double { ringing == 0 ? 0 : Double(blank) / Double(ringing) }
    }

    /// The window-by-window judgement of one note: a ringing window is wrong when the screen shows another string (or a reading over 50 cents off).
    static func judge(_ frames: [Frame], expected: Int, name: String, into tally: inout Tally) {
        var wrongHere = false
        for frame in frames where frame.ringing {
            tally.ringing += 1
            guard let string = frame.string, let cents = frame.cents else {
                tally.blank += 1
                continue
            }
            if string != expected || abs(cents) > 50 {
                tally.wrong += 1
                wrongHere = true
            }
        }
        if wrongHere { tally.wrongNotes.append(name) }
    }

    /// Every sixth window as time:string/cents ("q" after the time when the string is no longer ringing), for reading a failure.
    static func strip(_ frames: [Frame]) -> String {
        frames.enumerated().filter { $0.offset % 6 == 0 }.map { item in
            let f = item.element
            let shown = f.string.map { "\($0)/" + String(format: "%+.0f", f.cents ?? 0) } ?? "-"
            return String(format: "%.2f", f.time - 1) + (f.ringing ? "" : "q") + ":" + shown
        }.joined(separator: " ")
    }

    static let levels: [(label: String, peak: Float?)] = [("recorded", nil), ("-30 dBFS", 0.0316), ("-42 dBFS", 0.00794)]

    /// PLS-844 done-when: no wrong string shows while the string sounds, and the screen is blank for under 5% of the time the strings ring.
    func testNoWrongStringAndLittleBlankTimeAtEachLevel() throws {
        try SlowTests.tuner.skipUnlessAsked()
        XCTAssertEqual(Self.notes.count, 27)
        for (label, peak) in Self.levels {
            var tally = Tally()
            for note in Self.notes {
                let run = Self.play(Self.heard(note.samples, peak: peak))
                Self.judge(run.frames, expected: note.string, name: note.name, into: &tally)
            }
            XCTAssertEqual(tally.wrong, 0, "\(label): a wrong string or a reading over 50 cents off showed in \(tally.wrongNotes)")
            XCTAssertLessThan(tally.blankFraction, 0.05, "\(label): blank for \(tally.blank) of \(tally.ringing) ringing windows")
        }
    }

    /// PLS-844 done-when: an A 36 cents flat reads "A, 36 cents flat, Tighten".
    func testAnAThirtySixCentsFlatReadsATightenAtEachLevel() throws {
        let note = try XCTUnwrap(Self.notes.first { $0.name == "guitar_acoustic_030-045-100" }, "a note that holds its pitch")
        for (label, peak) in Self.levels {
            let run = Self.play(Self.heard(Self.detuned(note.samples, cents: -36), peak: peak))
            let target = try XCTUnwrap(run.tuner.target, label)
            XCTAssertEqual(target.name, "A", label)
            XCTAssertEqual(target.instruction, "Tighten", label)
            XCTAssertEqual(target.cents, -36, accuracy: 6, "\(label): the recording holds its pitch within 2 cents, then 36 flat")
            XCTAssertTrue(target.centsText.hasSuffix("cents flat"), target.centsText)
        }
    }

    /// PLS-844 done-when, firm pluck: the first number is within 6 cents of the pitch a second later. It holds on the guitars whose pitch holds still after
    /// a pluck (instruments 010 and 030). On instrument 015 the string itself glides 20 to 40 cents sharp and back over two seconds, so no first number
    /// shown within a blank time of 5% is that close: the captain moved that check to piece 2 (PLS-847), whose fixed number waits for a settled pitch
    /// while the needle moves at once.
    func testTheFirstNumberIsWithinSixCentsOfTheStringAsecondLaterOnGuitarsThatHoldPitch() throws {
        for note in Self.notes where note.name.hasPrefix("guitar_acoustic_010") || note.name.hasPrefix("guitar_acoustic_030") {
            let frames = Self.play(Self.heard(note.samples, peak: nil)).frames
            let first = try XCTUnwrap(frames.first { $0.cents != nil }, note.name)
            let later = try XCTUnwrap(frames.first { $0.cents != nil && $0.time >= first.time + 1 }, note.name)
            XCTAssertEqual(first.cents ?? 0, later.cents ?? 0, accuracy: 6, note.name)
        }
    }

    /// The captain's "the measurement disappears faster": once a string has settled, the reading stays on the screen through the rest of the recording,
    /// including the silence after it, until the next pluck.
    func testTheReadingStaysAfterTheStringDiesAway() throws {
        let note = try XCTUnwrap(Self.notes.first { $0.name == "guitar_acoustic_021-050-100" })
        let frames = Self.play(Self.heard(note.samples + [Float](repeating: 0, count: 96_000), peak: 0.00794)).frames
        let firstShown = try XCTUnwrap(frames.firstIndex { $0.string != nil })
        XCTAssertTrue(frames[firstShown...].allSatisfy { $0.string == note.string }, "the reading never goes blank or moves to another string")
        XCTAssertTrue(try XCTUnwrap(frames.last).isHeld)
    }

    /// The captain's "without playing anything ... I'm getting this feedback and the last reading keeps showing" (E2, -701, Tighten): a real office hallway
    /// with nothing played, whose hum sits at 51 to 76 Hz, under Guitar standard's lowest string. Before the fix the page showed E2 -701 from 5.4 s to the end.
    /// A hum that does read as a pitch inside the search range (here 69 Hz at 20 s) may still show, but only until ten quiet seconds clear it.
    func testNothingPlayedInARoomShowsNoReadingForLong() {
        let room = Self.load(Self.folder.appendingPathComponent("Rooms/demand-ohallway-first60s.wav"))
        let run = Self.play(room)
        let shown = run.frames.filter { $0.string != nil }
        XCTAssertTrue(shown.allSatisfy { ($0.cents ?? 0) > -690 }, "no reading at the bottom edge of the search range: " + Self.strip(Array(shown.prefix(40))))
        let seconds = Double(shown.count) * Double(Tuning.hop) / Self.rate
        XCTAssertLessThan(seconds, Tuner.quietSeconds + 1, "the hum is shown for \(seconds) s")
        XCTAssertNil(run.tuner.target, "nothing is shown at the end of the room")
        XCTAssertNil(run.tuner.display.cents)
    }

    // MARK: Other tunings, from synthesised plucks (the public bass and ukulele recordings arrive with the instrument picker).

    /// A plucked string: its first six partials with the stiffness of a real string, an attack of 5 ms and a decay, after a second of room.
    static func pluck(_ hz: Double, seconds: Double = 3, peak: Float = 0.05, lowCut: Double = 1) -> [Float] {
        let n = Int(seconds * rate)
        var out = [Float](repeating: 0, count: n)
        for k in 1...6 {
            let f = Double(k) * hz * sqrt(1 + 1e-4 * Double(k * k))
            for i in 0..<n {
                let t = Double(i) / rate
                out[i] += Float(
                    sin(2 * .pi * f * t + Double(k)) / Double(k) * (k == 1 ? lowCut : k == 2 ? sqrt(lowCut) : 1) * min(1, t / 0.005)
                        * exp(-t * (1.2 + 0.4 * Double(k))))
            }
        }
        let loudest = out.map(abs).max() ?? 1
        return heard(out.map { $0 / loudest * peak }, peak: nil)
    }

    func testEachStringOfEachTuningReadsItselfInAuto() throws {
        try SlowTests.tuner.skipUnlessAsked()
        for tuning in Tuning.catalog {
            for (index, midi) in tuning.notes.enumerated() {
                let hz = Tuning.frequency(midi: midi, a4: 440)
                let run = Self.play(Self.pluck(hz * pow(2, -12.0 / 1_200)), tuning: tuning)
                let target = try XCTUnwrap(run.tuner.target, "\(tuning.id) string \(index)")
                XCTAssertEqual(target.string, index, "\(tuning.id) string \(index): " + Self.strip(run.frames))
                XCTAssertEqual(target.name, tuning.noteName(ofString: index), "\(tuning.id) string \(index)")
            }
        }
    }

    /// A phone microphone barely hears a low string's fundamental: here it is 34 dB under the string's upper partials and the second partial 17 dB under.
    func testALowStringWhoseFundamentalAPhoneBarelyHearsStillReadsItself() throws {
        for (index, midi) in Tuning.guitarStandard.notes.enumerated() {
            let hz = Tuning.frequency(midi: midi, a4: 440)
            let run = Self.play(Self.pluck(hz, lowCut: 0.02))
            let target = try XCTUnwrap(run.tuner.target, "string \(index)")
            XCTAssertEqual(target.string, index, "string \(index): " + Self.strip(run.frames))
        }
    }

    /// A person tunes for a long time, plucking the same string again and again: the string must stay clear enough over the room to be read, as on the first pluck.
    func testEveryRingingWindowStaysClearEnoughToReadWhenAStringIsPluckedAgainForTwentySeconds() throws {
        let note = try XCTUnwrap(Self.notes.first { $0.name == "guitar_acoustic_030-045-100" })
        let again = Array(note.samples.prefix(Int(2.5 * Self.rate)))
        let samples = Self.heard((0..<8).flatMap { _ in again }, peak: 0.0316)
        let frames = Self.play(samples).frames.filter { $0.time > 11 && $0.ringing }
        XCTAssertGreaterThan(frames.count, 300)
        let readable = Double(frames.filter { $0.clear && !$0.isHeld }.count) / Double(frames.count)
        XCTAssertGreaterThan(readable, 0.95, "ringing windows past ten seconds clear enough over the room for a reading to be taken")
        XCTAssertTrue(frames.allSatisfy { $0.string == 1 })
    }

    /// A string's partials from `start` seconds: amplitude `1/k` (times `weight(k, t)`), the stiffness of a real string and a 5 ms attack.
    static func partials(_ hz: Double, from start: Double, seconds: Double, decay: Double, weight: (Int, Double) -> Double = { _, _ in 1 }) -> [Float] {
        let n = Int(seconds * rate)
        return (0..<n).map { i in
            let t = Double(i) / rate - start
            guard t >= 0 else { return 0 }
            var v = 0.0
            for k in 1...6 { v += sin(2 * .pi * Double(k) * hz * sqrt(1 + 1e-4 * Double(k * k)) * t + Double(k)) / Double(k) * weight(k, t) }
            return Float(v * min(1, t / 0.005) * exp(-t * decay))
        }
    }

    /// The captain's two strings ringing: the high E (3 times the A) comes in over an A whose fundamental a phone barely hears, twice as loud as
    /// the A still rings, so the newest samples grow under 2.5 times and no pluck shows. At the A's own level the detector reads the two strings'
    /// common period, the A's; here it reads the high E, which only an A dying away could not explain, as the window has grown louder again.
    /// The screen moves to the high E within 0.3 s and stays there.
    func testAHighEComingInAsLoudAsARingingAMovesTheScreenToTheHighE() throws {
        let frames = try highEComesIn(at: 1.5)
        let reached = try XCTUnwrap(frames.firstIndex { $0.time - 1 > 1.5 && $0.string == 5 })
        XCTAssertTrue(frames[reached...].filter(\.ringing).allSatisfy { $0.string == 5 }, "stays on the high E: " + Self.strip(frames))
    }

    /// The same high E coming in early, while the A still rings near its peak: the two together are louder than the A ever was, and the screen
    /// still moves to the high E. With the A this loud the detector soon reads only the two strings' common period, the A's pitch, and the screen
    /// stays on the high E for half a second after it took over. (Past that, both strings ringing cannot be told from the A ringing alone.)
    func testAHighEComingInEarlyOverTheAsPeakMovesTheScreenToTheHighE() throws {
        let frames = try highEComesIn(at: 0.3)
        let reached = try XCTUnwrap(frames.firstIndex { $0.time - 1 > 0.3 && $0.string == 5 })
        let halfSecond = frames[reached...].filter { $0.ringing && $0.time < frames[reached].time + 0.5 }
        XCTAssertGreaterThan(halfSecond.count, 40)
        XCTAssertTrue(halfSecond.allSatisfy { $0.string == 5 }, "stays on the high E for half a second: " + Self.strip(frames))
    }

    /// Plays the A, brings the high E in at `onset` with no pluck showing, checks the screen reaches the high E within 0.3 s, and returns the frames.
    private func highEComesIn(at onset: Double) throws -> [Frame] {
        let a = Self.partials(StringReading.frequencies[1], from: 0, seconds: 3.5, decay: 0.6) { k, _ in k == 1 ? 0.02 : k == 2 ? 0.14 : 1 }
        var e = Self.partials(StringReading.frequencies[5], from: onset, seconds: 3.5, decay: 0.6)
        func rms(_ x: [Float], at t: Double) -> Float { WindowAccumulator.rms(x[Int(t * Self.rate)..<(Int(t * Self.rate) + 2_048)]) }
        let match = 2 * rms(a, at: onset + 0.1) / rms(e, at: onset + 0.1)
        e = e.map { $0 * match }
        let mix = zip(a, e).map { 0.02 * ($0 + $1) }
        let samples = Self.heard(mix, peak: nil)
        let listener = WindowListener(sampleRate: Self.rate, tuning: .guitarStandard, a4: 440)
        var fresh: [(at: Double, fresh: Float)] = []
        samples.withUnsafeBufferPointer { listener.append($0.baseAddress!, count: samples.count) }
        while let heard = listener.next() { fresh.append((heard.at - 1, heard.fresh)) }
        for (before, now) in zip(fresh, fresh.dropFirst()) where now.at > onset - 0.05 && now.at < onset + 0.2 {
            XCTAssertLessThan(now.fresh, before.fresh * NoteFollower.pluckRatio, "no pluck shows at \(now.at)")
        }
        let frames = Self.play(samples).frames
        XCTAssertEqual(frames.last { $0.time - 1 < onset }?.string, 1, "the A before the E comes in: " + Self.strip(frames))
        let reached = try XCTUnwrap(frames.firstIndex { $0.time - 1 > onset && $0.string == 5 }, "the high E never shows: " + Self.strip(frames))
        XCTAssertLessThan(frames[reached].time - 1, onset + 0.3, Self.strip(frames))
        return frames
    }

    /// A low E whose 3rd partial (the B string's pitch) soon carries the sound, with its two polarisations beating: the envelope swells and dips
    /// by 3 dB twice a second, as a real string's does. The detector reads the 3rd partial from 0.65 s on, just after a swell; a swell is not
    /// another string coming in, so the screen stays on the low E.
    func testALowEWhoseEnvelopeBeatsByThreeDecibelsStaysTheLowE() throws {
        let beat = 0.171
        let tone = Self.partials(StringReading.frequencies[0], from: 0, seconds: 4, decay: 0.5) { k, t in
            (k == 3 ? 4 * min(1, 0.3 + t) : k <= 2 ? exp(-1.5 * t) : 0.4) * (1 + beat * cos(2 * .pi * 2 * t))
        }
        let frames = Self.play(Self.heard(tone.map { $0 * 0.02 }, peak: nil)).frames
        let first = try XCTUnwrap(frames.firstIndex { $0.string != nil })
        XCTAssertTrue(frames[first...].filter(\.ringing).allSatisfy { $0.string == 0 }, Self.strip(frames))
    }

    /// The same beating low E, muted and plucked again at the same strength while it still rings, too softly for the pluck test to see. The new
    /// ring is louder than the old one's quiet, so another string may be coming in for a while; but it is the same string, and the detector
    /// reading its 3rd partial (the B string's pitch) when a swell comes later must not take that for another string.
    func testABeatingLowEPluckedAgainWhileItRingsStaysTheLowE() throws {
        func tone(_ length: Double) -> [Float] {
            Self.partials(StringReading.frequencies[0], from: 0, seconds: length, decay: 0.5) { k, t in
                (k == 3 ? 4 * min(1, 0.3 + t) : k <= 2 ? exp(-1.5 * t) : 0.4) * (1 + 0.171 * cos(2 * .pi * 2 * t))
            }
        }
        for (delay, gain) in [(1.6, 1.0), (2.0, 0.7), (2.0, 1.0)] as [(Double, Float)] {
            let start = Int(delay * Self.rate)
            let ramp = Int(0.005 * Self.rate)
            var mix = tone(4)
            for i in start..<mix.count { mix[i] = i < start + ramp ? mix[i] * Float(start + ramp - i) / Float(ramp) : 0 }
            for (i, v) in tone(4 - delay).enumerated() where start + i < mix.count { mix[start + i] += gain * v }
            let frames = Self.play(Self.heard(mix.map { $0 * 0.02 }, peak: nil)).frames
            let first = try XCTUnwrap(frames.firstIndex { $0.string != nil })
            XCTAssertTrue(frames[first...].filter(\.ringing).allSatisfy { $0.string == 0 }, "plucked again at \(delay) s, gain \(gain): " + Self.strip(frames))
        }
    }

    func testReferencePitchMovesWhatInTuneIs() throws {
        let note = Self.pluck(108)
        let at440 = try XCTUnwrap(Self.play(note).tuner.target)
        let at432 = try XCTUnwrap(Self.play(note, a4: 432).tuner.target)
        XCTAssertEqual(at440.string, 1)
        XCTAssertEqual(at432.string, 1)
        XCTAssertEqual(at432.cents - at440.cents, 1_200 * log2(440.0 / 432), accuracy: 0.5, "the same sound reads 31.8 cents higher against A = 432")
    }

    func testTheSampleRateOf44100HzReadsAsWell() throws {
        let samples = (0..<Int(3 * 44_100)).map { i -> Float in
            let t = Double(i) / 44_100
            return Float(0.05 * (sin(2 * .pi * 196 * t) + 0.35 * sin(4 * .pi * 196 * t + 0.4)) * exp(-t))
        }
        let target = try XCTUnwrap(Self.play(samples, rate: 44_100).tuner.target)
        XCTAssertEqual(target.name, "G")
        XCTAssertEqual(target.cents, 0, accuracy: 2, "196 Hz is G3 to within a cent")
    }
}
