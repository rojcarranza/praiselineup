// `RefusedSaveTests` (what stays on the phone when the server refuses a change: a new date or song is marked Not sent with the reason until it is
// sent again or deleted, and a post whose removal is refused shows again)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issues #1510 and #1511): a refusal left the phone showing something the server does not hold, with nothing on the screen to say so.
@MainActor
final class RefusedSaveTests: SyncTestCase {
    private let why = "Your role cannot do this"
    private let morning = ISO8601DateFormatter().date(from: "2036-12-28T09:00:00Z")!
    private let made = "AAAAAAAA-0000-4000-8000-000000000001"
    private var refusal: (Data) -> (Int, String) { { [why] _ in (403, #"{"error":true,"reason":"\#(why)"}"#) } }
    private var newDate: String { "POST churches/\(church)/sundays" }
    private var newSong: String { "POST churches/\(church)/songs" }

    private func planned(_ store: Store, _ engine: SyncEngine) async -> String {
        SyncStub.routes[newDate] = refusal
        let date = store.planDate(kind: .service, date: morning, place: "Chapel", sets: [], assignments: ["Keys": key(other)])
        await engine.syncNow()
        return date.id
    }

    func testARefusedNewDateSaysWhyAndIsMarkedInEveryList() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        let date = await planned(store, engine)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.refusal(ofDate: date), why)
        XCTAssertNil(store.refusal(ofDate: sunday), "a date the server holds is not marked")
        XCTAssertEqual(store.lineupDates().filter(\.refused).map(\.date.id), [date], "Home and Calendar")
        XCTAssertEqual(Store(directory: dir).refusal(ofDate: date), why, "after a relaunch too")
    }

    /// A setlist put together before the date was sent is what sends the date first.
    func testANewDateRefusedThroughItsSetlistIsMarkedToo() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        SyncStub.routes[newDate] = refusal
        let date = store.planDate(kind: .service, date: morning, place: "Chapel", sets: [], assignments: [:]).id
        store.saveLineup(Lineup(entries: [LineupEntry(songID: song)]), for: date)
        await engine.syncNow()
        XCTAssertEqual(store.refusal(ofDate: date), why)
    }

    /// Intent (found by the random orders of proofs/cases/R28.sh): what a person keeps for themselves and changes while they are out of the
    /// group is on the server once they are in it again. The server has no such group for them meanwhile (404), which is no refusal.
    func testAMarkMadeWhileOutOfTheGroupGoesOnceThePersonIsInItAgain() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        let (changes, save) = ("GET churches/\(church)/changes", "PUT churches/\(church)/songs/\(song)/prefs")
        let read = SyncStub.routes[changes]
        for route in [changes, save] { SyncStub.routes[route] = { _ in (404, #"{"error":true,"reason":"Not Found"}"#) } }
        store.setProgress(.learning, for: song)
        await engine.syncLight()
        XCTAssertEqual(store.outbox, [.prefs(song)])
        XCTAssertNil(store.lastRefusal)

        SyncStub.routes[changes] = read
        SyncStub.routes[save] = { [song] _ in
            (200, #"{"songID":"\#(song)","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true,"progress":"learning"}"#)
        }
        let sent = await requests { await engine.syncLight() }
        XCTAssertEqual(sent.filter { $0 == save }, [save])
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.prefs(song).progress, .learning)
    }

    func testARefusedDateLosesItsMarkOnceItIsSentAgain() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        let date = await planned(store, engine)
        SyncStub.routes[newDate] = { [made] body in (200, storedSunday(from: body, id: made)) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(made)"] = { [made, team] body in (200, storedSunday(from: body, id: made, teamID: team)) }
        store.updateDate(date, kind: .service, date: morning, place: "Main hall", sets: [])
        XCTAssertNil(store.refusal(ofDate: date), "it waits to be sent")
        await engine.syncNow()
        XCTAssertEqual(store.service(made)?.place, "Main hall")
        XCTAssertNil(store.refusal(ofDate: made))
        XCTAssertFalse(store.lineupDates().contains(where: \.refused))
    }

    /// The answer to the first send was lost, so the server had the date all along: another leader published it and gave its keys to somebody
    /// while this phone still marked its own copy. Sent again, the two are one date, with the part it has now.
    func testADateSentAgainKeepsThePartATeammateGaveOnTheServersCopy() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        SyncStub.routes[newDate] = refusal
        let date = store.planDate(kind: .service, date: morning, place: "Chapel", sets: [], assignments: [:]).id
        SyncStub.routes["GET churches/\(church)/sundays"] = { [made, team, morning, other] _ in
            (200, "[\(serverDate(made, team: team, at: morning, parts: [(other, "Keys")], place: "Chapel"))]")
        }
        await engine.syncNow()
        XCTAssertEqual(store.state.services?.count, 2, "the marked date and the server's copy of it")
        SyncStub.routes[newDate] = { [made, team, morning] _ in (200, serverDate(made, team: team, at: morning, place: "Chapel", published: false)) }
        store.updateDate(date, kind: .service, date: morning, place: "Chapel", sets: [])
        await engine.syncLight()
        XCTAssertEqual(store.state.services?.map(\.id), [made])
        XCTAssertEqual(store.service(made)?.assignments["Keys"], key(other))
    }

    /// The person may have lost the role that planned it, so the delete cannot need that role, and the server has nothing to delete.
    func testAMemberDeletesARefusedDateFromThisPhoneAlone() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        let date = await planned(store, engine)
        store.mutate { $0.account?.church?.role = .member }
        store.removeService(date)
        let sent = await requests { await engine.syncNow() }
        XCTAssertNil(store.service(date))
        XCTAssertNil(store.refusal(ofDate: date))
        XCTAssertFalse(sent.contains { $0.hasPrefix("DELETE") }, "\(sent)")
        XCTAssertNil(store.state.sync?.firstSaves[date], "nothing of it stays")
    }

    /// An app from before refusals were kept forgot the first save of a refused date. The date still stood on the phone, and once its person was no
    /// leader any more they had no way to delete it (issue #1572 is the same for an event).
    func testADateRefusedByAnEarlierAppIsMarkedAndItsPersonDeletesIt() async {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        let date = await planned(store, engine)
        store.mutate {
            $0.sync?.firstSave(.dropped, for: date)
            $0.account?.church?.role = .member
        }
        let updated = Store(directory: dir)
        XCTAssertEqual(updated.refusal(ofDate: date), "", "marked Not sent; that app did not keep the server's words")
        XCTAssertNil(updated.refusal(ofDate: sunday), "a date the server holds is not marked")
        updated.removeService(date)
        XCTAssertNil(updated.service(date))
        XCTAssertEqual(updated.outbox, [])
        XCTAssertNil(Store(directory: dir).service(date))
    }

    /// The group may be closed when the app is updated, and Home lists its dates all the same.
    func testADateRefusedByAnEarlierAppIsMarkedWhileItsGroupIsClosed() async throws {
        let (store, account, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        let date = await planned(store, engine)
        store.mutate { $0.sync?.firstSave(.dropped, for: date) }
        try await openABand(store, account)
        XCTAssertEqual(Store(directory: dir).lineupDates().filter(\.refused).map(\.date.id), [date])
    }

    private let hymn = Song(
        id: "local-hymn", title: "Abide with Me", artist: "Henry Francis Lyte", key: "Eb", time: "4/4", bpm: 70, chordPro: "[Eb]Abide with me")

    func testARefusedNewSongIsMarkedUntilItIsSentAgain() async throws {
        let (store, _, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        SyncStub.routes[newSong] = refusal
        XCTAssertTrue(store.add(hymn))
        await engine.syncNow()
        XCTAssertEqual(store.refusal(ofSong: hymn.id), why)
        XCTAssertNil(store.refusal(ofSong: song), "a song the server holds is not marked")
        SyncStub.routes[newSong] = { [made] body in (200, storedSong(from: body, id: made)) }
        store.enqueue(.song(hymn.id))
        await engine.syncNow()
        XCTAssertNotNil(store.song(made))
        XCTAssertNil(store.refusal(ofSong: made))
    }

    /// Library lists the songs of every group, so it has to know of a refusal in a group that is not open.
    func testARefusedNewSongKeepsItsMarkWhileAnotherGroupIsOpen() async throws {
        let (store, account, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        SyncStub.routes[newSong] = refusal
        XCTAssertTrue(store.add(hymn))
        await engine.syncNow()
        try await openABand(store, account)
        XCTAssertEqual(Set(store.library.songs(in: "All").map(\.song.id)), [song, hymn.id])
        XCTAssertEqual(store.refusal(ofSong: hymn.id), why)
        XCTAssertNil(store.refusal(ofSong: song), "a song the server holds is not marked")
    }

    private let post = "DDDDDDDD-0000-4000-8000-000000000001"

    private func feedWithOnePost() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(role: "leader")
        let row =
            #"{"pinned":false,"praying":0,"authorID":"\#(other)","authorName":"Daniel Bakker","teamID":"\#(team)","kind":"post","id":"\#(post)","prayingByMe":false,"body":"Selling my amp","keep":false,"createdAt":"2026-10-30T10:55:56Z"}"#
        SyncStub.routes["GET churches/\(church)/teams/\(team)/posts"] = { _ in (200, "[\(row)]") }
        await engine.syncNow()
        return (store, engine)
    }

    /// R29: "Once a phone has read a team's feed and has nothing waiting to send, it shows the posts the server holds." (issue #1511)
    func testAPostWhoseRemovalIsRefusedShowsAgain() async {
        let (store, engine) = await feedWithOnePost()
        SyncStub.routes["DELETE churches/\(church)/posts/\(post)"] = refusal
        store.remove(post)
        XCTAssertEqual(store.feed().map(\.id), [], "it leaves the feed at once")
        await engine.syncNow()
        XCTAssertEqual(store.feed().map(\.id), [post])
        XCTAssertEqual(store.lastRefusal, why)
    }

    /// Somebody else removed it first, which is what this person asked for.
    func testRemovingAPostThatIsAlreadyGoneIsNoRefusal() async {
        let (store, engine) = await feedWithOnePost()
        store.remove(post)
        SyncStub.routes["GET churches/\(church)/teams/\(team)/posts"] = { _ in (200, "[]") }
        await engine.syncNow()
        XCTAssertEqual(store.feed().map(\.id), [])
        XCTAssertNil(store.lastRefusal)
    }
}
