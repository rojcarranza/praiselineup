import XCTest

@testable import PraiseLineup

/// Intent: PLS-492 change 27 (Tools click). The Tools metronome holds its song by id, so a lineup change never leaves the click
/// playing a song other than the one shown, and a reorder alone never restarts it.
final class MetronomeWalkTests: XCTestCase {
    private typealias Entry = MetronomeWalk.Entry
    private let grace = Entry(songID: "grace", bpm: 72, time: "3/4", countInBars: 1)
    private let love = Entry(songID: "love", bpm: 90, time: "4/4", countInBars: 1)
    private let hope = Entry(songID: "hope", bpm: 110, time: "4/4", countInBars: 0)

    private func loaded(_ id: String, in lineup: [Entry]) -> MetronomeWalk {
        var walk = MetronomeWalk()
        _ = walk.handle(.lineupChanged, lineup: lineup)
        _ = walk.handle(.load(songID: id), lineup: lineup)
        return walk
    }

    func testTheFirstSongIsLoadedUntilAnotherIsChosen() {
        var walk = MetronomeWalk()
        XCTAssertEqual(walk.shown(in: [grace, love])?.songID, "grace")
        _ = walk.handle(.lineupChanged, lineup: [grace, love])
        XCTAssertEqual(walk.songID, "grace")
    }

    func testARemovedSongBeforeTheLoadedOneKeepsTheLoadedSongAndItsClick() {
        var walk = loaded("love", in: [grace, love, hope])
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [love, hope]), .none)
        XCTAssertEqual(walk.shown(in: [love, hope])?.songID, "love")
    }

    func testAReorderRestartsNothing() {
        var walk = loaded("love", in: [grace, love, hope])
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [hope, love, grace]), .none)
        XCTAssertEqual(walk.songID, "love")
    }

    func testARetimedLoadedSongRestartsTheClick() {
        var walk = loaded("love", in: [grace, love])
        var faster = love
        faster.bpm = 100
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [grace, faster]), .restart)
        var otherTime = faster
        otherTime.time = "6/8"
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [grace, otherTime]), .restart)
    }

    func testARetimedOtherSongLeavesTheClickAlone() {
        var walk = loaded("love", in: [grace, love])
        var other = grace
        other.bpm = 60
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [other, love]), .none)
    }

    func testTheLoadedSongLeavingMovesToItsNeighbourAndRestarts() {
        var walk = loaded("love", in: [grace, love, hope])
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [grace, hope]), .restart)
        XCTAssertEqual(walk.songID, "hope")
        // The last song leaving gives way to the one before it, never to nothing shown.
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [grace]), .restart)
        XCTAssertEqual(walk.songID, "grace")
    }

    func testAnEmptiedLineupStopsTheClickAndAFilledOneLoadsTheFirstSong() {
        var walk = loaded("love", in: [grace, love])
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: []), .stop)
        XCTAssertNil(walk.songID)
        XCTAssertNil(walk.shown(in: []))
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: []), .none)
        _ = walk.handle(.lineupChanged, lineup: [hope, grace])
        XCTAssertEqual(walk.songID, "hope")
    }

    func testPreviousAndNextStepThroughTheLineupAndStopAtItsEnds() {
        var walk = loaded("grace", in: [grace, love])
        XCTAssertEqual(walk.handle(.previous, lineup: [grace, love]), .none)
        XCTAssertEqual(walk.handle(.next, lineup: [grace, love]), .restart)
        XCTAssertEqual(walk.songID, "love")
        XCTAssertEqual(walk.handle(.next, lineup: [grace, love]), .none)
        XCTAssertEqual(walk.handle(.previous, lineup: [grace, love]), .restart)
        XCTAssertEqual(walk.songID, "grace")
    }

    func testAPracticeTempoTheClickAlreadyFollowsDoesNotRestartIt() {
        var walk = loaded("love", in: [grace, love])
        XCTAssertEqual(walk.handle(.tempoSet(95), lineup: [grace, love]), .none)
        var practised = love
        practised.bpm = 95
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [grace, practised]), .none)
    }

    func testFreeKeepsItsOwnTempoAndTimeAndIgnoresTheLineup() {
        var walk = loaded("love", in: [grace, love])
        XCTAssertEqual(walk.handle(.chose(.free), lineup: [grace, love]), .restart)
        XCTAssertEqual(walk.mode, .free)
        XCTAssertEqual(walk.handle(.tempoSet(80), lineup: [grace, love]), .none)
        XCTAssertEqual(walk.handle(.timeSet("6/8"), lineup: [grace, love]), .restart)
        XCTAssertEqual([walk.freeBpm, walk.songID == "love" ? 1 : 0], [80, 1])
        XCTAssertEqual(walk.freeTime, "6/8")
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: []), .none)
        XCTAssertEqual(walk.handle(.chose(.lineup), lineup: []), .stop)
    }

    // Intent: PLS-888 piece 1 - the metronome opens on Free when the next date has no songs on this phone, and keeps a side the person picks.
    func testItOpensOnFreeWhenTheNextDateHasNoSongsAndOnTheLineupWhenItHasSome() {
        var walk = MetronomeWalk()
        XCTAssertEqual(walk.handle(.opened(hasSongs: false), lineup: []), .none)
        XCTAssertEqual(walk.mode, .free)
        XCTAssertEqual([walk.freeBpm, walk.freeTime == "4/4" ? 1 : 0], [72, 1])

        var withSongs = MetronomeWalk()
        _ = withSongs.handle(.opened(hasSongs: true), lineup: [grace])
        XCTAssertEqual(withSongs.mode, .lineup)
        XCTAssertEqual(withSongs.shown(in: [grace, love])?.songID, "grace")
    }

    func testASidePickedOnceStaysWhenThePageOpensAgain() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        _ = walk.handle(.chose(.lineup), lineup: [])
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        XCTAssertEqual(walk.mode, .lineup)

        var other = MetronomeWalk()
        _ = other.handle(.opened(hasSongs: true), lineup: [grace])
        _ = other.handle(.chose(.free), lineup: [grace])
        _ = other.handle(.opened(hasSongs: true), lineup: [grace])
        XCTAssertEqual(other.mode, .free)
    }

    func testStartingTheClickKeepsTheSideItStartedOn() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: true), lineup: [grace])
        _ = walk.handle(.started, lineup: [grace])
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        XCTAssertEqual(walk.mode, .lineup)
    }

    func testASyncThatEmptiesOrFillsTheLineupNeverMovesTheSideOnScreen() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        _ = walk.handle(.lineupChanged, lineup: [grace, love])
        XCTAssertEqual(walk.mode, .free)
        var other = MetronomeWalk()
        _ = other.handle(.opened(hasSongs: true), lineup: [grace])
        _ = other.handle(.lineupChanged, lineup: [])
        XCTAssertEqual(other.mode, .lineup)
    }

    // Intent: PLS-888 piece 2 - a past date plays its own songs, tempo and time, and the person's date stays while the app runs.
    func testPickingADateLoadsItsFirstSongAndRestartsTheClick() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: true), lineup: [grace, love])
        _ = walk.handle(.load(songID: "love"), lineup: [grace, love])
        XCTAssertEqual(walk.handle(.dateChosen("sun-past-1"), lineup: [hope]), .restart)
        XCTAssertEqual(walk.dateID, "sun-past-1")
        XCTAssertEqual(walk.shown(in: [hope]), hope)
        // The store then reports the same lineup under the new date: nothing more happens.
        XCTAssertEqual(walk.handle(.lineupChanged, lineup: [hope]), .none)
    }

    func testAPickedDateLoadsItsFirstSongEvenWhenTheLoadedSongIsOnItToo() {
        var walk = loaded("love", in: [grace, love])
        XCTAssertEqual(walk.handle(.dateChosen("sun-past-1"), lineup: [grace, love, hope]), .restart)
        XCTAssertEqual(walk.shown(in: [grace, love, hope])?.songID, "grace")
    }

    func testPickingTheDateTheWalkAlreadyHoldsReloadsItsFirstSong() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: true), lineup: [grace, love])
        _ = walk.handle(.load(songID: "love"), lineup: [grace, love])
        XCTAssertEqual(walk.handle(.dateChosen(nil), lineup: [grace, love]), .restart)
        XCTAssertEqual(walk.shown(in: [grace, love]), grace)
    }

    // A picked date of another group, then that group closed: the page fell back to the open group's next date, so picking the
    // same id again must load that date's first song, not keep the fallback's song.
    func testRePickingADateAfterItsGroupClosedLoadsItsFirstSong() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: true), lineup: [grace])
        _ = walk.handle(.dateChosen("b-next"), lineup: [hope, love])
        _ = walk.handle(.lineupChanged, lineup: [grace])
        XCTAssertEqual(walk.shown(in: [grace]), grace)
        XCTAssertEqual(walk.handle(.dateChosen("b-next"), lineup: [love, hope]), .restart)
        XCTAssertEqual(walk.shown(in: [love, hope]), love)
    }

    func testPickingADateFromFreeOpensItsLineupAndKeepsThePick() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        XCTAssertEqual(walk.mode, .free)
        _ = walk.handle(.dateChosen("sun-past-2"), lineup: [hope])
        XCTAssertEqual(walk.mode, .lineup)
        _ = walk.handle(.opened(hasSongs: false), lineup: [])
        XCTAssertEqual(walk.mode, .lineup)
        XCTAssertEqual(walk.dateID, "sun-past-2")
    }

    func testPickingADateWithNoSongsStopsTheClick() {
        var walk = MetronomeWalk()
        _ = walk.handle(.opened(hasSongs: true), lineup: [grace])
        XCTAssertEqual(walk.handle(.dateChosen("sun-past-3"), lineup: []), .stop)
        XCTAssertNil(walk.shown(in: []))
    }

    func testSwitchingToFreeAndBackKeepsThePickedDate() {
        var walk = MetronomeWalk()
        _ = walk.handle(.dateChosen("sun-past-1"), lineup: [hope])
        _ = walk.handle(.chose(.free), lineup: [hope])
        _ = walk.handle(.chose(.lineup), lineup: [hope])
        XCTAssertEqual(walk.dateID, "sun-past-1")
        XCTAssertEqual(walk.shown(in: [hope]), hope)
    }
}
