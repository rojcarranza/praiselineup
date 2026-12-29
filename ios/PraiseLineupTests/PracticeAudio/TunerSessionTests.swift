// What the phone's audio session is set to while the tuner listens, read back from iOS. The microphone is a stand-in, so nothing is recorded; what
// Silent Mode and headphones do to the sound is heard only on a phone (docs/RELEASE.md, the owner's check).

import AVFoundation
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (the owner's yes to "Play the sound in Silent Mode?", and the plan's goal): the tuner uses "playAndRecord to the speaker in measurement mode" and
/// sets `setAllowHapticsAndSystemSoundsDuringRecording`, "without which iOS blocks today's haptic". The key finder plays nothing and only records.
@MainActor
final class TunerSessionTests: XCTestCase {
    private var starts = 0
    private var tuner: Tuner?

    override func setUp() async throws {
        Tuner.microphone = TunerMicrophone(
            ask: { true },
            input: { engine in
                let node = AVAudioMixerNode()
                engine.attach(node)
                return node
            },
            start: { [unowned self] _ in starts += 1 },
            stop: { _ in })
        let tuner = Tuner()
        self.tuner = tuner
        tuner.page(shows: true)
        await listens()
    }

    override func tearDown() async throws {
        tuner?.page(shows: false)
        tuner = nil
        Tuner.microphone = .device
    }

    func testTheTunersSessionPlaysToTheSpeakerInSilentModeAndLetsThePhoneTap() async throws {
        checkSession()
        PlaybackSession.shared.interruptionBegan()
        PlaybackSession.shared.interruptionEnded(shouldResume: true)
        await listens()
        checkSession("after a call too")
    }

    func testTheKeyFinderOnlyRecords() {
        tuner?.page(shows: false)
        PlaybackSession.shared.startListening(by: self)
        defer { PlaybackSession.shared.stopListening(by: self) }
        let session = AVAudioSession.sharedInstance()
        XCTAssertEqual(session.category, .record)
        XCTAssertEqual(session.mode, .measurement)
        XCTAssertFalse(session.allowHapticsAndSystemSoundsDuringRecording)
    }

    /// Headphones that come or go stop an engine whose session also plays. The stand-in microphone never runs the engine, so it reads as stopped.
    func testTheMicrophoneOpensAgainWhenHeadphonesComeOrGo() async throws {
        let tuner = try XCTUnwrap(tuner)
        let before = starts
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: tuner.engine)
        let end = Date().addingTimeInterval(2)
        while starts == before, Date() < end { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(starts, before + 1)
        XCTAssertEqual(tuner.phase, .listening)
    }

    private func checkSession(_ when: String = "", line: UInt = #line) {
        let session = AVAudioSession.sharedInstance()
        XCTAssertEqual(session.category, .playAndRecord, when, line: line)
        XCTAssertEqual(session.mode, .measurement, when, line: line)
        XCTAssertTrue(session.categoryOptions.contains([.defaultToSpeaker, .allowBluetoothA2DP]), when, line: line)
        XCTAssertTrue(session.allowHapticsAndSystemSoundsDuringRecording, when, line: line)
    }

    private func listens(line: UInt = #line) async {
        let end = Date().addingTimeInterval(2)
        while tuner?.phase != .listening, Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(tuner?.phase, .listening, line: line)
    }
}
