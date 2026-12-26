import XCTest

@testable import Domain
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

    private func justMe(starters: Bool = true) -> Store {
        let store = Store(directory: dir)
        store.startJustMe(starterSongs: starters)
        return store
    }

    private func ownSong() -> Song {
        Song(id: "mine-1", title: "Mine", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }

    func testANewJustMePlayerSeesTheCardWithNothingTicked() {
        let store = justMe(starters: false)
        XCTAssertTrue(store.showsGuide)
        XCTAssertEqual(store.guideDoneCount, 0)
        XCTAssertEqual(store.guideSteps, [.chooseSongs, .openSong, .buildSetlist, .playStage])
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
        store.noteSongOpened()
        store.noteStageStarted()
        _ = store.add(ownSong())
        XCTAssertTrue(store.showsGuide, "three of four")
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        XCTAssertFalse(store.showsGuide)
        XCTAssertFalse(store.guideIsHidden, "nothing to bring back")
    }

    /// PLS-1074, the captain's words: "Let the user decide for their first songs, can be from songbook or his uploaded song". Choose your first
    /// songs comes first whether or not the library holds songs; Add a song of your own is no longer a step of its own.
    func testChooseYourFirstSongsComesFirstWithOrWithoutSongsInTheLibrary() {
        for starters in [false, true] {
            let store = justMe(starters: starters)
            XCTAssertEqual(store.songs.isEmpty, !starters)
            XCTAssertEqual(store.guideSteps.first, .chooseSongs, "starters: \(starters)")
            XCTAssertEqual(Set(store.guideSteps), Set(GuideStep.allCases).subtracting([.addSong]), "starters: \(starters)")
        }
    }

    func testHideRemovesTheCardAndShowBringsItBackAfterARelaunch() {
        let store = justMe()
        store.hideGuide()
        XCTAssertFalse(store.showsGuide)
        XCTAssertTrue(store.guideIsHidden)
        let again = Store(directory: dir)
        XCTAssertFalse(again.showsGuide, "hidden is kept on the device")
        again.showGuide()
        XCTAssertTrue(again.showsGuide)
        XCTAssertFalse(again.guideIsHidden)
    }

    func testTheCardIsOnlyForJustMeAndOnlyOpeningASongAsJustMeCounts() {
        let band = Store(directory: dir)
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
        let store = Store(directory: dir)
        XCTAssertTrue(store.showsGuide)
        XCTAssertEqual(store.guideDoneCount, 2)
    }

    // MARK: A group's card (PLS-442)

    /// Intent (PLS-535, answer guide = gone): a finished Getting started stays gone for good, whatever is undone afterwards.
    func testAFinishedJustMeCardStaysGoneWhenAStepIsUndone() {
        let store = justMe()
        store.noteSongOpened()
        store.noteStageStarted()
        _ = store.add(ownSong())
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        XCTAssertFalse(store.showsGuide)
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: []))
        XCTAssertFalse(store.isDone(.buildSetlist))
        XCTAssertFalse(store.showsGuide, "an emptied setlist does not bring the card back")
        XCTAssertFalse(store.guideIsHidden, "nor does Settings offer it")
        XCTAssertFalse(Store(directory: dir).showsGuide, "and it stays gone after a relaunch")
    }

    func testAGuideThatWasFinishedBeforeItWasKeptIsNotedWhenTheStoreLoads() throws {
        let store = justMe()
        store.noteSongOpened()
        store.noteStageStarted()
        _ = store.add(ownSong())
        store.saveSetlist(PersonalSetlist(name: "Friday", songIDs: ["mine-1"]))
        // A store saved before `finished` existed has the steps done and no flag.
        let file = dir.appendingPathComponent("church.json")
        let saved = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(saved.contains(#""finished":true"#))
        try saved.replacingOccurrences(of: #""finished":true,"#, with: "").replacingOccurrences(of: #","finished":true"#, with: "").write(
            to: file, atomically: true, encoding: .utf8)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("finished"))
        XCTAssertEqual(Store(directory: dir).state.guide.finished, true)
    }

    private let churchID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let meID = UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!

    /// A signed-in group with this person in it and, if given, a teammate. `enrolled` is a group started or joined after the card shipped.
    private func group(kind: GroupKind = .church, role: ServerRole = .churchAdmin, teammate: Bool = false, enrolled: Bool = true) -> Store {
        let store = Store(directory: dir)
        let user = UserDTO(id: meID, displayName: "Ruth Jansen", ageConfirmed16: true)
        let church = GroupDTO(id: churchID, name: "Riverside", country: "NL", ccliLicenceNumber: nil, role: role, kind: kind)
        var members = [MemberDTO(userID: meID, displayName: "Ruth Jansen", role: role, teamIDs: [], part: nil)]
        if teammate { members.append(MemberDTO(userID: UUID(), displayName: "Sam Mulder", role: .member, teamIDs: [], part: nil)) }
        if enrolled { store.enrollGuide(group: churchID) }
        store.setAccount(AccountSnapshot(user: user, church: church, members: members))
        return store
    }

    private func groupSong() -> Song {
        Song(id: "g-1", title: "Grace", artist: "Us", key: "G", time: "4/4", bpm: 90, chordPro: "{start_of_verse: Verse 1}\n[G]La [C]la\n{end_of_verse}")
    }

    func testALeaderGetsFiveStepsAndAMemberFourInTheGroupsWords() {
        let church = group()
        XCTAssertEqual(church.groupGuideSteps, [.invite, .addSongs, .choosePlayers, .buildSetlist, .publish])
        let band = group(kind: .band)
        XCTAssertEqual(band.groupGuideSteps, [.invite, .addSongs, .planDate, .buildSetlist, .publish], "a band plans a gig where a church chooses who plays")
        let member = group(kind: .band, role: .member)
        XCTAssertEqual(member.groupGuideSteps, [.seeSchedule, .openSong, .markReady, .playStage])
        XCTAssertEqual(group(role: .member).groupGuideSteps, member.groupGuideSteps, "church and band members share their four")
    }

    func testEachLeaderStepTicksWhenItsFactIsTrue() {
        let store = group()
        XCTAssertEqual(store.groupGuideDoneCount, 0)
        XCTAssertTrue(store.showsGroupGuide)
        XCTAssertTrue(store.add(groupSong()))
        XCTAssertTrue(store.isGroupStepDone(.addSongs), "a song of the group's own")
        let service = store.planDate(kind: .service, date: .now.addingTimeInterval(86_400 * 7), place: "", sets: [], assignments: [:])
        XCTAssertFalse(store.isGroupStepDone(.choosePlayers))
        store.assign(["Keys": "Ruth Jansen"], to: service.id)
        XCTAssertTrue(store.isGroupStepDone(.choosePlayers), "a part is filled")
        XCTAssertFalse(store.isGroupStepDone(.buildSetlist))
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "g-1")]), for: service.id)
        XCTAssertTrue(store.isGroupStepDone(.buildSetlist))
        XCTAssertFalse(store.isGroupStepDone(.publish), "a draft is not published")
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "g-1")]), for: service.id, publish: true)
        XCTAssertFalse(store.isGroupStepDone(.publish), "publishing waits for the server")
        store.serverPublished(service.id)
        XCTAssertTrue(store.isGroupStepDone(.publish))
    }

    func testAFinishedGroupCardStaysGoneWhenTheSetlistGoesBackToDraftOrReadyMarksClear() {
        let store = group(role: .member)
        let service = store.planDate(kind: .service, date: .now.addingTimeInterval(86_400 * 7), place: "", sets: [], assignments: [:])
        store.noteScheduleOpened()
        store.noteSongOpened(inLineup: true)
        store.noteStageStarted()
        XCTAssertTrue(store.add(groupSong()))
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "g-1")]), for: service.id)
        store.setReady(true, for: "g-1")
        XCTAssertFalse(store.showsGroupGuide, "all four steps are done")
        store.setReady(false, for: "g-1")
        XCTAssertFalse(store.isGroupStepDone(.markReady))
        XCTAssertFalse(store.showsGroupGuide, "cleared ready marks do not bring the finished card back")
        XCTAssertFalse(store.groupGuideOffered, "nor does Settings offer it")
    }

    func testInviteTicksOnceTheGroupHasTwoMembers() {
        XCTAssertFalse(group().isGroupStepDone(.invite), "just the person who started it")
        XCTAssertTrue(group(teammate: true).isGroupStepDone(.invite))
    }

    func testABandTicksPlanAGigOnceADateIsPlanned() {
        let band = group(kind: .band)
        XCTAssertFalse(band.isGroupStepDone(.planDate))
        band.planDate(kind: .gig, date: .now.addingTimeInterval(86_400 * 7), place: "De Kroeg", sets: [], assignments: [:])
        XCTAssertTrue(band.isGroupStepDone(.planDate))
    }

    func testStarterAndRemovedSongsDoNotTickAddYourSongs() {
        let store = group()
        XCTAssertFalse(store.isGroupStepDone(.addSongs))
        XCTAssertTrue(store.add(Song(id: "st-1", title: "Starter", artist: "Old", key: "G", time: "4/4", bpm: 90, starter: true, chordPro: "[G]La")))
        XCTAssertFalse(store.isGroupStepDone(.addSongs), "starter songs are not the group's own")
        // Issue #1404: a phone keeps a removed song, hidden, for a date that may play it.
        var removed = groupSong()
        removed.archived = true
        store.mutate { $0.customSongs.append(removed) }
        XCTAssertFalse(store.isGroupStepDone(.addSongs), "nor is a song a leader removed")
    }

    func testAMemberTicksTheirFourWhenTheyHappen() {
        let store = group(role: .member, teammate: true)
        XCTAssertFalse(store.groupHasSetlist)
        store.noteScheduleOpened()
        XCTAssertTrue(store.isGroupStepDone(.seeSchedule))
        store.noteSongOpened(inLineup: false)
        XCTAssertFalse(store.isGroupStepDone(.openSong), "a song opened from the Library is not a setlist song")
        store.noteSongOpened(inLineup: true)
        XCTAssertTrue(store.isGroupStepDone(.openSong))
        XCTAssertFalse(store.isGroupStepDone(.markReady))
        store.setReady(true, for: "g-1")
        XCTAssertTrue(store.isGroupStepDone(.markReady))
        store.noteStageStarted()
        XCTAssertTrue(store.isGroupStepDone(.playStage))
        XCTAssertFalse(store.showsGroupGuide, "the card leaves by itself once every step is done")
        XCTAssertFalse(store.groupGuideOffered, "nothing to bring back")
    }

    func testAGroupFromBeforeTheCardShippedShowsNothingUntilSettingsTurnsItOn() {
        let store = group(enrolled: false)
        XCTAssertFalse(store.showsGroupGuide)
        XCTAssertTrue(store.groupGuideOffered, "Settings has the row")
        store.noteScheduleOpened()
        XCTAssertFalse(store.isGroupStepDone(.seeSchedule), "nothing is noted while the card is off")
        store.showGroupGuide()
        XCTAssertTrue(store.showsGroupGuide)
        XCTAssertFalse(store.groupGuideOffered)
    }

    func testHideIsPerGroupKeptAcrossARelaunchAndSettingsBringsItBack() {
        let store = group()
        store.hideGroupGuide()
        XCTAssertFalse(store.showsGroupGuide)
        XCTAssertTrue(store.groupGuideOffered)
        let again = Store(directory: dir)
        XCTAssertFalse(again.showsGroupGuide, "hidden is kept on the device")
        again.showGroupGuide()
        XCTAssertTrue(again.showsGroupGuide)
    }

    func testEachGroupKeepsItsOwnStateWhileAnotherIsOpen() {
        let store = group(role: .member, teammate: true)
        store.noteScheduleOpened()
        let otherID = UUID()
        store.enrollGuide(group: otherID)
        let user = UserDTO(id: meID, displayName: "Ruth Jansen", ageConfirmed16: true)
        let other = GroupDTO(id: otherID, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .member, kind: .band)
        store.setAccount(AccountSnapshot(user: user, church: other, members: []))
        XCTAssertFalse(store.isGroupStepDone(.seeSchedule), "the other group has not opened its Schedule")
        store.open(group: churchID)
        XCTAssertTrue(store.isGroupStepDone(.seeSchedule), "the first group's note came back with it")
    }

    func testAGroupThatLeavesTheDeviceTakesItsCardStateWithIt() {
        let store = group(teammate: true)
        store.hideGroupGuide()
        store.removeGroup(churchID)
        XCTAssertNil(store.state.groupGuide[churchID.uuidString])
    }

    func testAParkedGroupTheServerDropsTakesItsCardStateWithIt() {
        let store = group(role: .member, teammate: true)
        store.hideGroupGuide()
        let otherID = UUID()
        store.enrollGuide(group: otherID)
        let user = UserDTO(id: meID, displayName: "Ruth Jansen", ageConfirmed16: true)
        let other = GroupDTO(id: otherID, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .member, kind: .band)
        store.setAccount(AccountSnapshot(user: user, church: other, members: []))
        XCTAssertNotNil(store.state.groupGuide[churchID.uuidString], "parked, its card state stays")
        store.reconcileGroups([other])
        XCTAssertNil(store.state.groupGuide[churchID.uuidString], "removed from the group while it was parked")
        XCTAssertNotNil(store.state.groupGuide[otherID.uuidString], "the open group keeps its own")
        store.enrollGuide(group: churchID)
        XCTAssertNil(store.state.groupGuide[churchID.uuidString]?.hidden, "a rejoin starts the card afresh")
    }

    func testTheJustMeCardIsUnchangedAndShowsNoGroupCard() {
        let store = justMe()
        XCTAssertTrue(store.showsGuide)
        XCTAssertFalse(store.showsGroupGuide)
        XCTAssertFalse(store.groupGuideOffered)
        store.noteScheduleOpened()
        XCTAssertTrue(store.state.groupGuide.isEmpty, "nothing is noted for a Just me player")
    }

    func testTheSampleGroupShowsNoCardWithoutALaunchArgument() {
        let sample = Store(directory: dir)
        XCTAssertFalse(sample.showsGroupGuide)
        XCTAssertFalse(sample.groupGuideOffered, "so Settings and the approved pictures stay as they were")
    }
}
