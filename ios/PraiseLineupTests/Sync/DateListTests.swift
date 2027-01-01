// `DateListTests` (when the phone reads the group's whole date list again: a part given to a member who joined, a draft after a new role, a read
// that lost its answer or that the members overtook, a group opened offline that shows the dates Home showed, stage mode started offline on a
// date published since its group was last opened, a ready mark sent while its group is closed, and a change of a date that an answer calls
// deleted before the change is sent)

import XCTest

@testable import PraiseLineup

/// Intent (R28, docs/ARCHITECTURE.md): "Once a phone has read a group's dates and has nothing waiting to send, it shows the dates the server
/// holds for that person." Issue #1510: the server tells of a changed date once, so a date read before the phone knew a new member, or before
/// the person's role changed, stayed old until somebody changed it again. The orders of `proofs/cases/app/dates-and-feed.txt` replay the
/// same rule; these pin what each fault showed.
@MainActor
final class DateListTests: SyncTestCase {
    private let joined = "9D2F6B7E-6C53-4F1B-8A5B-3D6D6B0C5E12"
    private let noon = ISO8601DateFormatter().date(from: "2036-11-08T12:00:00Z")!
    private var dateList: String { "GET churches/\(church)/sundays" }

    private func changes(_ dates: [String]) -> String {
        nothingNew.replacingOccurrences(of: #""sundays":[]"#, with: #""sundays":[\#(dates.joined(separator: ","))]"#)
    }

    private func members(_ people: [(id: String, name: String, role: String)]) {
        let rows = people.map { #"{"teamIDs":["\#(team)"],"role":"\#($0.role)","displayName":"\#($0.name)","userID":"\#($0.id)"}"# }
        SyncStub.routes["GET churches/\(church)/members"] = { _ in (200, "[\(rows.joined(separator: ","))]") }
    }

    func testAPartGivenToAMemberWhoJustJoinedShowsOnceTheMembersAreRead() async {
        let (store, _, engine) = await signedIn(changes: nothingNew)
        await engine.syncNow()
        let date = serverDate(sunday, team: team, at: noon, parts: [(joined, "Keys")])
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes([date])) }
        await engine.syncLight()
        XCTAssertNil(store.service(sunday)?.assignments["Keys"], "a light round does not read the members, so this phone cannot name them yet")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.nothingNew) }
        members([(me, "Anna Probe", "church_admin"), (joined, "Hope Visser", "member")])
        await engine.syncNow()
        XCTAssertEqual(store.service(sunday)?.assignments["Keys"], key(joined))
    }

    /// The server gives a draft to leaders only, and a new role changes no date, so `/changes` has nothing to say about it.
    func testANewRoleBringsTheDraftsItMaySeeAndTakesTheOthersAway() async {
        let (store, _, engine) = await signedIn(role: "member", changes: nothingNew)
        await engine.syncNow()
        XCTAssertNil(store.service(sunday))
        members([(me, "Anna Probe", "leader")])
        SyncStub.routes[dateList] = { _ in (200, "[\(serverDate(self.sunday, team: self.team, at: self.noon, published: false))]") }
        await engine.syncNow()
        XCTAssertNotNil(store.service(sunday), "a new leader sees the draft")
        members([(me, "Anna Probe", "member")])
        SyncStub.routes[dateList] = { _ in (200, "[]") }
        await engine.syncNow()
        XCTAssertNil(store.service(sunday), "and no longer once they are a member again")
    }

    func testAListWhoseAnswerWasLostIsReadAgainByTheNextRound() async {
        let (store, _, engine) = await signedIn(changes: nothingNew)
        SyncStub.routes[dateList] = { _ in (200, "[\(serverDate(self.sunday, team: self.team, at: self.noon))]") }
        SyncStub.lostAnswers = [dateList]
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline)
        await engine.syncLight()
        XCTAssertNotNil(store.service(sunday))
    }

    /// The members can be read while the list is on its way, as when the group's page opens, and the answer may then be from before.
    func testAListAskedForBeforeTheMembersWereReadIsReadAgain() async {
        let (store, _, engine) = await signedIn(changes: nothingNew)
        await engine.syncNow()
        SyncStub.routes[dateList] = { _ in
            store.groupRead(UUID(uuidString: self.church)!)
            return (200, "[]")
        }
        await engine.syncNow()
        SyncStub.routes[dateList] = { _ in (200, "[\(serverDate(self.sunday, team: self.team, at: self.noon))]") }
        await engine.syncLight()
        XCTAssertNotNil(store.service(sunday))
        let light = await requests { await engine.syncLight() }
        XCTAssertFalse(light.contains(dateList), "and only once")
    }

    /// Intent (docs/PRD.md 6.6 rule 20): a change stays on the phone until the server has it or the app says the server refused it. An answer
    /// from while this person could not see a draft calls it deleted, and can come after they lead the group again and changed it.
    func testAChangeOfADateIsSentAlsoWhenALateAnswerCallsTheDateDeleted() async {
        let date = "churches/\(church)/sundays/\(sunday)"
        let kinds: [(request: String, change: (Store) -> Void)] = [
            ("PATCH \(date)", { self.place($0, at: "Chapel") }),
            ("PUT \(date)/songs/903C3D93-A2A2-43B3-A868-0F10380D4F0E/ready", { $0.setReady(true, for: self.song) }),
        ]
        for (request, change) in kinds {
            SyncStub.reset()
            dir = dir.appendingPathComponent("next")
            let (store, engine) = await phone(changing: change)
            XCTAssertNotNil(store.service(sunday), "\(request): the server has not answered the change yet")
            let draft = serverDate(sunday, team: team, at: noon, songs: [song], published: false)
            SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes([draft])) }
            SyncStub.routes[dateList] = { _ in (200, "[\(draft)]") }
            SyncStub.routes[request] = { _ in (200, draft) }
            let sent = await requests { await engine.syncNow() }
            XCTAssertTrue(sent.contains(request), "\(request) was not among \(sent)")
            XCTAssertNil(store.lastRefusal)
        }
    }

    /// The other answer that calls a date deleted: a teammate did delete it. The change cannot be saved, and the phone says so before the date goes.
    func testAChangeOfADateATeammateDeletedIsSaidToBeRefusedBeforeTheDateGoes() async {
        let (store, engine) = await phone { self.place($0, at: "Chapel") }
        XCTAssertEqual(store.service(sunday)?.place, "Chapel")
        await engine.syncNow()
        XCTAssertEqual(store.lastRefusal, "Not found")
        XCTAssertNil(store.service(sunday))
        XCTAssertTrue(store.outbox.isEmpty)
    }

    private func place(_ store: Store, at place: String) {
        let date = store.service(sunday)!
        store.updateDate(sunday, kind: date.kind, date: date.date, place: place, sets: date.sets)
    }

    /// A leader's phone that changed a date while an answer that calls the date deleted was on its way.
    private func phone(changing change: @escaping (Store) -> Void) async -> (Store, SyncEngine) {
        func answer(deleted: Bool) -> String {
            changes([serverDate(sunday, team: team, at: noon, songs: [song], published: false, deleted: deleted)])
                .replacingOccurrences(of: #""songs":[]}"#, with: #""songs":[\#(songJSON)]}"#)
        }
        let (store, _, engine) = await signedIn(changes: answer(deleted: false))
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            change(store)
            return (200, answer(deleted: true))
        }
        await engine.syncLight()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, answer(deleted: true)) }
        return (store, engine)
    }

    /// Home lists every group's dates from the server, and opening one offline showed the older rows it was left with.
    func testAGroupOpenedOfflineShowsTheDatesHomeShowed() async throws {
        let (store, account, engine) = await signedIn(changes: changes([serverDate(sunday, team: team, at: noon, place: "Main hall")]))
        await engine.syncNow()
        try await openABand(store, account)
        let gospel = "2B5C9D11-BD66-42E5-A0E4-0F10380D4F0E"
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.nothingNew) }
        SyncStub.routes[dateList] = { _ in
            let moved = serverDate(self.sunday, team: self.team, at: self.noon, songs: [self.song], place: "Chapel")
            return (200, "[\(moved),\(serverDate(gospel, team: self.team, at: self.noon.addingTimeInterval(86_400), parts: [(self.me, "Keys")]))]")
        }
        await account.refreshGroups()
        let home = store.lineupDates().filter { $0.group.church.id.uuidString == church }
        XCTAssertEqual(home.map(\.date.id), [sunday, gospel])
        XCTAssertEqual(home.map(\.date.songs), [1, 0])
        XCTAssertEqual(home.last?.date.myPart, "Keys")
        SyncStub.offline = true
        store.open(group: UUID(uuidString: church)!)
        XCTAssertEqual(store.state.services?.map(\.id), [sunday, gospel])
        XCTAssertEqual(store.service(sunday)?.place, "Chapel")
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song])
        XCTAssertEqual(store.service(gospel)?.assignments["Keys"], key(me))
    }

    /// Intent (R25, docs/PRD.md 6.6 rule 14, issue #1542): "Stage mode works without a connection, and a missing connection never blocks it."
    /// Home listed a date of a group that was not open, and Start stage mode on it had no songs once the connection was gone.
    func testStageModeStartsOfflineOnADatePublishedSinceItsGroupWasLastOpened() async throws {
        let (store, account, engine) = await signedIn(changes: nothingNew)
        await engine.syncNow()
        try await openABand(store, account)
        // Published by another leader after this phone left the church, with a song the phone has never read.
        let date = serverDate(sunday, team: team, at: noon, songs: [song])
        SyncStub.routes[dateList] = { _ in (200, "[\(date)]") }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changes([date]).replacingOccurrences(of: #""songs":[]}"#, with: #""songs":[\#(self.songJSON)]}"#))
        }
        await engine.syncNow()
        SyncStub.offline = true

        let listed = try XCTUnwrap(store.builtLineupDates(now: noon).first { $0.group.church.id.uuidString == church })
        store.open(group: listed.group.id)
        let run = StageRun()
        XCTAssertEqual(run.start(dateID: listed.date.id, songIDs: store.stageSongs(on: listed.date.id).map(\.id)), .none)
        let play = try XCTUnwrap(run.play)
        let shown = StageRun.songs(for: play.songIDs, lineup: store.stageSongs(on: play.dateID), library: store.song)
        XCTAssertEqual(shown.map(\.title), ["Holy"])
        XCTAssertEqual(shown.map(\.chordPro), ["{title: Holy}\n{copyright: Public domain}\n[D]Holy"])
    }

    /// `/changes` repeats a ready mark to the phone that made it, but nobody asks it for a group that is not open, and the date list the group
    /// takes instead holds no marks.
    func testAReadyMarkSentWhileItsGroupIsClosedStaysWhenTheGroupsDatesAreRead() async throws {
        let (store, account, engine) = await signedIn(changes: changesJSON())
        await engine.syncNow()
        SyncStub.offline = true
        store.setReady(true, for: song)
        SyncStub.offline = false
        try await openABand(store, account)
        let mark = "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"
        SyncStub.routes[mark] = { _ in (204, "") }
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == mark }.count, 1)
        await account.refreshGroups()
        XCTAssertEqual(store.lineupDates().first { $0.date.id == sunday }?.progress?.ready, 1, "Home counts it")
        store.open(group: UUID(uuidString: church)!)
        XCTAssertTrue(store.isReady(song), "and so does the group")
    }
}
