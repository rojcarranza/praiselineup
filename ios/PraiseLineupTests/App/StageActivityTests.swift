// the Live Activity's now and next song and place in the setlist, and a launch asking Live Activities nothing unless
// an earlier run started one and left it showing, and a data root
// launch starting a stand-in, the activity ending when the set has no song left, and a new one when the group's name leaves (`StageActivityTests`)

import XCTest

@testable import PraiseLineup

/// Intent (PRD 6.3, "Now and next on the Lock Screen"): the Live Activity shows the current and next song of a running setlist.
final class StageActivityTests: XCTestCase {
    private let songs = [(title: "Amazing Grace", key: "G"), (title: "It Is Well", key: "D"), (title: "Come Thou Fount", key: "A")]

    func testMiddleSongShowsNext() {
        let state = StageActivityAttributes.state(songs: songs, index: 1)
        XCTAssertEqual(state?.title, "It Is Well")
        XCTAssertEqual(state?.key, "D")
        XCTAssertEqual(state?.nextTitle, "Come Thou Fount")
        XCTAssertEqual(state?.nextKey, "A")
        XCTAssertEqual(state?.number, 2)
        XCTAssertEqual(state?.count, 3)
    }

    func testLastSongHasNoNext() {
        let state = StageActivityAttributes.state(songs: songs, index: 2)
        XCTAssertNil(state?.nextTitle)
        XCTAssertNil(state?.nextKey)
    }

    func testEmptyOrOutOfRangeShowsNothing() {
        XCTAssertNil(StageActivityAttributes.state(songs: [], index: 0))
        XCTAssertNil(StageActivityAttributes.state(songs: songs, index: 3))
    }
}

/// Intent (PLS-529, "the update also watches each song's title"): what the view watches to update the Lock Screen is the state it shows,
/// so a change to anything shown changes it and nothing else does.
extension StageActivityTests {
    func testSwappingTheNextSongInTheSameKeyChangesWhatIsShown() {
        let swapped = [songs[0], (title: "Great Is Thy Faithfulness", key: "D"), songs[2]]
        XCTAssertNotEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: swapped, index: 0))
    }

    func testRenamingTheSongOnScreenChangesWhatIsShown() {
        let renamed = [(title: "Amazing Grace (new tune)", key: "G"), songs[1], songs[2]]
        XCTAssertNotEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: renamed, index: 0))
    }

    func testChangeBeyondTheNextSongChangesNothingShown() {
        let later = [songs[0], songs[1], (title: "Another", key: "E")]
        XCTAssertEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: later, index: 0))
    }
}

/// Intent (issue #1297): a UI test never leaves a Live Activity on the simulator for a later run to be launched by.
extension StageActivityTests {
    @MainActor
    func testALaunchWithADataRootStartsAStandInNotARealActivity() throws {
        let state = try XCTUnwrap(StageActivityAttributes.state(songs: songs, index: 0))
        let activities = LiveActivities.forLaunch(hasDataRoot: true)
        XCTAssertEqual(activities.start(StageActivityAttributes(groupName: "Band"), state), "stand-in")
    }
}

/// Intent (PRD 6.6 rule 1, issue #1524): once a group's songs left the phone, as when a leader removed the person during stage mode, the
/// Lock Screen shows none of them.
extension StageActivityTests {
    @MainActor
    func testASetThatLosesItsSongsEndsTheActivity() async {
        let asked = Asked()
        let marks = freshMarks()
        let activity = StageActivity(liveActivities: recording(asked), marks: marks)
        activity.show(groupName: "Grace Church", songs: songs, index: 1)
        activity.show(groupName: "Grace Church", songs: [], index: 0)
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls, ["enabled", "start", "end all but none", "end activity-1"])

        let launchAsked = Asked()
        let launch = StageActivity(liveActivities: recording(launchAsked), marks: marks)
        launch.endLeftoversAtLaunch()
        await launch.finishQueuedChanges()
        XCTAssertEqual(launchAsked.calls, [], "an ended activity leaves nothing for the next launch to end")
    }

    @MainActor
    func testClosingStageModeAfterTheSetLostItsSongsEndsNothingTwice() async {
        let asked = Asked()
        let activity = StageActivity(liveActivities: recording(asked), marks: freshMarks())
        activity.show(groupName: "Grace Church", songs: songs, index: 0)
        activity.show(groupName: "Grace Church", songs: [], index: 0)
        activity.end()
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls.filter { $0 == "end activity-1" }.count, 1)
    }

    /// The set's public songs stay on the phone when the group goes, so the place in the set can lie past the songs left.
    @MainActor
    func testLosingTheSongOnScreenButNotTheWholeSetEndsTheActivity() async {
        let asked = Asked()
        let activity = StageActivity(liveActivities: recording(asked), marks: freshMarks())
        activity.show(groupName: "Grace Church", songs: songs, index: 2)
        activity.show(groupName: "Grace Church", songs: [songs[0]], index: 2)
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls.last, "end activity-1")
    }

    /// Found by `NothingLeftReplay` (rule R9): the person's own song stays on stage when they sign out, and the Lock Screen kept the group's name
    /// beside it, since iOS never changes the name an activity was started with.
    @MainActor
    func testTheGroupsNameLeavesTheLockScreenWhenStageModeGoesOnWithTheSameSong() async {
        let asked = Asked()
        let activity = StageActivity(liveActivities: recording(asked), marks: freshMarks())
        activity.show(groupName: "Grace Church", songs: [songs[0]], index: 0)
        activity.show(groupName: "My setlist", songs: [songs[0]], index: 0)
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls, ["enabled", "start", "enabled", "start", "end all but activity-2", "end activity-1", "end all but activity-2"])
    }

    @MainActor
    func testASetWithNoSongsStartsNoActivity() async {
        let asked = Asked()
        let activity = StageActivity(liveActivities: recording(asked), marks: freshMarks())
        activity.show(groupName: "Grace Church", songs: [], index: 0)
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls, [])
    }

    @MainActor
    func testSongsThatComeBackShowOnTheLockScreenAgain() async {
        let asked = Asked()
        let activity = StageActivity(liveActivities: recording(asked), marks: freshMarks())
        activity.show(groupName: "Grace Church", songs: songs, index: 0)
        activity.show(groupName: "Grace Church", songs: [], index: 0)
        activity.show(groupName: "Grace Church", songs: songs, index: 0)
        await activity.finishQueuedChanges()
        XCTAssertEqual(asked.calls.filter { $0 == "start" }.count, 2)
    }
}

/// Intent (issue #937): a launch asks nothing of Live Activities unless an earlier run started one that may still be on the Lock Screen.
/// iOS starts an app that has asked for its Live Activities in the background to hand it a push token, and such a start once took the
/// place of a test's own launch, without its arguments.
extension StageActivityTests {
    @MainActor
    func testALaunchAfterRunsThatNeverOpenedStageModeAsksNothingOfLiveActivities() async {
        let marks = freshMarks()
        let asked = Asked()
        let launch = StageActivity(liveActivities: recording(asked), marks: marks)
        launch.endLeftoversAtLaunch()
        await launch.finishQueuedChanges()
        XCTAssertEqual(asked.calls, [])
    }

    @MainActor
    func testALaunchAfterARunStoppedDuringStageModeEndsTheActivityItLeft() async {
        let marks = freshMarks()
        let stopped = StageActivity(liveActivities: recording(Asked()), marks: marks)
        stopped.show(groupName: "Grace Church", songs: songs, index: 0)
        await stopped.finishQueuedChanges()

        let asked = Asked()
        let launch = StageActivity(liveActivities: recording(asked), marks: marks)
        launch.endLeftoversAtLaunch()
        await launch.finishQueuedChanges()
        XCTAssertEqual(asked.calls, ["end all but none"])
    }

    @MainActor
    func testALaunchAfterARunThatClosedStageModeAsksNothingOfLiveActivities() async {
        let marks = freshMarks()
        let closed = StageActivity(liveActivities: recording(Asked()), marks: marks)
        closed.show(groupName: "Grace Church", songs: songs, index: 0)
        await closed.finishQueuedChanges()
        closed.end()
        await closed.finishQueuedChanges()

        let asked = Asked()
        let launch = StageActivity(liveActivities: recording(asked), marks: marks)
        launch.endLeftoversAtLaunch()
        await launch.finishQueuedChanges()
        XCTAssertEqual(asked.calls, [])
    }

    @MainActor
    func testOnlyTheFirstLaunchAfterAStoppedRunAsksForWhatItLeft() async {
        let marks = freshMarks()
        let stopped = StageActivity(liveActivities: recording(Asked()), marks: marks)
        stopped.show(groupName: "Grace Church", songs: songs, index: 0)
        await stopped.finishQueuedChanges()
        let first = StageActivity(liveActivities: recording(Asked()), marks: marks)
        first.endLeftoversAtLaunch()
        await first.finishQueuedChanges()

        let asked = Asked()
        let second = StageActivity(liveActivities: recording(asked), marks: marks)
        second.endLeftoversAtLaunch()
        await second.finishQueuedChanges()
        XCTAssertEqual(asked.calls, [])
    }

    private func freshMarks() -> UserDefaults {
        let name = "StageActivityTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    /// Live Activities that write down what was asked of them; `start` answers an id, as the system does when it shows one.
    @MainActor
    private func recording(_ asked: Asked) -> LiveActivities {
        LiveActivities(
            enabled: {
                asked.calls.append("enabled")
                return true
            },
            start: { _, _ in
                asked.calls.append("start")
                return "activity-\(asked.calls.filter { $0 == "start" }.count)"
            },
            update: { id, _ in await MainActor.run { asked.calls.append("update \(id)") } },
            end: { id in await MainActor.run { asked.calls.append("end \(id)") } },
            endAll: { allBut in await MainActor.run { asked.calls.append("end all but \(allBut ?? "none")") } })
    }
}

@MainActor
private final class Asked {
    var calls: [String] = []
}
