import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-418, from the PLS-492 plan): one sync round owns every group's sync rows. The round keeps the group it started with; a full round
/// also sends every group's waiting changes; a change about a parked group's song waits in that group's own outbox; Versions asks the song's
/// own group. And the first save of one thing is one value per local id (PLS-610) that still reads a store saved with the five old fields.
/// A person's settings for a song are one on the phone in every group (PLS-634): another group's pull never overwrites a change still waiting.
/// A full round reads the licensed catalog of every church the person is in (issue #1506).
@MainActor
final class GroupSyncTests: XCTestCase {
    private var dir: URL!
    private let me = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let praise = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let praiseTeam = "7E0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let newLifeSong = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    private let praiseSong = "913C3D93-A2A2-43B3-A868-71696569F56C"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-groupsync-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func churchJSON(_ id: String, _ name: String) -> String {
        #"{"name":"\#(name)","id":"\#(id)","role":"church_admin","country":"NL","kind":"church"}"#
    }
    private func songJSON(_ id: String, _ title: String) -> String {
        #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(id)","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","updatedAt":"2026-10-30T10:55:55Z","copyright":"","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"[D]Line","title":"\#(title)","archived":false}"#
    }
    private func changes(_ songs: [String]) -> String {
        #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }
    private func members(_ team: String) -> String {
        #"[{"teamIDs":["\#(team)"],"role":"church_admin","displayName":"Roj","userID":"\#(me)","part":"Keys"}]"#
    }

    private func stubServer() {
        let user = #"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, "[\(self.churchJSON(self.newLife, "New Life")),\(self.churchJSON(self.praise, "Praise Church"))]") },
            "GET churches/\(newLife)/members": { _ in (200, self.members(self.team)) },
            "GET churches/\(praise)/members": { _ in (200, self.members(self.praiseTeam)) },
            "GET churches/\(newLife)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.team)"}]"#) },
            "GET churches/\(praise)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.praiseTeam)"}]"#) },
            "GET churches/\(newLife)/invites": { _ in (200, "[]") },
            "POST churches/\(newLife)/invites": { _ in
                (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
            },
            "GET churches/\(newLife)/changes": { _ in (200, self.changes([self.songJSON(self.newLifeSong, "Alleluia")])) },
            "GET churches/\(praise)/changes": { _ in (200, self.changes([self.songJSON(self.praiseSong, "Draw Me Close")])) },
            "GET churches/\(newLife)/sundays": { _ in (200, "[]") },
            "GET churches/\(praise)/sundays": { _ in (200, "[]") },
            "GET starter-songs": { _ in (200, "[]") },
            "GET churches/\(newLife)/teams/\(team)/posts": { _ in (200, "[]") },
            "GET churches/\(praise)/teams/\(praiseTeam)/posts": { _ in (200, "[]") },
            "GET blocks": { _ in (200, "[]") },
        ]
    }

    private func model() -> (AccountModel, Store, SyncEngine) {
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store, SyncEngine(store: store, account: account))
    }

    /// Signed in with New Life read, then Praise Church opened: New Life is parked with its song.
    private func praiseOpen() async -> (AccountModel, Store, SyncEngine) {
        stubServer()
        let (account, store, engine) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        await engine.syncNow()
        await account.open(group: UUID(uuidString: praise)!)
        return (account, store, engine)
    }

    // MARK: A full round reads every church's licensed catalog

    /// Intent: PRD 6.6 rule 29 (R32), a licensed catalog song is shown only while its licence runs. Issue #1506: the round read the open
    /// church's catalog only, so an ended song stayed in Library through the other one. proofs/cases/R32.sh plays the other orders.
    func testACatalogSongWhoseLicenceEndedLeavesLibraryWhileItsChurchIsNotOpen() async {
        stubServer()
        let ended = "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A01"
        let running = "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A02"
        func offered(_ id: String, _ title: String) -> String { songJSON(id, title).dropLast() + #","licensor":"PraiseCharts"}"# }
        SyncStub.routes["GET churches/\(newLife)/catalog-songs"] = { _ in (200, "[\(offered(ended, "Probe Anthem")),\(offered(running, "Probe Hymn"))]") }
        SyncStub.routes["GET churches/\(praise)/catalog-songs"] = { _ in (200, "[]") }
        let (account, store, engine) = model()
        engine.catalogSwitch = { _ in true }
        await account.signInForTest(id: "roj", name: "Roj")
        await engine.syncNow()
        await account.open(group: UUID(uuidString: praise)!)
        func listed() -> Set<String> { Set(store.library.songs(in: "All").map(\.song.id)).intersection([ended, running]) }
        XCTAssertEqual(listed(), [ended, running], "Library lists the songs of the church that is not open")

        SyncStub.routes["GET churches/\(newLife)/catalog-songs"] = { _ in (200, "[\(offered(running, "Probe Hymn"))]") }
        await engine.syncNow()
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church")
        XCTAssertEqual(listed(), [running], "the ended song left, and the other stays")
    }

    // MARK: A full round sends every group's waiting changes

    func testAFullRoundAlsoSendsAParkedGroupsWaitingChangeToThatGroupsAddress() async {
        let (_, store, engine) = await praiseOpen()
        SyncStub.routes["DELETE churches/\(newLife)/songs/\(newLifeSong)"] = { _ in (204, "") }
        store.enqueue(.removeSong(newLifeSong), forSong: newLifeSong)
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church")
        XCTAssertTrue(store.outbox.isEmpty, "it waits in New Life's outbox, not the open group's")
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.removeSong(newLifeSong)])
        SyncStub.log.removeAll()
        await engine.syncNow()
        let keys = SyncStub.log.map(\.key)
        XCTAssertTrue(keys.contains("DELETE churches/\(newLife)/songs/\(newLifeSong)"), "\(keys)")
        XCTAssertFalse(keys.contains { $0.hasPrefix("DELETE churches/\(praise)") })
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [])
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church", "the open group did not change")
        XCTAssertEqual(store.songs.map(\.title).filter { $0 == "Draw Me Close" }.count, 1)
    }

    func testAChangeAboutTheOpenGroupsSongStaysInTheOpenGroupsOutbox() async {
        let (_, store, _) = await praiseOpen()
        store.enqueue(.prefs(praiseSong), forSong: praiseSong)
        XCTAssertTrue(store.outbox.contains(.prefs(praiseSong)))
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [])
    }

    func testAChangeAboutAParkedGroupsSongWaitsInThatGroupsOutbox() async {
        let (_, store, _) = await praiseOpen()
        store.enqueue(.prefs(newLifeSong), forSong: newLifeSong)
        XCTAssertFalse(store.outbox.contains(.prefs(newLifeSong)))
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.prefs(newLifeSong)])
        XCTAssertEqual(store.groupsWithWaitingChanges.map { $0.uuidString }, [newLife])
    }

    func testAnotherGroupsFailingChangeKeepsItsChangesAndNeverFailsTheOpenGroupsRound() async {
        let (_, store, engine) = await praiseOpen()
        SyncStub.routes["DELETE churches/\(newLife)/songs/\(newLifeSong)"] = { _ in (500, #"{"error":"boom"}"#) }
        store.enqueue(.removeSong(newLifeSong), forSong: newLifeSong)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle, "the open group synced fully")
        XCTAssertEqual(
            store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.removeSong(newLifeSong)], "the parked group keeps its change for the next round")
    }

    func testABlockedParkedGroupsChangesAreNotRetriedEveryRound() async {
        let (_, store, engine) = await praiseOpen()
        let blocked = #"{"name":"New Life","id":"\#(newLife)","role":"church_admin","country":"NL","kind":"church","blocked":true}"#
        SyncStub.routes["GET churches"] = { _ in (200, "[\(blocked),\(self.churchJSON(self.praise, "Praise Church"))]") }
        SyncStub.routes["DELETE churches/\(newLife)/songs/\(newLifeSong)"] = { _ in (204, "") }
        store.enqueue(.removeSong(newLifeSong), forSong: newLifeSong)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("DELETE churches/\(newLife)") }, "held until the server's list says it is open")
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.removeSong(newLifeSong)])
    }

    func testAParkedGroupsBlockIsSentFromThatGroupsOwnBlockList() async {
        let (_, store, engine) = await praiseOpen()
        let uid = UUID()
        SyncStub.routes["PUT blocks/\(uid.uuidString)"] = { _ in (204, "") }
        SyncStub.routes["DELETE blocks/\(uid.uuidString)"] = { _ in (204, "") }
        // New Life's list holds the person as blocked while Praise Church's, the open one, does not.
        store.inGroup(UUID(uuidString: newLife)!) { $0.setBlocked(true, .account(uid)) }
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.block(.account(uid))])
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key.hasSuffix("blocks/\(uid.uuidString)") }.map(\.key), ["PUT blocks/\(uid.uuidString)"])
    }

    func testABlockedOpenGroupStillLetsAnotherGroupsChangesGo() async {
        let (_, store, engine) = await praiseOpen()
        let blocked = #"{"name":"Praise Church","id":"\#(praise)","role":"church_admin","country":"NL","kind":"church","blocked":true}"#
        SyncStub.routes["GET churches"] = { _ in (200, "[\(self.churchJSON(self.newLife, "New Life")),\(blocked)]") }
        SyncStub.routes["DELETE churches/\(newLife)/songs/\(newLifeSong)"] = { _ in (204, "") }
        await engine.syncNow()
        XCTAssertTrue(store.openGroupBlocked)
        store.enqueue(.removeSong(newLifeSong), forSong: newLifeSong)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertTrue(
            SyncStub.log.contains { $0.key == "DELETE churches/\(newLife)/songs/\(newLifeSong)" }, "the open group's block holds only its own changes")
    }

    // MARK: The round keeps its group

    func testAChangeOnItsWayWhenAnotherGroupIsOpenedIsSentOnceAndFinishedInItsOwnGroup() async {
        stubServer()
        let (account, store, engine) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        await engine.syncNow()
        let other = UUID(uuidString: praise)!
        SyncStub.routes["DELETE churches/\(newLife)/songs/\(newLifeSong)"] = { _ in
            store.open(group: other)
            return (204, "")
        }
        store.enqueue(.removeSong(newLifeSong))
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE churches/\(newLife)/songs/\(newLifeSong)" }.count, 1, "not sent a second time")
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.count, 0)
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church")
    }

    func testAnAnswerForTheGroupOpenedAtTheStartIsRecordedOnThatGroupOnly() async {
        stubServer()
        let (account, store, engine) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        let other = UUID(uuidString: praise)!
        let original = SyncStub.routes["GET churches/\(newLife)/changes"]!
        SyncStub.routes["GET churches/\(newLife)/changes"] = { body in
            store.open(group: other)
            return original(body)
        }
        await engine.syncNow()
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church")
        XCTAssertNotNil(store.state.visibleParked[newLife]?.sync?.since, "New Life's own row took its answer")
        XCTAssertNotNil(store.state.visibleParked[newLife]?.sync?.lastSyncedAt)
        XCTAssertNil(store.state.sync?.since, "Praise Church's row did not take New Life's")
    }

    // MARK: A person's settings for a song are one on this phone in every group (PLS-634)

    /// A starter song is in every group, and the server keeps one row of the person's settings for it, which every group's pull brings.
    /// Changed while New Life was open and not sent yet, the change must outlast Praise Church's pull of the server's older copy and still go.
    func testStarterSongSettingsWaitingInOneGroupOutlastAnotherGroupsPullAndAreSent() async throws {
        let (_, store, engine) = await praiseOpen()
        // The server's own answer for the person's row (the backend's saved prefs answer): capo 2.
        let serverRow = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        let starter = try XCTUnwrap(APIClient.decode(PrefDTO.self, from: Data(serverRow.utf8))).songID.uuidString
        store.open(group: UUID(uuidString: newLife)!)
        SyncStub.offline = true
        store.update(starter) { $0.capo = 5 }
        store.open(group: UUID(uuidString: praise)!)
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.prefs(starter)], "it waits in New Life's queue")

        SyncStub.offline = false
        SyncStub.routes["GET churches/\(praise)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[\#(serverRow)],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        SyncStub.routes["PUT churches/\(newLife)/songs/\(starter)/prefs"] = { _ in (200, serverRow) }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.prefs(starter).capo, 5, "Praise Church's pull kept the change made in New Life")
        let put = try XCTUnwrap(SyncStub.log.first { $0.key == "PUT churches/\(newLife)/songs/\(starter)/prefs" }, "\(SyncStub.log.map(\.key))")
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: put.body) as? [String: Any])
        XCTAssertEqual(sent["capo"] as? Int, 5, "and New Life's queue sent it")
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.count, 0)
    }

    /// The one save the open group's server refuses may still go through the other group, so what the person changed is not given up with it.
    func testStarterSongSettingsRefusedInOneGroupStillGoThroughTheOtherWhereTheyWait() async throws {
        let (_, store, engine) = await praiseOpen()
        let serverRow = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        let starter = try XCTUnwrap(APIClient.decode(PrefDTO.self, from: Data(serverRow.utf8))).songID.uuidString
        SyncStub.offline = true
        store.inGroup(UUID(uuidString: newLife)!) { $0.update(starter) { $0.capo = 5 } }
        store.update(starter) { $0.columns = 2 }
        XCTAssertEqual(store.outbox, [.prefs(starter)], "the open group's queue holds a save of them too")

        SyncStub.offline = false
        SyncStub.routes["PUT churches/\(praise)/songs/\(starter)/prefs"] = { _ in (404, #"{"error":true,"reason":"Song not found"}"#) }
        SyncStub.routes["PUT churches/\(newLife)/songs/\(starter)/prefs"] = { _ in (200, serverRow) }
        SyncStub.log.removeAll()
        await engine.syncNow()
        let saves = SyncStub.log.filter { $0.key.hasPrefix("PUT ") }
        XCTAssertEqual(saves.map(\.key), [praise, newLife].map { "PUT churches/\($0)/songs/\(starter)/prefs" })
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(saves.last).body) as? [String: Any])
        XCTAssertEqual((sent["changed"] as? [String]).map(Set.init), ["capo", "columns"], "New Life's save names both")
    }

    /// A blocked group's queue is not sent, so a change waiting there must not hold back the server's copy that another phone saved since.
    func testStarterSongSettingsWaitingInABlockedGroupLetAnotherGroupsPullBringTheServersCopy() async throws {
        let (_, store, engine) = await praiseOpen()
        // The server's own answer for the person's row (the backend's saved prefs answer): capo 2.
        let serverRow = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        let starter = try XCTUnwrap(APIClient.decode(PrefDTO.self, from: Data(serverRow.utf8))).songID.uuidString
        SyncStub.offline = true
        store.inGroup(UUID(uuidString: newLife)!) { $0.update(starter) { $0.capo = 5 } }
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.prefs(starter)], "it waits in New Life's queue")

        SyncStub.offline = false
        let blocked = #"{"name":"New Life","id":"\#(newLife)","role":"church_admin","country":"NL","kind":"church","blocked":true}"#
        SyncStub.routes["GET churches"] = { _ in (200, "[\(blocked),\(self.churchJSON(self.praise, "Praise Church"))]") }
        await engine.syncNow()
        XCTAssertEqual(store.state.visibleParked[newLife]?.church.blocked, true)

        SyncStub.routes["GET churches/\(praise)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[\#(serverRow)],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(store.prefs(starter).capo, 2, "Praise Church's pull brought the server's copy")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PUT churches/\(newLife)") }, "the blocked group's queue is not sent")
        XCTAssertEqual(store.state.visibleParked[newLife]?.sync?.outbox.waiting, [.prefs(starter)], "and keeps its change for when it is unblocked")
    }

    // MARK: Versions

    func testVersionsAreAskedOfTheSongsOwnGroup() async {
        let (_, store, engine) = await praiseOpen()
        SyncStub.routes["GET churches/\(newLife)/songs/\(newLifeSong)/revisions"] = { _ in (200, "[]") }
        SyncStub.log.removeAll()
        let versions = await engine.serverRevisions(of: newLifeSong)
        XCTAssertEqual(versions, .list([]))
        XCTAssertEqual(SyncStub.log.map(\.key), ["GET churches/\(newLife)/songs/\(newLifeSong)/revisions"])
        XCTAssertEqual(store.state.account?.church?.name, "Praise Church")
    }

    // MARK: The pause before a change is sent

    /// A finished test's engine was kept alive through its pause, and its round then ran in the test after it: `testVersionsAreAskedOfTheSongsOwnGroup`
    /// failed now and then on another engine's requests.
    func testAnEngineLetGoDuringThePauseAfterAChangeIsGone() async {
        var phone: (account: AccountModel, store: Store, engine: SyncEngine)? = await praiseOpen()
        weak var engine = phone?.engine
        phone?.store.update(newLifeSong) { $0.capo = 3 }
        XCTAssertEqual(engine?.isFlushPending, true, "the change waits out its pause")
        phone = nil
        XCTAssertNil(engine)
    }

    // MARK: The first save is one value

    /// A send whose answer was lost may have reached the server before a later one was refused, so the key stays through a refusal too (#1510).
    func testAFirstSaveKeepsItsKeyThroughARepeatAndARefusalAndEndsWithTheAnswer() {
        var v = FirstSave.after(.start(.song, key: "k1"), from: nil)
        XCTAssertEqual(v?.key, "k1")
        v = FirstSave.after(.start(.song, key: "k2"), from: v)
        XCTAssertEqual(v?.key, "k1", "a repeat is the same save")
        XCTAssertNil(FirstSave.after(.answered, from: v))
        v = FirstSave.after(.refused("Your role cannot do this"), from: v)
        XCTAssertEqual(v?.key, "k1")
        XCTAssertEqual(v?.phase, .refused)
        v = FirstSave.after(.start(.song, key: "k3"), from: v)
        XCTAssertEqual(v?.key, "k1", "the next edit sends it again as the same save")
        XCTAssertEqual(v?.phase, .started, "sent again, the mark goes")
        XCTAssertNil(FirstSave.after(.dropped, from: v))
    }

    func testADeleteAfterTheFirstSaveStartedIsKeptButOneBeforeItIsNot() {
        let service = GroupDate(id: "s", date: .now)
        XCTAssertNil(FirstSave.after(.deletedHere(.sunday(service)), from: nil))
        let started = FirstSave.after(.start(.sunday, key: "k"), from: nil)
        let left = FirstSave.after(.deletedHere(.sunday(service)), from: started)
        XCTAssertEqual(left?.phase, .deletedHere)
        XCTAssertEqual(started?.phase, .started)
    }

    func testAStoreSavedWithTheFiveOldFirstSaveFieldsStillReadsAndMovesToTheValue() throws {
        var fresh = SyncState(churchID: UUID())
        fresh.firstSave(.start(.song, key: "x"), for: "tmp")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fresh)) as! [String: Any]
        json["firstSaves"] = nil
        json["songClientIDs"] = ["song-1": "key-1"]
        json["sundayClientIDs"] = ["sun-1": "key-2"]
        json["eventsTried"] = ["ev-1"]
        let service = try JSONSerialization.jsonObject(with: JSONEncoder().encode(GroupDate(id: "sun-2", date: Date(timeIntervalSince1970: 0))))
        json["sundayClientIDs"] = ["sun-1": "key-2", "sun-3": "key-3"]
        json["sundaysLeaving"] = ["sun-2": service, "sun-3": service]
        let event = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(GroupEvent(id: "ev-2", title: "Picnic", startsAt: Date(timeIntervalSince1970: 0), endsAt: nil, place: "", note: "")))
        json["eventsLeaving"] = ["ev-2": event]
        var old = try JSONDecoder().decode(SyncState.self, from: JSONSerialization.data(withJSONObject: json))
        old.migrateLegacyFirstSaves()
        XCTAssertEqual(old.firstSaves["song-1"]?.key, "key-1")
        XCTAssertEqual(old.firstSaves["sun-1"]?.key, "key-2")
        XCTAssertEqual(old.firstSaves["ev-1"]?.kind, .event)
        XCTAssertEqual(old.firstSaves["sun-3"]?.key, "key-3", "a date deleted after its first save keeps the key it was saved with")
        XCTAssertEqual(old.firstSaves["sun-3"]?.phase, .deletedHere)
        XCTAssertEqual(old.firstSaves["sun-2"]?.phase, .deletedHere, "a deleted date with no saved key still follows its save")
        XCTAssertNotNil(old.firstSaves["sun-2"]?.key)
        XCTAssertEqual(old.firstSaves["ev-2"]?.phase, .deletedHere)
        XCTAssertEqual(old.firstSaves["ev-2"]?.key, "ev-2", "an event's key is its local id")
        let again = try JSONDecoder().decode(SyncState.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(again, old, "the new value round-trips")
    }
}
