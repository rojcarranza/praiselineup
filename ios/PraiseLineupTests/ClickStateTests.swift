import XCTest
@testable import PraiseLineup

/// Intent: the captain's ruling on PLS-374 machine 3 (Click owner): a click started in Tools stops, as the song page's click does, when
/// you leave Tools, and each screen follows and stops only its own click.
final class ClickStateTests: XCTestCase {
    func testStartNamesItsOwner() {
        let state = ClickState.stopped.after(.start(.tools))
        XCTAssertEqual(state, .running(ClickRun(owner: .tools)))
        XCTAssertTrue(state.isRunning(for: .tools))
        XCTAssertFalse(state.isRunning(for: .song("a")))
        XCTAssertFalse(state.isRunning(for: .stage))
    }

    func testLeavingToolsStopsAToolsClick() {
        XCTAssertEqual(ClickState.running(ClickRun(owner: .tools)).after(.ownerLeft(.tools)), .stopped)
    }

    func testAScreenStopsOnlyItsOwnClick() {
        let tools = ClickState.running(ClickRun(owner: .tools))
        // The song page leaving, or a stop from stage mode, never stops a click from Tools.
        XCTAssertEqual(tools.after(.ownerLeft(.song("a"))), tools)
        XCTAssertEqual(tools.after(.stop(.stage)), tools)
        // A page for another song does not stop this song's click either.
        let song = ClickState.running(ClickRun(owner: .song("a")))
        XCTAssertEqual(song.after(.ownerLeft(.song("b"))), song)
        XCTAssertEqual(song.after(.ownerLeft(.song("a"))), .stopped)
    }

    func testASongClickFollowsItsPageAndAStageClickKeepsItsOwnerWhateverSongShows() {
        XCTAssertEqual(ClickState.running(ClickRun(owner: .song("a"))).after(.songChanged("b")), .running(ClickRun(owner: .song("b"))))
        // Stage mode's list of songs changes under it in a sync: the owner of its click does not move, so Exit still stops it.
        XCTAssertEqual(ClickState.running(ClickRun(owner: .stage)).after(.songChanged("b")), .running(ClickRun(owner: .stage)))
        XCTAssertEqual(ClickState.running(ClickRun(owner: .tools)).after(.songChanged("b")), .running(ClickRun(owner: .tools)))
        XCTAssertEqual(ClickState.stopped.after(.songChanged("b")), .stopped)
    }

    func testStopAllStopsWhoeverOwnsTheClick() {
        XCTAssertEqual(ClickState.running(ClickRun(owner: .stage)).after(.stopAll), .stopped)
    }

    @MainActor func testAStoppedEngineIsPlayingForNoOwner() {
        let engine = MetronomeEngine(defaults: UserDefaults(suiteName: "ClickStateTests-\(UUID().uuidString)")!, managesSession: false)
        XCTAssertEqual(engine.state, .stopped)
        XCTAssertFalse(engine.isPlaying(for: .tools))
        XCTAssertNil(engine.songBeat(for: .song("a")))
        engine.stop(for: .tools)
        XCTAssertEqual(engine.state, .stopped)
    }
}
