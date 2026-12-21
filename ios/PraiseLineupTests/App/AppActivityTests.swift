import Testing

@testable import PraiseLineup

/// Intent (PLS-1234's UI-launch part, "a Debug-only pl-idle accessibility element lists saves, sync rounds and imports in progress"): the
/// label of `pl-idle` is "idle" only when nothing is saving, syncing or importing, names each thing that is going, and ends with the count of
/// sync rounds that have ended, which `waitUntilIdle` and `waitForSyncRound` in the UI tests read.
struct AppActivityTests {
    @Test func aLaunchWithNothingGoingIsIdle() {
        #expect(AppActivity().readout == "idle rounds=0")
        #expect(AppActivity().isIdle)
    }

    @Test(arguments: [
        (AppActivity(groupsSaving: 2), "busy saves=2 rounds=0"),
        (AppActivity(syncing: true, syncRounds: 3), "busy sync rounds=3"),
        (AppActivity(importing: true), "busy import rounds=0"),
        (AppActivity(groupsSaving: 1, syncing: true, importing: true, syncRounds: 7), "busy saves=1 sync import rounds=7"),
    ])
    func eachThingGoingMakesItBusyAndIsNamed(activity: AppActivity, readout: String) {
        #expect(!activity.isIdle)
        #expect(activity.readout == readout)
    }

    @Test func theRoundsCountReadsBackFromTheLabel() {
        #expect(AppActivity.rounds(inReadout: "busy saves=1 sync rounds=12") == 12)
        #expect(AppActivity.rounds(inReadout: "idle rounds=0") == 0)
        #expect(AppActivity.rounds(inReadout: "Settings") == nil)
    }
}
