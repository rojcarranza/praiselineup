import XCTest
@testable import PraiseLineup

/// Intent (PLS-435, the captain: "i think we need to have like a guide on how to use the app like other apps like guiding how to navigate and
/// build list", answered "A. A Getting started card on Practice, with four steps that tick themselves"): when each step ticks, when the
/// card shows, and that Hide and the Settings row bring it and take it away.
@MainActor
final class GettingStartedTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-guide-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func justMe(starters: Bool = true) -> ChurchStore {
        let store = ChurchStore(directory: dir)
        store.startJustMe(starterSongs: starters)
        return store
    }

    private func ownSong() -> Song {
        Song(id: "mine-1", title: "Mine", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }

    func testANewJustMePlayerSeesTheCardWithNothingTicked() {
        let store = justMe()
        XCTAssertTrue(store.showsGuide)
        XCTAssertEqual(store.guideDoneCount, 0)
        XCTAssertEqual(store.guideSteps, [.openSong, .addSong, .buildSetlist, .playStage])
    }

    func testEachStepTicksWhenItHappens() {
        let store = justMe()
        store.noteSongOpened()
        XCTAssertTrue(store.isDone(.openSong))
        XCTAssertTrue(store.add(ownSong()))
        XCTAssertTrue(store.isDone(.addSong), "a song of their own")
        XCTAssertFalse(store.isDone(.buildSetlist))
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        XCTAssertTrue(store.isDone(.buildSetlist), "the setlist has a song")
        XCTAssertFalse(store.isDone(.playStage))
        store.noteStageStarted()
        XCTAssertTrue(store.isDone(.playStage))
        XCTAssertEqual(store.guideDoneCount, 4)
    }

    func testAnEmptySetlistAndABundledStarterDoNotTickTheirSteps() {
        let store = justMe()
        store.saveSetlist(PersonalSetlist(name: "Empty", songIDs: []))
        XCTAssertFalse(store.isDone(.buildSetlist))
        XCTAssertFalse(store.isDone(.addSong), "starter songs are not songs of their own")
    }

    func testTheCardLeavesByItselfWhenAllFourAreDone() {
        let store = justMe()
        store.noteSongOpened(); store.noteStageStarted()
        _ = store.add(ownSong())
        XCTAssertTrue(store.showsGuide, "three of four")
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        XCTAssertFalse(store.showsGuide)
        XCTAssertFalse(store.guideIsHidden, "nothing to bring back")
    }

    func testAddASongComesFirstWithNoSongsInTheLibrary() {
        let store = justMe(starters: false)
        XCTAssertTrue(store.songs.isEmpty)
        XCTAssertEqual(store.guideSteps.first, .addSong)
        XCTAssertEqual(Set(store.guideSteps), Set(GuideStep.allCases))
    }

    func testHideRemovesTheCardAndShowBringsItBackAfterARelaunch() {
        let store = justMe()
        store.hideGuide()
        XCTAssertFalse(store.showsGuide)
        XCTAssertTrue(store.guideIsHidden)
        let again = ChurchStore(directory: dir)
        XCTAssertFalse(again.showsGuide, "hidden is kept on the device")
        again.showGuide()
        XCTAssertTrue(again.showsGuide)
        XCTAssertFalse(again.guideIsHidden)
    }

    func testTheCardIsOnlyForJustMeAndOnlyOpeningASongAsJustMeCounts() {
        let band = ChurchStore(directory: dir)
        band.noteSongOpened()
        XCTAssertFalse(band.showsGuide, "no card for a group")
        XCTAssertFalse(band.isDone(.openSong), "a song opened outside Just me is not noted")
    }

    func testAnExistingJustMeInstallSeesItWithItsFinishedStepsTicked() throws {
        // A store saved before the card existed has no `guide`; its own song and setlist tick their steps.
        let before = justMe()
        _ = before.add(ownSong())
        before.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("church.json"))) as! [String: Any]
        json["guide"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: dir.appendingPathComponent("church.json"))
        let store = ChurchStore(directory: dir)
        XCTAssertTrue(store.showsGuide)
        XCTAssertEqual(store.guideDoneCount, 2)
    }
}
