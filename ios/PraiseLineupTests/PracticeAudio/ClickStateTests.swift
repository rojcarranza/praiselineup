import AVFoundation
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent: the captain's ruling on PLS-374 machine 3 (Click owner): a click started in Tools stops, as the song page's click does, when
/// you leave Tools, and each screen follows and stops only its own click.
final class ClickStateTests: XCTestCase {
    func testStartNamesItsOwner() {
        let state = ClickState.stopped.after(.start(.tools))
        XCTAssertEqual(state, .running(ClickRun(owner: .tools)))
        XCTAssertTrue(state.isRunning(for: .tools))
        XCTAssertFalse(state.isRunning(for: .song))
        XCTAssertFalse(state.isRunning(for: .stage))
    }

    func testLeavingToolsStopsAToolsClick() {
        XCTAssertEqual(ClickState.running(ClickRun(owner: .tools)).after(.ownerLeft(.tools)), .stopped)
    }

    func testAScreenStopsOnlyItsOwnClick() {
        let tools = ClickState.running(ClickRun(owner: .tools))
        // The song page leaving, or a stop from stage mode, never stops a click from Tools.
        XCTAssertEqual(tools.after(.ownerLeft(.song)), tools)
        XCTAssertEqual(tools.after(.ownerLeft(.stage)), tools)
        let song = ClickState.running(ClickRun(owner: .song))
        XCTAssertEqual(song.after(.ownerLeft(.tools)), song)
        XCTAssertEqual(song.after(.ownerLeft(.song)), .stopped)
    }

    func testStopAllStopsWhoeverOwnsTheClick() {
        XCTAssertEqual(ClickState.running(ClickRun(owner: .stage)).after(.stopAll), .stopped)
    }

    /// The engine's wiring while a click runs, on the offline engine as ChordTimelineTests does.
    @MainActor func testARunningToolsClickIsNeitherFollowedNorStoppedByAnotherScreen() throws {
        let suite = "click-state-engine"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let sampleRate = 48_000.0
        let offline = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try offline.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        func render(seconds: Double) throws {
            var left = AVAudioFrameCount(seconds * sampleRate)
            while left > 0 {
                let frames = min(left, 4_096)
                XCTAssertEqual(try offline.renderOffline(frames, to: block), .success)
                left -= frames
            }
            RunLoop.main.run(until: .now + MetronomeEngine.schedulingInterval * 2.5)
        }
        let metronome = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        XCTAssertFalse(metronome.isPlaying(for: .tools))

        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 0, sound: .click)
        defer { metronome.stop() }
        try render(seconds: 1)
        XCTAssertTrue(metronome.isPlaying(for: .tools))
        XCTAssertNotNil(metronome.songBeat(for: .tools))
        // A song page opened while the click plays reads no beats and shows no click of its own.
        XCTAssertFalse(metronome.isPlaying(for: .song))
        XCTAssertNil(metronome.songBeat(for: .song))
        XCTAssertFalse(metronome.isPlaying(for: .stage))
        // Leaving the song page, or stage mode, does not stop it.
        metronome.stop(for: .song)
        metronome.stop(for: .stage)
        XCTAssertTrue(metronome.isPlaying(for: .tools))
        // Leaving Tools does.
        metronome.stop(for: .tools)
        XCTAssertFalse(metronome.isPlaying)
        XCTAssertEqual(metronome.state, .stopped)

        // A click started again for another owner replaces it and belongs to that owner.
        metronome.start(owner: .stage, bpm: 120, time: "4/4", countInBars: 0, sound: .click)
        XCTAssertTrue(metronome.isPlaying(for: .stage))
        XCTAssertFalse(metronome.isPlaying(for: .tools))
    }
}
