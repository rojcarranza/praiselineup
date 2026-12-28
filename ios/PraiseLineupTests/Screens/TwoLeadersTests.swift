import XCTest

@testable import PraiseLineup

/// Intent (proofs/tla/FollowTheLeader.tla, issues #1353 and #1355): the leader who tapped Lead the team last keeps the lead
/// when a turn or a tap that waited on the other phone arrives late, and two phones do not both say they lead once both heard from the
/// server. A tap that is slow on its way counts as made later, so it can take the lead. The other rule two leaders share, that an exit ends
/// only its own set (#1354), is the server's to hold: the app sends the same end it did before.
@MainActor
final class TwoLeadersTests: SyncTestCase {
    private let songs = ["holy", "amazing", "oceans", "grace"]

    private func here(_ run: StageSession) -> LivePosition { LivePosition(songID: songs[run.index], index: run.index, page: run.page) }

    /// Anna leads from the first song; Ben has opened the same date and follows her.
    private func twoLeaders(
        annaNow: @escaping @MainActor () -> ContinuousClock.Instant = { .now }
    ) async -> (
        anna: LeaderFollow, annasPhone: LiveServer.Phone, annasRun: StageSession, ben: LeaderFollow, bensPhone: LiveServer.Phone, bensRun: StageSession
    ) {
        let server = LiveServer()
        let annasPhone = server.phone()
        let bensPhone = server.phone()
        let anna = LeaderFollow(role: .leader, link: annasPhone, interval: .milliseconds(20), now: annaNow)
        let ben = LeaderFollow(role: .leader, link: bensPhone, interval: .milliseconds(20))
        let annasRun = StageSession(count: 4)
        let bensRun = StageSession(count: 4)
        await anna.pollOnce(annasRun, songIDs: songs)
        await anna.settled()
        await ben.pollOnce(bensRun, songIDs: songs)
        XCTAssertTrue(anna.isLeadingLive)
        XCTAssertTrue(ben.following)
        return (anna, annasPhone, annasRun, ben, bensPhone, bensRun)
    }

    func testAPageTurnThatWaitedForTheNetworkDoesNotTakeTheLeadBack() async {
        let (anna, annasPhone, annasRun, ben, bensPhone, bensRun) = await twoLeaders()
        annasPhone.offline = true
        annasRun.go(to: 1)
        anna.turned(here(annasRun))
        ben.takeLead(session: bensRun, songIDs: songs)
        await ben.settled()

        annasPhone.offline = false
        await anna.settled()
        await ben.pollOnce(bensRun, songIDs: songs)
        XCTAssertTrue(ben.isLeadingLive, "Ben still leads: Anna's turn is older than his tap")
        XCTAssertEqual(bensPhone.position?.index, 0, "and the team stays on Ben's song")
        XCTAssertTrue(anna.following, "Anna's phone, turned away, follows him")
        await anna.pollOnce(annasRun, songIDs: songs)
        XCTAssertEqual(annasRun.index, 0, "to his song")
    }

    func testTwoLeadersOnTheSamePageNeverBothReadLeading() async {
        let (anna, _, annasRun, ben, _, bensRun) = await twoLeaders()
        ben.takeLead(session: bensRun, songIDs: songs)
        await ben.settled()
        for _ in 0..<3 {
            await anna.pollOnce(annasRun, songIDs: songs)
            await ben.pollOnce(bensRun, songIDs: songs)
        }
        XCTAssertTrue(ben.isLeadingLive)
        XCTAssertFalse(anna.isLeadingLive, "Anna's phone follows Ben")
    }

    func testALeaderStopsLeadingWhenTheNewLeaderIsOnASongTheirPhoneDoesNotHave() async {
        let (anna, _, annasRun, _, bensPhone, _) = await twoLeaders()
        bensPhone.position = LivePosition(songID: "added-since", index: 4, page: 0)
        await anna.pollOnce(annasRun, songIDs: songs)
        XCTAssertFalse(anna.isLeadingLive)
        XCTAssertEqual(annasRun.index, 0, "there is no song to move to")
    }

    /// The server's part (refusing a tap older than the holder's lead) rests on the age the app sends.
    func testATapThatWaitedForTheNetworkDoesNotTakeTheLeadFromALaterTap() async {
        nonisolated(unsafe) var later = Duration.zero
        let (anna, annasPhone, annasRun, ben, bensPhone, bensRun) = await twoLeaders(annaNow: { ContinuousClock.now + later })
        ben.takeLead(session: bensRun, songIDs: songs)
        await ben.settled()
        await anna.pollOnce(annasRun, songIDs: songs)

        annasPhone.offline = true
        annasRun.go(to: 2)
        anna.takeLead(session: annasRun, songIDs: songs)
        // Ninety seconds pass for Anna's phone, and Ben taps after hers, having followed someone else meanwhile.
        later = .seconds(90)
        bensPhone.position = LivePosition(songID: "amazing", index: 1, page: 0)
        await ben.pollOnce(bensRun, songIDs: songs)
        ben.takeLead(session: bensRun, songIDs: songs)
        await ben.settled()

        annasPhone.offline = false
        await anna.settled()
        XCTAssertEqual(bensPhone.position?.index, 1, "the later tap keeps the lead")
        XCTAssertTrue(anna.following)
    }

    func testATapCarriesItsAgeUntilTheServerHasItAndLaterTurnsDoNot() async {
        let server = LiveServer()
        let phone = server.phone()
        phone.position = LivePosition(songID: "holy", index: 0, page: 0)
        let start = ContinuousClock.now
        nonisolated(unsafe) var clock = start
        let follow = LeaderFollow(role: .leader, link: phone, interval: .milliseconds(5), now: { clock })
        let run = StageSession(count: 4)
        await follow.pollOnce(run, songIDs: songs)
        phone.offline = true
        follow.takeLead(session: run, songIDs: songs)
        clock = start + .seconds(30)
        phone.offline = false
        await follow.settled()
        run.go(to: 1)
        follow.turned(here(run))
        await follow.settled()
        XCTAssertEqual(phone.leads, [.tap(age: 30), .turn])
    }
}
