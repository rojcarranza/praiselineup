import XCTest
import AVFoundation
@testable import PraiseLineup

/// Intent (captain's plan PRE-9, piece 4 done-when): "the player changes key and tempo without stopping playback, and
/// the file never leaves the device". The player renders offline through its own engine, so the output is read back:
/// a 220 Hz tone moved up twelve semitones reads as 440 Hz, 150 percent tempo moves 1.5 seconds per rendered second,
/// and the A to B loop never goes quiet at the join.
@MainActor
final class AudioPlayerTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-player-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    /// A `seconds`-long tone at `hz`, written as a WAV in the test's folder.
    private func toneFile(hz: Double, seconds: Double, rate: Double = 44_100) throws -> URL {
        let url = folder.appendingPathComponent("tone-\(Int(hz)).wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let frames = AVAudioFrameCount(seconds * rate)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        for i in 0..<Int(frames) { buffer.floatChannelData![0][i] = 0.5 * Float(sin(2 * .pi * hz * Double(i) / rate)) }
        buffer.frameLength = frames
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16], commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
        return url
    }

    private struct Rig {
        let engine = AVAudioEngine()
        let format: AVAudioFormat
        let block: AVAudioPCMBuffer
        var rendered: [Float] = []

        init(rate: Double = 44_100) throws {
            format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
            block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_024))
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1_024)
        }

        /// Renders `seconds` of output in 1,024-frame blocks, yielding between blocks so the player's main-actor
        /// completions (the next loop segment) run as they would in the app.
        mutating func render(_ seconds: Double) async throws -> [Float] {
            var out: [Float] = []
            var left = AVAudioFrameCount(seconds * format.sampleRate)
            while left > 0 {
                let n = min(left, 1_024)
                let status = try engine.renderOffline(n, to: block)
                XCTAssertEqual(status, .success)
                out.append(contentsOf: UnsafeBufferPointer(start: block.floatChannelData![0], count: Int(block.frameLength)))
                left -= n
                await Task.yield()
            }
            rendered.append(contentsOf: out)
            return out
        }
    }

    private func rms(_ samples: ArraySlice<Float>) -> Float { sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, samples.count))) }

    /// Source: PLS-400 candidate 11. The recording holds the audio session while it plays, so the click stopping does not let it go.
    func testTheRecordingHoldsTheAudioSessionWhileItPlays() async throws {
        let rig = try Rig()
        var calls: [String] = []
        let session = PlaybackSession(activate: { _ in calls.append("active") }, deactivate: { calls.append("inactive") })
        let player = AudioPlayer(engine: rig.engine, managesSession: true, session: session)
        try player.load(try toneFile(hz: 220, seconds: 6))
        let click = NSObject()
        player.play()
        session.claim(by: click)
        session.release(by: click)
        XCTAssertTrue(player.isPlaying)
        XCTAssertEqual(session.state, .playing, "the click's stop let the session go under the recording")
        XCTAssertFalse(calls.contains("inactive"))
        player.pause()
        XCTAssertEqual(session.state, .inactive)
        XCTAssertEqual(calls.last, "inactive")
    }

    /// Source: gate review of PLS-400 candidate 11 - a listen on the microphone stops the engine under a recording that still shows Pause.
    func testARecordingWhoseEngineWasStoppedPlaysOnFromWhereItWas() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 8))
        player.play()
        // Nothing reads `position` here, as when the Play along page is off screen.
        _ = try await rig.render(2)
        try await Task.sleep(for: .milliseconds(500))
        let before = 2.0
        rig.engine.stop()
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: rig.engine)
        XCTAssertTrue(rig.engine.isRunning, "the engine was not started again")
        XCTAssertTrue(player.isPlaying)
        let out = try await rig.render(1)
        XCTAssertGreaterThan(rms(out.suffix(4_096)), 0.1, "the recording is silent after the engine restarted")
        XCTAssertEqual(player.position, before + 1, accuracy: 0.4, "the recording did not carry on from where it was")
    }

    /// Source: the captain's answer `resume: carry-on` (PLS-492 change 26). A call stops the recording: it shows Play at the place it was, and
    /// plays on from there by itself when iOS says it may; when iOS does not, it stays paused there.
    func testARecordingStoppedByACallShowsPlayAndCarriesOnWhenIOSOffersToResume() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 8))
        player.play()
        _ = try await rig.render(2)
        player.systemEvent(.systemStopped)
        XCTAssertFalse(player.isPlaying, "the recording kept showing Pause while silent")
        XCTAssertEqual(player.run, .suspended)
        let heldAt = player.position
        _ = try await rig.render(1)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(player.position, heldAt, accuracy: 0.001, "the time kept moving while stopped")
        player.systemEvent(.systemResumed(shouldResume: true))
        XCTAssertTrue(player.isPlaying, "the recording did not carry on")
        XCTAssertEqual(player.run, .running)
        player.systemEvent(.systemStopped)
        player.systemEvent(.systemResumed(shouldResume: false))
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.run, .stopped)
    }

    func testKeyChangeMovesThePitchWhilePlaybackContinues() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 6))
        player.play()
        XCTAssertTrue(player.isPlaying)
        let before = try await rig.render(0.5)
        let detector = PitchDetector(sampleRate: 44_100)
        XCTAssertEqual(try XCTUnwrap(detector.frequency(in: Array(before.suffix(2_048)))), 220, accuracy: 1)

        player.semitones = 12
        XCTAssertTrue(player.isPlaying, "changing the key never stops playback")
        let after = try await rig.render(1)
        XCTAssertGreaterThan(rms(after.suffix(4_096)), 0.1, "sound keeps coming after the change")
        let hz = try XCTUnwrap(detector.frequency(in: Array(after.suffix(2_048))))
        XCTAssertEqual(1_200 * log2(hz / 440), 0, accuracy: 15, "an octave up reads near 440 Hz; read \(hz)")
    }

    func testTempoChangeMovesFasterWhilePlaybackContinues() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 8))
        player.play()
        _ = try await rig.render(0.5)
        let at100 = player.position
        _ = try await rig.render(1)
        XCTAssertEqual(player.position - at100, 1, accuracy: 0.1, "at 100 percent a second of output is a second of the file")

        player.tempoPercent = 150
        XCTAssertTrue(player.isPlaying, "changing the tempo never stops playback")
        _ = try await rig.render(0.25) // the unit's buffer drains at the old rate first
        let at150 = player.position
        let out = try await rig.render(1)
        XCTAssertEqual(player.position - at150, 1.5, accuracy: 0.15, "at 150 percent a second of output is a second and a half of the file")
        XCTAssertGreaterThan(rms(out.suffix(4_096)), 0.1)
        XCTAssertEqual(try XCTUnwrap(PitchDetector(sampleRate: 44_100).frequency(in: Array(out.suffix(2_048)))), 220, accuracy: 3, "tempo alone keeps the pitch")
    }

    func testLoopStaysBetweenAAndBWithoutGoingQuiet() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 6))
        player.setLoop(a: 1, b: 2)
        player.loops = true
        player.play()
        for _ in 0..<16 {
            let out = try await rig.render(0.25)
            XCTAssertGreaterThan(rms(out[...]), 0.2, "no silent gap in the loop (each quarter second is one block of tone)")
            XCTAssertGreaterThanOrEqual(player.position, 1 - 0.05)
            XCTAssertLessThanOrEqual(player.position, 2 + 0.05)
        }
        XCTAssertTrue(player.isPlaying, "the loop keeps going past where the first pass would have ended")
    }

    /// Intent: the A to B loop switches on during playback without stopping it (PlayerUITests showed the first pass's
    /// stopped-segment callback ending playback; the callback now counts only the file's own end).
    func testSwitchingTheLoopOnWhilePlayingKeepsPlaying() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 6))
        player.setLoop(a: 1, b: 2)
        player.play()
        _ = try await rig.render(0.5)
        player.loops = true
        XCTAssertTrue(player.isPlaying, "switching the loop on never stops playback")
        let out = try await rig.render(1)
        XCTAssertTrue(player.isPlaying, "the stopped first pass does not end playback when its callback lands")
        XCTAssertGreaterThan(rms(out.suffix(4_096)), 0.2, "the loop is sounding")
        XCTAssertGreaterThanOrEqual(player.position, 1 - 0.05)
        XCTAssertLessThanOrEqual(player.position, 2 + 0.05)
    }

    func testPauseKeepsThePlaceAndTheRangesHold() async throws {
        var rig = try Rig()
        let player = AudioPlayer(engine: rig.engine, managesSession: false)
        try player.load(try toneFile(hz: 220, seconds: 4))
        player.play()
        _ = try await rig.render(1)
        player.pause()
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.position, 1, accuracy: 0.1)
        player.semitones = 40; XCTAssertEqual(player.semitones, 12)
        player.tempoPercent = 10; XCTAssertEqual(player.tempoPercent, 50)
        player.setLoop(a: 3.5); XCTAssertEqual(player.loopA, player.loopB - 1, accuracy: 0.001, "A stays a second before B")
        XCTAssertEqual(player.waveform.count, AudioPlayer.waveformBars)
        XCTAssertEqual(player.waveform.max() ?? 0, 1, accuracy: 0.001)
    }

    /// Bug: a UI test that plays the demo recording into memory (`-plSilentAudio`) crashed as soon as it pressed Play. That
    /// engine renders only when the in-memory output pulls, so from its start until the first pull the node's render time
    /// has no valid sample time, and the page reads the position in between. Here the engine is started and never pulled.
    func testThePositionReadsBeforeTheFirstRenderIntoMemory() throws {
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: SilentAudioEngine.sampleRate, channels: 2))
        try engine.enableManualRenderingMode(.realtime, format: format, maximumFrameCount: 4_096)
        let player = AudioPlayer(engine: engine, managesSession: false)
        try player.load(try XCTUnwrap(AudioLibrary.makeDemoFile(in: folder.appendingPathComponent("Audio", isDirectory: true))))
        player.play()
        XCTAssertTrue(player.isPlaying)
        XCTAssertEqual(player.position, 0, "nothing has rendered yet, so the position is where playback starts")
        AudioLibrary.setCurrentFile(nil)
    }

    func testImportCopiesTheFileIntoTheAppAndKeepsItOutOfBackups() throws {
        let source = try toneFile(hz: 110, seconds: 1)
        let library = folder.appendingPathComponent("Audio", isDirectory: true)
        let copy = try AudioLibrary.import(source, into: library)
        XCTAssertEqual(copy.deletingLastPathComponent().lastPathComponent, "Audio")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertTrue(AudioLibrary.staysOnDevice(copy), "the copy is marked never to leave in a backup")
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: source))
        AudioLibrary.setCurrentFile(copy)
        XCTAssertEqual(AudioLibrary.currentFile(in: library), copy)
        AudioLibrary.remove(copy)
        XCTAssertNil(AudioLibrary.currentFile(in: library))
        AudioLibrary.setCurrentFile(nil)
    }

    func testDemoFileIsMadeOnceAndReadsBack() throws {
        let library = folder.appendingPathComponent("Audio", isDirectory: true)
        let url = try XCTUnwrap(AudioLibrary.makeDemoFile(in: library))
        XCTAssertEqual(url.lastPathComponent, AudioLibrary.demoName)
        let file = try AVAudioFile(forReading: url)
        XCTAssertEqual(Double(file.length) / file.processingFormat.sampleRate, 24, accuracy: 0.2)
        XCTAssertTrue(AudioLibrary.staysOnDevice(url))
        let again = try XCTUnwrap(AudioLibrary.makeDemoFile(in: library))
        XCTAssertEqual(again, url)
        AudioLibrary.setCurrentFile(nil)
    }
}
