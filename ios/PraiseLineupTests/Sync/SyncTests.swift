// `SyncTests` (outbox order, offline and relaunch, conflict, refusal, ids, a session the server ends, against the
// live server's answer shapes; a drawing sent as a song note and back on the same person's other device, shared by a
// leader and seen by a teammate until unshared, made again on the lineup song when its note named none, kept on the
// device for a hymn the server has not heard of until a lineup saves it, taken over after a lost answer, and a queued
// drawing winning over the server's older copy)

import PencilKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (captain's backend plan, piece 6): the app reads and writes through an offline store with an outbox, and fetches on launch,
/// return, pull-to-refresh and push. A change made offline arrives later; a stale song edit asks "your version or theirs" and keeps
/// both. The server is replaced by answers in the shapes the live test server gave on 30 October 2026 (checked with curl, saved in
/// the task's evidence); the live round trip with two people is `SyncLiveTests`.
@MainActor
final class SyncTests: SyncTestCase {
    // MARK: Fetching

    func testAPullBuildsTheSundayItsLineupAndTheSongFromTheServersAnswer() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.song(song)?.title, "Holy")
        XCTAssertEqual(store.song(song)?.bpm, 92)
        let service = store.nextDate
        XCTAssertEqual(service.id, sunday)
        XCTAssertEqual(service.lineup, .published)
        XCTAssertEqual(service.assignments["Keys"], key(other), "Daniel, by his account")
        let lineup = store.lineup(for: sunday)
        XCTAssertEqual(lineup.entries.map(\.songID), [song])
        XCTAssertEqual(lineup.entries.first?.lineupSongID, lineupSong)
        XCTAssertEqual(lineup.entries.first?.bpm, 80, "the lineup's own tempo differs from the song's 92")
        XCTAssertEqual(lineup.entries.first?.key, "D", "the lineup keeps its key also where it is the song's own")
        XCTAssertEqual(lineup.scriptNote, "Pray first")
        XCTAssertEqual(lineup.link, "https://x.org")
        XCTAssertEqual(store.lineupSongs(for: sunday).first?.bpm, 80)
        XCTAssertEqual(store.outbox, [])
        XCTAssertNotNil(store.lastSyncedAt)
        XCTAssertEqual(store.since, ISO8601DateFormatter().date(from: "2026-10-30T10:55:54Z"))
    }

    // Intent (PLS-85, piece three): someone with no app is named on the Schedule and This Sunday from the server's answer, is offered
    // beside the members when a leader assigns, and goes back to the server as a person, never as a member. The answers are in the shapes
    // the backend's `ChangesDTO` and `RoleAssignment` encode (piece two, merged).

    func testAPersonWithoutTheAppIsNamedOnTheSundayAndOfferedBesideTheMembersButIsNotATeammate() async {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.assignments["Keys"], "Maya Keys")
        XCTAssertEqual(store.nextDate.assignments["Drums"], key(other))
        XCTAssertEqual(store.assignablePeople.map(\.name), ["Anna Probe", "Daniel Bakker", "Maya Keys", "Sam Drums"])
        XCTAssertEqual(store.people.map(\.name), ["Anna Probe", "Daniel Bakker"], "the teammates ready count never includes them")
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Sam Drums"])
    }

    func testAssigningAPersonWithoutTheAppSendsThemAsAPersonAndRemovingThemFreesComingDates() async {
        let (store, account, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[],"people":[]}"#)
        }
        let dateList = "GET churches/\(church)/sundays"
        var sent: [[String: String]] = []
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent = json["roles"] as! [[String: String]]
            SyncStub.routes[dateList] = { _ in (200, "[\(self.dateWithPeople(keys: (self.sam, "Sam Drums")))]") }
            return (200, "{}")
        }
        store.assign(["Keys": "Sam Drums", "Drums": key(other)], to: sunday)
        await engine.syncNow()
        XCTAssertEqual(
            Set(sent.map { $0["roleName"]! + ":" + ($0["personID"] ?? "-") + ":" + ($0["userID"] ?? "-") }),
            ["Keys:\(sam):-", "Drums:-:\(other)"], "a person goes by personID, a member by userID")

        SyncStub.routes["DELETE churches/\(church)/people/\(sam)"] = { _ in
            SyncStub.routes[dateList] = { _ in (200, "[\(self.dateWithPeople(keys: nil))]") }
            return (204, "")
        }
        let removed = await account.remove(store.peopleWithoutApp.first { $0.displayName == "Sam Drums" }!)
        XCTAssertTrue(removed, account.failure ?? "")
        XCTAssertNil(store.nextDate.assignments["Keys"], "coming dates are free again")
        XCTAssertEqual(store.nextDate.assignments["Drums"], key(other))
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys"])
    }

    /// Intent (PLS-85, PLS-587): a person without the app whom the server linked to a member keeps their part when a leader's save goes
    /// out before this phone has read the date again, which names the member by account: the save names that member.
    func testASaveSendsTheMemberAPersonWithoutTheAppWasLinkedToBeforeTheDateIsReadAgain() async {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        var sent: [[String: String]] = []
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent = json["roles"] as! [[String: String]]
            return (200, "{}")
        }
        store.assign(["Keys": "Maya Keys", "Drums": key(other), "Vocals": key(me)], to: sunday)
        store.applyPerson(PersonDTO(id: UUID(uuidString: maya)!, displayName: "Maya Keys", userID: UUID(uuidString: other)!))
        await engine.syncNow()

        XCTAssertEqual(
            Set(sent.map { $0["roleName"]! + ":" + ($0["personID"] ?? "-") + ":" + ($0["userID"] ?? "-") }),
            ["Keys:-:\(other)", "Drums:-:\(other)", "Vocals:-:\(me)"], "Maya's keys go to the member she is now")
    }

    /// Intent: "a person without the app who is added to a group is made once on the server, however often the phone sends the add". The first
    /// add reaches the server and its answer is lost, so the leader taps Add again, before and after a sync has brought the person.
    func testAPersonAddedAgainAfterALostAnswerIsMadeOnce() async {
        for syncsBetween in [false, true] {
            stubChurch(changes: changesWithPeople())
            let (store, account, engine) = await device(at: dir.appendingPathComponent("\(syncsBetween)", isDirectory: true))
            await engine.syncNow()
            nonisolated(unsafe) var made: [String] = []
            nonisolated(unsafe) var isAnswered = false
            func json(_ n: Int) -> String {
                #"{"id":"5E1B7A3C-0000-4000-8000-0000000000B\#(n)","displayName":"Noor Bakker","updatedAt":"2026-10-30T10:58:56Z"}"#
            }
            SyncStub.routes["GET churches/\(church)/people"] = { _ in (200, "[\(made.indices.map(json).joined(separator: ","))]") }
            SyncStub.routes["POST churches/\(church)/people"] = { _ in
                made.append("Noor Bakker")
                return isAnswered ? (200, json(made.count - 1)) : (503, #"{"error":true,"reason":"No answer"}"#)
            }
            let first = await account.addPerson(named: "Noor Bakker")
            XCTAssertFalse(first)
            isAnswered = true
            if syncsBetween { await engine.syncNow() }
            let again = await account.addPerson(named: "Noor Bakker")
            XCTAssertTrue(again, "the sheet closes")
            XCTAssertEqual(made.count, 1)
            XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Noor Bakker", "Sam Drums"])
        }
    }

    /// Intent: "a repeated add of a person without the app is known by a key the phone sends, not by the name, so the server makes them once
    /// also when another leader renamed them or linked them to a member before the add was sent again". The server here keeps one person for
    /// each key, as the real one does (its `PeopleTests`).
    func testAPersonAnotherLeaderRenamedOrLinkedBeforeTheAddWasSentAgainIsMadeOnce() async throws {
        for change in [#""displayName":"Noor de Vries""#, #""displayName":"Noor Bakker","userID":"\#(other)""#] {
            stubChurch(changes: changesWithPeople())
            let (_, account, engine) = await device(at: dir.appendingPathComponent(UUID().uuidString, isDirectory: true))
            await engine.syncNow()
            nonisolated(unsafe) var made: [(key: String?, words: String)] = []
            nonisolated(unsafe) var isAnswered = false
            func json(_ n: Int) -> String {
                #"{"id":"5E1B7A3C-0000-4000-8000-0000000000B\#(n)",\#(made[n].words),"updatedAt":"2026-10-30T10:58:56Z"}"#
            }
            SyncStub.routes["GET churches/\(church)/people"] = { _ in (200, "[\(made.indices.map(json).joined(separator: ","))]") }
            SyncStub.routes["POST churches/\(church)/people"] = { body in
                let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
                let key = sent["clientID"] as? String
                let there = made.firstIndex { key != nil && $0.key == key }
                if there == nil { made.append((key, #""displayName":"\#(sent["displayName"]!)""#)) }
                return isAnswered ? (200, json(there ?? made.count - 1)) : (503, #"{"error":true,"reason":"No answer"}"#)
            }
            let first = await account.addPerson(named: "Noor Bakker")
            XCTAssertFalse(first)
            made[0].words = change
            isAnswered = true
            let again = await account.addPerson(named: "Noor Bakker")
            XCTAssertTrue(again, "the sheet closes")
            XCTAssertEqual(made.count, 1, change)

            // The add is over, so the next one of that name is for somebody else.
            let another = await account.addPerson(named: "Noor Bakker")
            XCTAssertTrue(another)
            XCTAssertEqual(made.count, 2, change)
        }
    }

    // Intent (PLS-165, issue #156): the server frees a removed person's dates only until they start (`serviceAt >= now`), and a date
    // that has started keeps the name like a past one. The leader's phone draws the same line, so a removal after this morning's
    // service started leaves the name on it, as every other phone shows it.
    func testRemovingAPersonFreesADateUntilItStartsAndAStartedServiceKeepsTheName() async throws {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        let start = try XCTUnwrap(store.service(sunday)?.date)
        var beforeStart = store.state
        var afterStart = store.state
        beforeStart.clearAssignments(of: "Maya Keys", now: start.addingTimeInterval(-60))
        afterStart.clearAssignments(of: "Maya Keys", now: start.addingTimeInterval(60))
        XCTAssertNil(beforeStart.services?.first { $0.id == sunday }?.assignments["Keys"], "a minute before it starts, the date is still coming")
        XCTAssertEqual(afterStart.services?.first { $0.id == sunday }?.assignments["Keys"], "Maya Keys", "a minute after it starts, it keeps the name")
    }

    func testTheNextPullAsksOnlyForWhatChangedSinceTheLastServerTime() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.contains { $0.key == "GET churches/\(church)/changes" && $0.query == "since=2026-10-30T10:55:54Z" })
    }

    // Intent (cost plan PLSB-8, piece 2): the half-minute round sends the queue and asks only for changes; the full refresh adds the
    // members, groups, starter songs, feed and blocks (and for a leader the unavailable list and the open reports), and runs when asked and every 5 minutes. Away dates (PLS-327) join the full refresh.
    // A church's full refresh also reads its licensed catalog whatever the switch says (issue #946), so a date's catalog song still plays on a new phone.
    func testTheHalfMinuteRoundAsksOnlyForChangesAndAFullRefreshAddsTheRest() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        let cheap = await requests { await engine.syncLight() }
        XCTAssertEqual(cheap, ["GET churches/\(church)/changes"])
        let full = await requests { await engine.syncNow() }
        XCTAssertEqual(
            Set(full),
            [
                "GET churches", "GET churches/\(church)/members", "GET churches/\(church)/changes", "GET starter-songs",
                "GET churches/\(church)/teams/\(team)/posts", "GET blocks",
                "GET churches/\(church)/sundays/\(sunday)/unavailable", "GET churches/\(church)/reports",
                "GET me/away", "GET churches/\(church)/away",
                "GET churches/\(church)/catalog-songs",
                "GET churches/\(church)/sundays", "GET churches/\(church)/events",
            ],  // the date list, which reading the members makes due, and the one-time read of events, asked again while this stub answers 404
            "a leader's full refresh also reads who cannot make the published date, the open reports (PLS-352) and who marked days away")
    }

    func testReturningToTheAppRefreshesInFullThenRunsLightRoundsUntilFiveMinutesHavePassed() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        engine.fullInterval = .seconds(3600)
        let (changes, fulls) = await loop(engine, rounds: 3)
        XCTAssertEqual(changes, 3)
        XCTAssertEqual(fulls, 1, "a full refresh moments ago does not skip the one on return, and the rounds after it are light")
    }

    func testOnceFiveMinutesHavePassedTheLoopRefreshesInFull() async {
        let (_, _, engine) = await signedIn()
        engine.fullInterval = .zero
        let (changes, fulls) = await loop(engine, rounds: 3)
        XCTAssertEqual(changes, 3)
        XCTAssertEqual(fulls, changes)
    }

    func testAnEditStillGoesUpWithinTheLightRound() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes["PUT churches/\(church)/parts"] = { _ in (200, "{}") }
        store.enqueue(.parts)
        let keys = await requests { await engine.syncLight() }
        XCTAssertEqual(keys, ["PUT churches/\(church)/parts", "GET churches/\(church)/changes"])
    }

    func testATeammatesReadyMarksShowOnThisSundayOnceTheyAreAllSet() async {
        let (store, _, engine) = await signedIn(changes: changesJSON(ready: [(other, true)]))
        await engine.syncNow()
        let daniel = Member(name: "Daniel Bakker", role: "Member", key: key(other))
        XCTAssertTrue(store.isTeammateReady(daniel))
        XCTAssertFalse(store.isReady(song), "my own mark is not set")
    }

    // MARK: Writing while offline

    func testAReadyMarkMadeOfflineWaitsInTheOutboxSurvivesARelaunchAndArrivesInOrder() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        SyncStub.offline = true
        store.setReady(true, for: song)
        store.setReady(false, for: song)
        store.setReady(true, for: song)
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "three taps are one change, sent as the state they ended in")
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline)
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "offline keeps the change")
        XCTAssertTrue(store.isReady(song), "and the screens show it at once")

        let relaunched = Store(directory: dir)
        XCTAssertEqual(relaunched.outbox, [.ready(sunday, song)])

        SyncStub.offline = false
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        let calls = SyncStub.log.map(\.key)
        XCTAssertLessThan(
            calls.firstIndex(of: "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready")!,
            calls.firstIndex(of: "GET churches/\(church)/changes")!, "the queue goes before the fetch")
    }

    /// Intent (PLS-82, the captain: "no way to remove them"): a leader removes a date; it leaves the schedule at once, a pull that still
    /// lists it on the server does not bring it back, and the delete is sent from the outbox, once, and then the queue is empty.
    func testARemovedSundayStaysGoneThroughAPullAndTheDeleteIsSentFromTheOutbox() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertTrue((store.state.services ?? []).contains { $0.id == sunday })
        store.setReady(true, for: song)

        SyncStub.offline = true
        store.removeService(sunday)
        XCTAssertFalse((store.state.services ?? []).contains { $0.id == sunday }, "gone from the schedule at once")
        XCTAssertEqual(store.outbox, [.removeService(sunday)], "the delete is queued and what was queued for the date is dropped")
        XCTAssertEqual(Store(directory: dir).outbox, [.removeService(sunday)], "a relaunch still holds it")
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline)

        SyncStub.offline = false
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)"] = { _ in (204, "") }
        // Once the delete is sent the server lists the date as deleted, as its changes feed does.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                self.changesJSON().replacingOccurrences(of: #""id":"\#(self.sunday)","#, with: #""id":"\#(self.sunday)","deletedAt":"2026-10-30T11:00:00Z","#)
            )
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE churches/\(church)/sundays/\(sunday)" }.count, 1)
        XCTAssertFalse((store.state.services ?? []).contains { $0.id == sunday }, "the sync after the delete keeps it gone")
    }

    func testAPullWhileTheDeleteIsStillQueuedDoesNotBringTheSundayBack() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.removeService(sunday)
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)"] = { _ in (500, #"{"error":true,"reason":"Down"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.removeService(sunday)], "a server fault keeps the delete")
        XCTAssertFalse((store.state.services ?? []).contains { $0.id == sunday })
    }

    func testRemovingADateThatWasNeverSentQueuesNothingAndADeleteForADateAlreadyGoneIsDone() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let local = store.addService()
        XCTAssertEqual(store.outbox, [.sunday(local.id)])
        store.removeService(local.id)
        XCTAssertEqual(store.outbox, [], "the server never heard of it")
        store.removeService(sunday)
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)"] = { _ in (404, #"{"error":true,"reason":"Not found"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
    }

    /// Intent (PREB-14, the two-simulator check): killed between sending a post and saving the server's answer, the app sends the
    /// queued post again on relaunch. The server answers a repeated `clientID` with the post it already has, so every send carries
    /// the post's id on this device, the same one after a relaunch.
    func testAPostCarriesItsDeviceIDSoASendRepeatedAfterAKillIsNotDoubled() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        SyncStub.offline = true
        let post = store.post(.post, body: "Please pray for my exam on Thursday.")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.post(post.id)], "offline keeps the post")
        XCTAssertEqual(Store(directory: dir).outbox, [.post(post.id)], "a relaunch sends the same post under the same id")

        SyncStub.offline = false
        var sent: [[String: Any]] = []
        let stored =
            #"{"id":"DDDDDDDD-0000-4000-8000-000000000001","teamID":"\#(team)","kind":"post","authorID":"\#(me)","authorName":"Anna Probe","body":"Please pray for my exam on Thursday.","keep":false,"pinned":false,"createdAt":"2026-10-30T17:24:54Z","praying":0,"prayingByMe":false}"#
        SyncStub.routes["POST churches/\(church)/teams/\(team)/posts"] = { body in
            sent.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            SyncStub.routes["GET churches/\(self.church)/teams/\(self.team)/posts"] = { _ in (200, "[\(stored)]") }  // the feed now lists it
            return (200, stored)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent.first?["clientID"] as? String, post.id)
        XCTAssertEqual(sent.first?["body"] as? String, post.body)
        XCTAssertEqual(store.post("DDDDDDDD-0000-4000-8000-000000000001")?.body, post.body, "the local id became the server's")
    }

    func testAServerPullDoesNotOverwriteAChangeStillWaiting() async {
        let (store, _, engine) = await signedIn(role: "member", changes: changesJSON(ready: [(me, false)]))
        await engine.syncNow()
        SyncStub.offline = true
        store.setReady(true, for: song)
        SyncStub.offline = false
        // The server still says not ready, and the send is refused for now (503): the pull must not undo the tap.
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (503, "") }
        await engine.syncNow()
        XCTAssertTrue(store.isReady(song))
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "a server fault keeps the change for the next round")
    }

    func testANewSundayWithAStarterHymnIsCreatedInOrderAndLocalIDsBecomeServerIDs() async {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        SyncStub.offline = true
        let service = store.nextDate
        XCTAssertFalse(SavedState.isServerID(service.id), "a church with no Sunday shows an empty one to fill")
        var lineup = Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")])
        lineup.scriptNote = "Pray first"
        store.saveLineup(lineup, for: service.id, publish: true)
        store.assign(["Keys": key(other), "Leader": key(me)], to: service.id)
        XCTAssertEqual(store.lineup.map(\.title), ["Holy, Holy, Holy", "Amazing Grace"], "stage mode and This Sunday read the store, offline")
        XCTAssertEqual(store.outbox, [.sunday(service.id), .lineup(service.id), .publish(service.id), .roles(service.id)])

        SyncStub.offline = false
        let newSunday = "AAAAAAAA-0000-4000-8000-000000000001"
        var created = 0
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            created += 1
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["source"] as? String, "public_domain")
            XCTAssertEqual(json["copyright"] as? String, "Public domain · Songbook")
            XCTAssertNil(json["archived"], "a retired starter song the lineup uses becomes a listed church song (PLS-445)")
            return (200, storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(created)"))
        }
        SyncStub.routes["POST churches/\(church)/sundays"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["teamID"] as? String, self.team)
            XCTAssertEqual(json["scriptNote"] as? String, "Pray first")
            return (
                200,
                #"{"roles":[],"songs":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)"}"#
            )
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/songs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let songs = json["songs"] as! [[String: Any]]
            XCTAssertEqual(songs.map { $0["songID"] as? String }, ["BBBBBBBB-0000-4000-8000-000000000001", "BBBBBBBB-0000-4000-8000-000000000002"])
            return (
                200,
                #"{"roles":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)","publishedAt":null,"songs":[{"notes":"","tempo":92,"songID":"BBBBBBBB-0000-4000-8000-000000000001","id":"CCCCCCCC-0000-4000-8000-000000000001","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"},{"notes":"","tempo":72,"songID":"BBBBBBBB-0000-4000-8000-000000000002","id":"CCCCCCCC-0000-4000-8000-000000000002","links":[],"key":"G","arrangement":[],"position":1,"timeSignature":"3\/4"}]}"#
            )
        }
        SyncStub.routes["POST churches/\(church)/sundays/\(newSunday)/publish"] = { _ in
            (
                200,
                #"{"roles":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)","publishedAt":"2026-10-30T11:00:00Z","songs":[{"notes":"","tempo":92,"songID":"BBBBBBBB-0000-4000-8000-000000000001","id":"CCCCCCCC-0000-4000-8000-000000000001","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"},{"notes":"","tempo":72,"songID":"BBBBBBBB-0000-4000-8000-000000000002","id":"CCCCCCCC-0000-4000-8000-000000000002","links":[],"key":"G","arrangement":[],"position":1,"timeSignature":"3\/4"}]}"#
            )
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let roles = json["roles"] as! [[String: String]]
            XCTAssertEqual(Set(roles.map { $0["roleName"]! + ":" + $0["userID"]! }), ["Keys:\(self.other)", "Leader:\(self.me)"])
            return (200, "{}")
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(created, 2)
        let order = SyncStub.log.map(\.key).filter { !$0.hasPrefix("GET") }
        XCTAssertEqual(
            order,
            [
                "POST churches/\(church)/sundays", "POST churches/\(church)/songs", "POST churches/\(church)/songs",
                "PUT churches/\(church)/sundays/\(newSunday)/songs", "POST churches/\(church)/sundays/\(newSunday)/publish",
                "PUT churches/\(church)/sundays/\(newSunday)/roles",
            ])
        XCTAssertEqual(store.nextDate.id, newSunday)
        XCTAssertEqual(store.nextDate.lineup, .published)
        XCTAssertEqual(
            store.lineup(for: newSunday).entries.map(\.lineupSongID), ["CCCCCCCC-0000-4000-8000-000000000001", "CCCCCCCC-0000-4000-8000-000000000002"])
        XCTAssertEqual(store.songs.filter { $0.title == "Holy, Holy, Holy" }.count, 1, "the bundled hymn is replaced by the church's copy, not shown twice")
        XCTAssertFalse(store.songs.contains { $0.id == "holy" })
    }

    /// Intent (task PREB-27): "its row stays visible and editable once the sync has run". A sheet opened on a starter hymn before its
    /// first save holds the bundled id, which leads nowhere afterwards; the store says what the hymn is called now.
    func testAHymnsBundledIDLeadsToItsChurchSongAfterTheFirstSave() async {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let (sunday, _) = stubNewSunday()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.nextDate.id)
        XCTAssertEqual(store.currentSongID("grace"), "grace", "nothing has been renamed yet")

        await engine.syncNow()

        XCTAssertNil(store.song("grace"), "the bundled id no longer names a song")
        let id = store.currentSongID("grace")
        XCTAssertEqual(store.song(id)?.title, "Amazing Grace")
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.songID, id, "the lineup's entry goes by the same id")
    }

    /// Intent (task PREB-27): "its row stays visible". An edit made while the lineup's save is on its way was left out of that
    /// request and took the queued marker for already sent, so the pull after it put the server's older lineup over the edit.
    func testAHymnAddedWhileTheLineupIsBeingSavedStaysAndReachesTheServer() async {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let (sunday, saves) = stubNewSunday(duringSave: [
            1: {
                var lineup = store.lineup(for: store.nextDate.id)
                lineup.entries.append(LineupEntry(songID: "holy"))
                store.saveLineup(lineup, for: store.nextDate.id)
            }
        ])
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.nextDate.id)

        await engine.syncNow()

        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(saves().map(\.count), [1, 2], "the lineup goes again with the hymn added during the first save")
        XCTAssertEqual(store.lineup(for: sunday).entries.count, 2, "the pull did not take the new entry away")
        XCTAssertEqual(store.lineup.map(\.title), ["Amazing Grace", "Holy, Holy, Holy"])
    }

    // MARK: Can't make it (PLS-289)

    /// Intent (PLS-289, the Schedule's "Can't make it?" sends the notice to the leader through the server): the notice is queued, kept
    /// through a relaunch while offline, sent as the state it ended in (told, then taken back is a delete), and the screens show it at once.
    func testACantMakeItNoticeIsSentToTheServerAndTakenBack() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        let service = store.services.first { $0.id == sunday }!
        let path = "churches/\(church)/sundays/\(sunday)/unavailable"

        SyncStub.offline = true
        store.setCantMake(true, for: service)
        XCTAssertTrue(store.cantMake(service))
        XCTAssertEqual(store.outbox, [.cantMake(sunday)])
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.cantMake(sunday)], "offline keeps the notice")
        XCTAssertEqual(Store(directory: dir).outbox, [.cantMake(sunday)], "and a relaunch keeps it")

        SyncStub.offline = false
        SyncStub.routes["PUT \(path)"] = { _ in (204, "") }
        SyncStub.routes["DELETE \(path)"] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        let calls = SyncStub.log.map(\.key)
        XCTAssertEqual(calls.filter { $0.hasSuffix("/unavailable") }, ["PUT \(path)"])
        XCTAssertLessThan(calls.firstIndex(of: "PUT \(path)")!, calls.firstIndex(of: "GET churches/\(church)/changes")!, "the queue goes before the fetch")
        XCTAssertTrue(store.cantMake(service), "the next pull does not undo it")

        store.setCantMake(false, for: service)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.map(\.key).filter { $0.hasSuffix("/unavailable") }, ["DELETE \(path)"])
        XCTAssertFalse(store.cantMake(service))
    }

    /// The server refuses a notice for a date that is not published (409) or gone (404): the mark is not true there, so the person does not keep seeing "You told ...".
    func testARefusedCantMakeItNoticeLeavesNoMark() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        let service = store.services.first { $0.id == sunday }!
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/unavailable"] = { _ in (409, #"{"error":true,"reason":"The date is not published yet"}"#) }
        store.setCantMake(true, for: service)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertFalse(store.cantMake(service))
    }

    /// Intent (PLS-289, the leader's Schedule marks the open part): a leader reads who cannot make a published date and the Schedule
    /// names them; a member never asks the server for the list.
    func testALeaderReadsWhoCannotMakeADateAndAMemberDoesNot() async {
        let (leader, _, leaderEngine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/sundays/\(sunday)/unavailable"] = { _ in
            (200, #"[{"createdAt":"2026-10-30T11:00:00Z","userID":"\#(self.other)"}]"#)
        }
        await leaderEngine.syncNow()
        XCTAssertEqual(leader.unavailable(leader.services.first { $0.id == sunday }!), [key(other)])

        SyncStub.routes["GET churches/\(church)/sundays/\(sunday)/unavailable"] = { _ in (200, "[]") }
        await leaderEngine.syncNow()
        XCTAssertEqual(leader.unavailable(leader.services.first { $0.id == sunday }!), [], "taken back, they are no longer marked")

        let memberDir = dir.appendingPathComponent("member", isDirectory: true)
        stubChurch(role: "member")
        let (member, _, memberEngine) = await device(at: memberDir)
        SyncStub.log.removeAll()
        await memberEngine.syncNow()
        XCTAssertFalse(SyncStub.log.map(\.key).contains { $0.hasSuffix("/unavailable") })
        XCTAssertEqual(member.unavailable(member.services.first { $0.id == sunday }!), [])
    }

    // MARK: A song of a person's own (PLS-487)

    /// A leader's own song, as one who played Just me before starting the church keeps it: it was last saved a while ago.
    private let annasGroove = Song(
        id: "own-groove", title: "Anna's groove", artist: "Anna Probe", key: "E", time: "4/4", bpm: 96,
        chordPro: "{start_of_verse: Verse 1}\n[E]Hold the [A]groove\n{end_of_verse}", own: true,
        changedAt: Date(timeIntervalSince1970: 1_793_000_000))

    /// Intent (PLS-487): a leader's Save for team on a song of their own changes only that song's tempo and never adds the song to the
    /// group's library. Before, the save was queued for the church and the next sync sent the song there as a new church song. The new
    /// tempo goes with the person's own songs instead, as any edit of the song does, and the group's song still goes as its save.
    func testALeadersSaveForTeamOnTheirOwnSongKeepsItTheirsAndSendsNothingToTheGroup() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.mutate { $0.customSongs.append(annasGroove) }
        store.update(annasGroove.id) { $0.practiceBpm = 100 }
        store.saveTeamTempo(100, for: annasGroove.id, from: .library)
        XCTAssertEqual(store.outbox, [], "nothing is queued for the group")
        let keys = await requests { await engine.syncNow() }
        XCTAssertFalse(keys.contains { $0.hasPrefix("POST churches/\(church)/songs") || $0.hasPrefix("PUT churches/\(church)/songs") }, "\(keys)")

        let kept = store.song(annasGroove.id)
        XCTAssertEqual(kept?.own, true, "the song is still Anna's own")
        XCTAssertEqual(kept?.bpm, 100)
        XCTAssertNil(store.prefs(annasGroove.id).practiceBpm, "the saved tempo replaces her practice tempo")
        XCTAssertEqual(store.songs.filter { $0.own != true }.map(\.id), [song], "the group's library holds only the group's song")
        let row = store.ownSongsForSync().first { $0.id == annasGroove.id }
        XCTAssertGreaterThan(row?.updatedAt ?? .distantPast, annasGroove.changedAt!, "her own songs' sync sends it as newer than the server's copy")
        XCTAssertEqual(row.flatMap { try? JSONDecoder().decode(Song.self, from: Data($0.body.utf8)) }?.bpm, 100)

        store.saveTeamTempo(96, for: song, from: .library)
        XCTAssertTrue(store.outbox.contains(.song(song)), "the group's song still goes to the server as the song's save")
    }

    /// Intent (PLS-487): an earlier version queued that save, so an outbox saved then can still hold it. It is dropped unsent: the
    /// song stays the person's own and never reaches the group's library.
    ///
    /// An earlier version also queued the settings, drawings and notes of an own song whose id looks like the server's.
    func testAnOwnSongsChangesLeftInTheOutboxByAnEarlierVersionAreDroppedUnsent() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var own = annasGroove
        own.id = "AAAAAAAA-0000-4000-8000-0000000000B1"
        store.mutate {
            $0.customSongs.append(own)
            $0.lineNotes[own.id] = [LineNote(section: 0, line: 0, text: "softly here")]
        }
        store.update(own.id) { $0.capo = 2 }
        store.mutate {
            for op in [OutboxOp.song(own.id), .prefs(own.id), .ink(own.id), .lineNote(own.id)] { $0.sync?.move(.enqueue(op)) }
        }
        let keys = await requests { await engine.syncNow() }
        XCTAssertEqual(keys.filter { !$0.hasPrefix("GET") || $0.contains(own.id) }, [])
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
        XCTAssertEqual(store.song(own.id)?.own, true)
        XCTAssertEqual(store.songs.filter { $0.own != true }.map(\.id), [song])
    }

    // MARK: A song of a person's own in a group's setlist (PLS-517)

    private let noDates = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#
    /// The id the canned server gives the first song a phone sends it (`stubNewSunday`).
    private let firstServerSong = "BBBBBBBB-0000-4000-8000-000000000001"

    /// The titles of the songs the phone sent the group as new songs, in the order sent.
    private func songsSentToTheGroup() -> [String] {
        SyncStub.log.filter { $0.key == "POST churches/\(church)/songs" }
            .map { (try? JSONSerialization.jsonObject(with: $0.body) as? [String: Any])?["title"] as? String ?? "?" }
    }

    /// Intent (PLS-517, the captain's choice on the task's card: "Copy it: the group gets its own copy, which goes in the setlist, and the
    /// leader's song stays theirs"). Before, the setlist's sync sent the leader's own song to the group as a new song of the group's and
    /// renamed it, so it stopped being theirs. Picked in Add from library, it now goes in as the group's copy, as Add to a group makes, and the
    /// song stays theirs with a link to that copy, which goes to their other devices with their own songs.
    func testALeadersOwnSongPickedForASetlistGoesInAsTheGroupsCopyAndStaysTheirs() async throws {
        let (store, _, engine) = await signedIn(changes: noDates)
        await engine.syncNow()
        store.mutate { $0.customSongs.append(annasGroove) }
        let (sunday, saves) = stubNewSunday()

        let picked = try XCTUnwrap(store.setlistSongID(for: annasGroove.id))
        XCTAssertNotEqual(picked, annasGroove.id, "the setlist does not hold her own song")
        store.saveLineup(Lineup(entries: [LineupEntry(songID: picked)]), for: store.nextDate.id)
        _ = await requests { await engine.syncNow() }

        XCTAssertEqual(songsSentToTheGroup(), ["Anna's groove"], "the group gets one copy")
        XCTAssertEqual(saves().last, [firstServerSong], "the date's setlist plays the group's copy")
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [firstServerSong])
        XCTAssertEqual(store.song(firstServerSong)?.title, "Anna's groove")
        XCTAssertNotEqual(store.song(firstServerSong)?.own, true, "the copy is the group's")
        let hers = store.song(annasGroove.id)
        XCTAssertEqual(hers?.own, true, "her song keeps its id and stays her own")
        XCTAssertEqual(hers?.chordPro, annasGroove.chordPro)
        XCTAssertEqual(hers?.groupCopies, [church: firstServerSong], "her song names the group's copy by the id the server gave it")
        XCTAssertEqual(store.state.customSongs.filter { $0.title == "Anna's groove" }.count, 2, "her song and the group's copy, nothing more")
        let row = try XCTUnwrap(store.ownSongsForSync().first { $0.id == annasGroove.id })
        XCTAssertGreaterThan(row.updatedAt, annasGroove.changedAt!, "her own songs' sync sends the link as newer than the server's copy")
        XCTAssertEqual(try JSONDecoder().decode(Song.self, from: Data(row.body.utf8)).groupCopies, [church: firstServerSong])
    }

    /// Intent (PLS-517, the plan the captain approved: "picking the same song for a later date uses the group's copy already made, not a new
    /// one each week"). Add from library then lists the group's copy in place of her song, and her song for another date plays that copy.
    /// A copy the group has since removed is no copy: the next pick gives the group a new one.
    func testHerSongPickedAgainForAnotherDatePlaysTheGroupsCopyAlreadyMade() async throws {
        let (store, _, engine) = await signedIn(changes: noDates)
        await engine.syncNow()
        store.mutate { $0.customSongs.append(annasGroove) }
        _ = stubNewSunday()
        let first = try XCTUnwrap(store.setlistSongID(for: annasGroove.id))
        store.saveLineup(Lineup(entries: [LineupEntry(songID: first)]), for: store.nextDate.id)
        await engine.syncNow()

        let offered = store.setlistChoices(besides: Lineup()).map(\.id)
        XCTAssertTrue(offered.contains(firstServerSong), "\(offered)")
        XCTAssertFalse(offered.contains(annasGroove.id), "the group's copy stands for her song: \(offered)")
        let songsBefore = store.state.customSongs.count
        XCTAssertEqual(store.setlistSongID(for: annasGroove.id), firstServerSong)
        XCTAssertEqual(store.state.customSongs.count, songsBefore, "no second copy")

        store.mutate { state in
            if let i = state.customSongs.firstIndex(where: { $0.id == self.firstServerSong }) { state.customSongs[i].archived = true }
        }
        XCTAssertTrue(store.setlistChoices(besides: Lineup()).contains { $0.id == annasGroove.id }, "with the copy gone her song is offered again")
        let again = try XCTUnwrap(store.setlistSongID(for: annasGroove.id))
        XCTAssertNotEqual(again, firstServerSong)
        XCTAssertNotEqual(store.song(again)?.own, true)
        XCTAssertEqual(store.song(annasGroove.id)?.groupCopies?[church], again)
    }

    /// Intent (PLS-517, the plan the captain approved: "a setlist saved before this fix may still hold a leader's own song. It gets the
    /// group's copy when it syncs, and the song stays theirs"). An earlier version put her song in the setlist itself.
    func testASetlistAnEarlierVersionSavedWithHerOwnSongSendsTheGroupsCopy() async {
        let (store, _, engine) = await signedIn(changes: noDates)
        await engine.syncNow()
        store.mutate { $0.customSongs.append(annasGroove) }
        let (sunday, saves) = stubNewSunday()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: annasGroove.id)]), for: store.nextDate.id)
        _ = await requests { await engine.syncNow() }

        XCTAssertEqual(songsSentToTheGroup(), ["Anna's groove"])
        XCTAssertEqual(saves().last, [firstServerSong])
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [firstServerSong])
        XCTAssertEqual(store.song(annasGroove.id)?.own, true, "her song keeps its id and stays her own")
        XCTAssertEqual(store.song(annasGroove.id)?.groupCopies, [church: firstServerSong])
        XCTAssertEqual(store.outbox, [])
    }
}
