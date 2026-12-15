// Moved from ios/README.md, where this suite was described (README line 99):
//
// the click's drift (rendered offline, each block only once the player nodes have taken every click handed to them,
// since a node takes them in on a queue of its own in real time), the sounds (the new click at least 5 dB louder than
// the old, nothing past full scale, every drum hit on its scheduled sample over 10 minutes), the pitch detector
// (every string within 2 cents), the tuner's and the key finder's microphone taps (each put on an engine that renders
// a recording offline in place of the microphone, run on that engine's own audio thread, the A string's reading
// reaching the Tuner and the whole recording reaching the key finder; `TunerTests`, `KeyFinderTests`)
//
// key detection by FFT (chord progressions rendered as stacked harmonics, one second a chord, transposed to all 12
// keys and scored against the detection algorithm; `KeyFinderTests`)

import AVFoundation
import XCTest
@testable import PraiseLineup

/// PLS-272 option B: the app finds a recording's key by matching the chart in each of the 12 keys, and the editor keeps the answer
/// only when the leader confirms it. The recordings here are chord progressions played as stacked harmonics, the closest a test can
/// get to a recording without shipping one; accuracy on real recordings is not measured by them.
final class KeyFinderTests: XCTestCase {
    private let sampleRate = 44_100.0
    private let chart = """
    {title: Test}
    {key: G}

    [G]One [C]two [G]three [D]four
    [Em]five [C]six [D]seven [G]eight
    """

    /// Each chord as root, third and fifth with four harmonics and a bass an octave down, one second a chord.
    private func play(_ chords: [[Int]], seconds: Double = 1.5) -> [Float] {
        var out: [Float] = []
        for midis in chords {
            var block = [Float](repeating: 0, count: Int(sampleRate * seconds))
            for (index, midi) in midis.enumerated() {
                let f0 = 440 * pow(2, Double(midi - 69) / 12)
                for harmonic in 1...4 {
                    let amplitude = Float((index == 0 ? 0.12 : 0.08) / Double(harmonic))
                    for n in block.indices { block[n] += amplitude * Float(sin(2 * .pi * f0 * Double(harmonic) * Double(n) / sampleRate)) }
                }
            }
            out += block
        }
        return out
    }

    /// The chart's chords G C G D Em C D G, moved `up` semitones.
    private func progression(up: Int) -> [[Int]] {
        let major = [0, 4, 7], minor = [0, 3, 7]
        let steps: [(Int, [Int])] = [(55, major), (48, major), (55, major), (50, major), (52, minor), (48, major), (50, major), (55, major)]
        return steps.map { root, shape in shape.map { 12 + root + $0 + up } }
    }

    private func estimate(_ samples: [Float], written: String = "G") throws -> KeyFinder.Estimate {
        let analyzer = ChromaAnalyzer(sampleRate: sampleRate)
        samples.withUnsafeBufferPointer { analyzer.append($0) }
        return try XCTUnwrap(KeyFinder.estimate(heard: analyzer.chroma, chart: KeyFinder.profile(of: ChordPro.parse(chart)), writtenKey: written))
    }

    func testFindsTheKeyTheChartIsPlayedIn() throws {
        for up in [0, 3, 5, 8, 11] {
            let found = try estimate(play(progression(up: up)))
            XCTAssertEqual(found.best.key, KeyNames.shifted("G", by: up), "chart G moved up \(up)")
            XCTAssertTrue(found.isClear, "a clean recording should be clear for \(up)")
        }
    }

    func testListsAllTwelveKeysBestFirst() throws {
        let found = try estimate(play(progression(up: 3)))
        XCTAssertEqual(Set(found.candidates.map(\.key)).count, 12)
        XCTAssertEqual(found.candidates.map(\.score), found.candidates.map(\.score).sorted(by: >))
    }

    func testSilenceAndChartsWithoutChordsGiveNoEstimate() {
        let quiet = ChromaAnalyzer(sampleRate: sampleRate)
        [Float](repeating: 0, count: 100_000).withUnsafeBufferPointer { quiet.append($0) }
        XCTAssertNil(KeyFinder.estimate(heard: quiet.chroma, chart: KeyFinder.profile(of: ChordPro.parse(chart)), writtenKey: "G"))
        XCTAssertNil(KeyFinder.estimate(heard: [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], chart: KeyFinder.profile(of: ChordPro.parse("{title: x}\nOnly words")), writtenKey: "G"))
    }

    func testBlockSizeDoesNotChangeWhatIsHeard() throws {
        let samples = play(progression(up: 2))
        let whole = ChromaAnalyzer(sampleRate: sampleRate), pieces = ChromaAnalyzer(sampleRate: sampleRate)
        samples.withUnsafeBufferPointer { whole.append($0) }
        for start in stride(from: 0, to: samples.count, by: 1_000) {
            samples[start..<min(start + 1_000, samples.count)].withUnsafeBufferPointer { pieces.append($0) }
        }
        for (a, b) in zip(whole.chroma, pieces.chroma) { XCTAssertEqual(a, b, accuracy: 1e-6) }
    }

    /// Issue #412: the engine calls the microphone tap on an audio thread of its own, and the tap the key finder put on the
    /// microphone stopped the app at its first buffer, because it was made on the main actor. Here the key finder puts its tap on an
    /// engine that renders the progression in place of the microphone, and the analyzer hears all of it.
    @MainActor
    func testTheTapRunsOnTheEnginesAudioThreadAndFeedsTheAnalyzer() async throws {
        let samples = play(progression(up: 0))
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let recording = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)))
        recording.frameLength = AVAudioFrameCount(samples.count)
        for (i, sample) in samples.enumerated() { recording.floatChannelData![0][i] = sample }
        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let analyzer = ChromaAnalyzer(sampleRate: sampleRate)
        try KeyDetection.listen(to: player, format: format, feeding: analyzer)
        try engine.start()
        defer { engine.stop() }
        player.scheduleBuffer(recording, at: nil, options: [], completionHandler: nil)
        player.play()
        let out = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096))
        // The engine hands the tap its buffers on its own thread and drops what that thread has not taken in time, so the test
        // renders no more than eight buffers ahead of what the analyzer has heard, as a microphone delivers them in real time.
        var rendered = 0
        while rendered < samples.count {
            for _ in 0..<200 where rendered - Int(analyzer.seconds * sampleRate) > 8 * 4_096 { try await Task.sleep(for: .milliseconds(5)) }
            XCTAssertEqual(try engine.renderOffline(4_096, to: out), .success)
            rendered += 4_096
        }
        let length = Double(samples.count) / sampleRate
        for _ in 0..<200 where analyzer.seconds < length { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertGreaterThanOrEqual(analyzer.seconds, length, "the analyzer heard the whole recording")
    }

    func testReadsAnImportedAudioFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("key-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let samples = play(progression(up: 5))
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)))
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for c in 0..<2 { for (i, s) in samples.enumerated() { buffer.floatChannelData![c][i] = s } }
            try file.write(from: buffer)
        }
        let analyzer = try XCTUnwrap(KeyDetection.analyse(file: url))
        let found = try XCTUnwrap(KeyFinder.estimate(heard: analyzer.chroma, chart: KeyFinder.profile(of: ChordPro.parse(chart)), writtenKey: "G"))
        XCTAssertEqual(found.best.key, "C")
        XCTAssertGreaterThan(analyzer.seconds, 11)
        XCTAssertNil(KeyDetection.analyse(file: FileManager.default.temporaryDirectory.appendingPathComponent("missing.wav")))
    }

    func testMinorChartsKeepTheirMode() throws {
        let found = try XCTUnwrap(KeyFinder.estimate(heard: KeyFinder.profile(of: ChordPro.parse("[Em]a [C]b [G]c [D]d")), chart: KeyFinder.profile(of: ChordPro.parse("[Em]a [C]b [G]c [D]d")), writtenKey: "Em"))
        XCTAssertEqual(found.best.key, "Em")
        XCTAssertTrue(found.candidates.allSatisfy { $0.key.hasSuffix("m") })
    }

    func testChordTonesFollowTheQuality() {
        func pcs(_ s: String) -> Set<Int> { Set(KeyFinder.tones(of: Chord.parse(s)!).map { ($0.0) }) }
        XCTAssertEqual(pcs("C"), [0, 4, 7])
        XCTAssertEqual(pcs("Cm"), [0, 3, 7])
        XCTAssertEqual(pcs("Csus4"), [0, 5, 7])
        XCTAssertEqual(pcs("Cmaj7"), [0, 4, 7, 11])
        XCTAssertEqual(pcs("Cm7"), [0, 3, 7, 10])
    }
}
