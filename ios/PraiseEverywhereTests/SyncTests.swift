import XCTest
import PencilKit
@testable import PraiseEverywhere

/// Intent (captain's backend plan, piece 6): the app reads and writes through an offline store with an outbox, and fetches on launch,
/// return, pull-to-refresh and push. A change made offline arrives later; a stale song edit asks "your version or theirs" and keeps
/// both. The server is replaced by answers in the shapes the live test server gave on 30 October 2026 (checked with curl, saved in
/// the task's evidence); the live round trip with two people is `SyncLiveTests`.
@MainActor
final class SyncTests: XCTestCase {
    private var dir: URL!
    private let me = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"
    private let other = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"
    private let church = "E880D9ED-9385-4F35-9923-A58B20F4C554"
    private let team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    private let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    private let sunday = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    private let lineupSong = "913C3D93-A2A2-43B3-A868-71696569F56C"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-sync-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: Canned answers

    private var songJSON: String {
        #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(song)","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","updatedAt":"2026-10-30T10:55:55Z","copyright":"Public domain","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"{title: Holy}\n[D]Holy","title":"Holy","archived":false}"#
    }
    private func sundayJSON(published: Bool = true) -> String {
        #"{"notes":"https:\/\/x.org","updatedAt":"2026-10-30T10:55:56Z","roles":[{"userID":"\#(other)","roleName":"Keys"}],"teamID":"\#(team)","id":"\#(sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"Pray first",\#(published ? #""publishedAt":"2026-10-30T10:56:00Z","# : "")"songs":[{"notes":"","tempo":80,"songID":"\#(song)","id":"\#(lineupSong)","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"}]}"#
    }
    private func changesJSON(ready: [(String, Bool)] = []) -> String {
        let marks = ready.map { #"{"lineupSongID":"\#(lineupSong)","userID":"\#($0.0)","ready":\#($0.1),"updatedAt":"2026-10-30T10:55:56Z"}"# }.joined(separator: ",")
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sundayJSON())],"readyMarks":[\#(marks)],"songs":[\#(songJSON)]}"#
    }

    private func stubChurch(role: String = "church_admin", changes: String? = nil) {
        let user = #"{"ageConfirmed16":true,"displayName":"Anna Probe","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, #"[{"name":"Probe Church","id":"\#(self.church)","role":"\#(role)","country":"NL"}]"#) },
            "GET churches/\(church)/members": { _ in (200, #"[{"teamIDs":["\#(self.team)"],"role":"\#(role)","displayName":"Anna Probe","userID":"\#(self.me)"},{"teamIDs":["\#(self.team)"],"role":"member","displayName":"Daniel Bakker","userID":"\#(self.other)"}]"#) },
            "GET churches/\(church)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)","\#(self.other)"],"id":"\#(self.team)"}]"#) },
            "GET churches/\(church)/invites": { _ in (200, "[]") },
            "POST churches/\(church)/invites": { _ in (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#) },
            "GET me": { _ in (200, user) },
            "GET starter-songs": { _ in (200, "[]") },
            "GET churches/\(church)/changes": { _ in (200, changes ?? self.changesJSON()) },
            "GET churches/\(church)/teams/\(team)/posts": { _ in (200, "[]") },
            "GET blocks": { _ in (200, "[]") },
        ]
    }

    private func signedIn(role: String = "church_admin", changes: String? = nil) async -> (ChurchStore, AccountModel, SyncEngine) {
        stubChurch(role: role, changes: changes)
        return await device(at: dir)
    }

    /// One more phone of the same person, against the routes as they stand.
    private func device(at directory: URL) async -> (ChurchStore, AccountModel, SyncEngine) {
        let store = ChurchStore(directory: directory)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        await account.signInForTest(id: "anna", name: "Anna Probe")
        let engine = SyncEngine(store: store, account: account)
        return (store, account, engine)
    }

    // MARK: Fetching

    func testAPullBuildsTheSundayItsLineupAndTheSongFromTheServersAnswer() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.song(song)?.title, "Holy")
        XCTAssertEqual(store.song(song)?.bpm, 92)
        let service = store.thisSunday
        XCTAssertEqual(service.id, sunday)
        XCTAssertEqual(service.lineup, .published)
        XCTAssertEqual(service.assignments["Keys"], "Daniel Bakker")
        let lineup = store.lineup(for: sunday)
        XCTAssertEqual(lineup.entries.map(\.songID), [song])
        XCTAssertEqual(lineup.entries.first?.lineupSongID, lineupSong)
        XCTAssertEqual(lineup.entries.first?.bpm, 80, "the lineup's own tempo differs from the song's 92")
        XCTAssertNil(lineup.entries.first?.key, "the lineup plays the song's own key")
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
    private let maya = "5E1B7A3C-0000-4000-8000-0000000000A1"
    private let sam = "5E1B7A3C-0000-4000-8000-0000000000A2"

    private func changesWithPeople() -> String {
        let sunday = #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[{"personID":"\#(maya)","personName":"Maya Keys","roleName":"Keys"},{"userID":"\#(other)","roleName":"Drums"}],"teamID":"\#(team)","id":"\#(self.sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"","songs":[]}"#
        let people = #"[{"id":"\#(maya)","displayName":"Maya Keys","updatedAt":"2026-10-30T10:55:56Z"},{"id":"\#(sam)","displayName":"Sam Drums","updatedAt":"2026-10-30T10:55:56Z"}]"#
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sunday)],"readyMarks":[],"songs":[],"people":\#(people)}"#
    }

    func testAPersonWithoutTheAppIsNamedOnTheSundayAndOfferedBesideTheMembersButIsNotATeammate() async {
        let (store, _, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.assignments["Keys"], "Maya Keys")
        XCTAssertEqual(store.thisSunday.assignments["Drums"], "Daniel Bakker")
        XCTAssertEqual(store.assignablePeople, ["Anna Probe", "Daniel Bakker", "Maya Keys", "Sam Drums"])
        XCTAssertEqual(store.people.map(\.name), ["Anna Probe", "Daniel Bakker"], "the teammates ready count never includes them")
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Sam Drums"])
    }

    func testAssigningAPersonWithoutTheAppSendsThemAsAPersonAndRemovingThemFreesComingDates() async {
        let (store, account, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[],"people":[]}"#) }
        var sent: [[String: String]] = []
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent = json["roles"] as! [[String: String]]
            return (200, "{}")
        }
        store.assign(["Keys": "Sam Drums", "Drums": "Daniel Bakker"], to: sunday)
        await engine.syncNow()
        XCTAssertEqual(Set(sent.map { $0["roleName"]! + ":" + ($0["personID"] ?? "-") + ":" + ($0["userID"] ?? "-") }),
                       ["Keys:\(sam):-", "Drums:-:\(other)"], "a person goes by personID, a member by userID")

        SyncStub.routes["DELETE churches/\(church)/people/\(sam)"] = { _ in (204, "") }
        let removed = await account.remove(store.peopleWithoutApp.first { $0.displayName == "Sam Drums" }!)
        XCTAssertTrue(removed, account.failure ?? "")
        XCTAssertNil(store.thisSunday.assignments["Keys"], "coming dates are free again")
        XCTAssertEqual(store.thisSunday.assignments["Drums"], "Daniel Bakker")
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys"])
    }

    func testTheNextPullAsksOnlyForWhatChangedSinceTheLastServerTime() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.contains { $0.key == "GET churches/\(church)/changes" && $0.query == "since=2026-10-30T10:55:54Z" })
    }

    // Intent (cost plan PLSB-8, piece 2): the half-minute round sends the queue and asks only for changes; the full refresh adds the
    // members, groups, starter songs, feed and blocks, and runs when asked and every 5 minutes.
    private func requests(_ engineStep: () async -> Void) async -> [String] {
        SyncStub.log.removeAll()
        await engineStep()
        return SyncStub.log.map(\.key)
    }

    func testTheHalfMinuteRoundAsksOnlyForChangesAndAFullRefreshAddsTheRest() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        let cheap = await requests { await engine.syncLight() }
        XCTAssertEqual(cheap, ["GET churches/\(church)/changes"])
        let full = await requests { await engine.syncNow() }
        XCTAssertEqual(Set(full), ["GET churches/\(church)/members", "GET churches/\(church)/changes", "GET starter-songs",
                                   "GET churches/\(church)/teams/\(team)/posts", "GET blocks"])
    }

    /// Runs the foreground loop until it has asked for changes `rounds` times, and returns how many of those rounds were full.
    private func loop(_ engine: SyncEngine, rounds: Int) async -> (changes: Int, fulls: Int) {
        engine.interval = .milliseconds(1)
        SyncStub.log.removeAll()
        let loop = Task { await engine.run() }
        let deadline = ContinuousClock.now + .seconds(30)
        while SyncStub.log.filter({ $0.key == "GET churches/\(church)/changes" }).count < rounds, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        loop.cancel()
        await loop.value
        let keys = SyncStub.log.map(\.key)
        return (keys.filter { $0 == "GET churches/\(church)/changes" }.count, keys.filter { $0 == "GET blocks" }.count)
    }

    func testReturningToTheAppRefreshesInFullThenRunsLightRoundsUntilFiveMinutesHavePassed() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        engine.fullInterval = .seconds(3600)
        let (changes, fulls) = await loop(engine, rounds: 3)
        XCTAssertGreaterThanOrEqual(changes, 3)
        XCTAssertEqual(fulls, 1, "a full refresh moments ago does not skip the one on return, and the rounds after it are light")
    }

    func testOnceFiveMinutesHavePassedTheLoopRefreshesInFull() async {
        let (_, _, engine) = await signedIn()
        engine.fullInterval = .zero
        let (changes, fulls) = await loop(engine, rounds: 3)
        XCTAssertGreaterThanOrEqual(changes, 3)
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
        let daniel = Member(name: "Daniel Bakker", role: "Member")
        XCTAssertTrue(store.isTeammateReady(daniel))
        XCTAssertFalse(store.isReady(song), "my own mark is not set")
    }

    // MARK: An app the server no longer serves

    /// Captain's ask (PLS-125 item 6): the server names the oldest app it still serves, and the app says "update the app", not "offline".
    /// The 426 body is the shape the backend's `MinimumVersionTests` pins.
    func testAnAppTheServerNoLongerServesIsToldToUpdateNotOfflineAndKeepsItsQueue() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        let tooOld: (Data) -> (Int, String) = { _ in (426, #"{"reason":"This version of Play Skillfully is too old. Update the app to keep syncing.","minimumAppVersion":"1.2"}"#) }
        for key in SyncStub.routes.keys { SyncStub.routes[key] = tooOld }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = tooOld
        store.setReady(true, for: song)
        await engine.syncNow()
        XCTAssertEqual(engine.status, .updateRequired("1.2"))
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "an update answer is not a refusal: the change stays queued")
        XCTAssertNil(store.lastRefusal)

        stubChurch(role: "member")
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (204, "") }
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle, "once the server serves this app again, the queue goes up")
        XCTAssertEqual(store.outbox, [])
    }

    func testEveryRequestNamesTheAppVersion() async {
        let (_, _, engine) = await signedIn()
        SyncStub.log.removeAll()
        await engine.syncNow()
        let shown = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        XCTAssertNotNil(shown)
        XCTAssertFalse(SyncStub.log.isEmpty)
        XCTAssertTrue(SyncStub.log.allSatisfy { $0.appVersion == shown })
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
        XCTAssertEqual(engine.status, .offline)
        XCTAssertEqual(store.outbox, [.ready(sunday, song)], "offline keeps the change")
        XCTAssertTrue(store.isReady(song), "and the screens show it at once")

        let relaunched = ChurchStore(directory: dir)
        XCTAssertEqual(relaunched.outbox, [.ready(sunday, song)])

        SyncStub.offline = false
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        let calls = SyncStub.log.map(\.key)
        XCTAssertLessThan(calls.firstIndex(of: "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready")!,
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
        XCTAssertEqual(ChurchStore(directory: dir).outbox, [.removeService(sunday)], "a relaunch still holds it")
        await engine.syncNow()
        XCTAssertEqual(engine.status, .offline)

        SyncStub.offline = false
        SyncStub.routes["DELETE churches/\(church)/sundays/\(sunday)"] = { _ in (204, "") }
        // Once the delete is sent the server lists the date as deleted, as its changes feed does.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changesJSON().replacingOccurrences(of: #""id":"\#(self.sunday)","#, with: #""id":"\#(self.sunday)","deletedAt":"2026-10-30T11:00:00Z","#)) }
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
        XCTAssertEqual(ChurchStore(directory: dir).outbox, [.post(post.id)], "a relaunch sends the same post under the same id")

        SyncStub.offline = false
        var sent: [[String: Any]] = []
        let stored = #"{"id":"DDDDDDDD-0000-4000-8000-000000000001","teamID":"\#(team)","kind":"post","authorID":"\#(me)","authorName":"Anna Probe","body":"Please pray for my exam on Thursday.","keep":false,"pinned":false,"createdAt":"2026-10-30T17:24:54Z","praying":0,"prayingByMe":false}"#
        SyncStub.routes["POST churches/\(church)/teams/\(team)/posts"] = { body in
            sent.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            SyncStub.routes["GET churches/\(self.church)/teams/\(self.team)/posts"] = { _ in (200, "[\(stored)]") } // the feed now lists it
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
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        SyncStub.offline = true
        let service = store.thisSunday
        XCTAssertFalse(ChurchState.isServerID(service.id), "a church with no Sunday shows an empty one to fill")
        var lineup = Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")])
        lineup.scriptNote = "Pray first"
        store.saveLineup(lineup, for: service.id, publish: true)
        store.assign(["Keys": "Daniel Bakker", "Leader": "Anna Probe"], to: service.id)
        XCTAssertEqual(store.lineup.map(\.title), ["Holy, Holy, Holy", "Amazing Grace"], "stage mode and This Sunday read the store, offline")
        XCTAssertEqual(store.outbox, [.sunday(service.id), .lineup(service.id), .publish(service.id), .roles(service.id)])

        SyncStub.offline = false
        let newSunday = "AAAAAAAA-0000-4000-8000-000000000001"
        var created = 0
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            created += 1
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["source"] as? String, "public_domain")
            XCTAssertEqual(json["copyright"] as? String, "Public domain · Starter library")
            return (200, storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(created)"))
        }
        SyncStub.routes["POST churches/\(church)/sundays"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["teamID"] as? String, self.team)
            XCTAssertEqual(json["scriptNote"] as? String, "Pray first")
            return (200, #"{"roles":[],"songs":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)"}"#)
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/songs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let songs = json["songs"] as! [[String: Any]]
            XCTAssertEqual(songs.map { $0["songID"] as? String }, ["BBBBBBBB-0000-4000-8000-000000000001", "BBBBBBBB-0000-4000-8000-000000000002"])
            return (200, #"{"roles":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)","publishedAt":null,"songs":[{"notes":"","tempo":92,"songID":"BBBBBBBB-0000-4000-8000-000000000001","id":"CCCCCCCC-0000-4000-8000-000000000001","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"},{"notes":"","tempo":72,"songID":"BBBBBBBB-0000-4000-8000-000000000002","id":"CCCCCCCC-0000-4000-8000-000000000002","links":[],"key":"G","arrangement":[],"position":1,"timeSignature":"3\/4"}]}"#)
        }
        SyncStub.routes["POST churches/\(church)/sundays/\(newSunday)/publish"] = { _ in
            (200, #"{"roles":[],"scriptNote":"Pray first","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(self.team)","publishedAt":"2026-10-30T11:00:00Z","songs":[{"notes":"","tempo":92,"songID":"BBBBBBBB-0000-4000-8000-000000000001","id":"CCCCCCCC-0000-4000-8000-000000000001","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"},{"notes":"","tempo":72,"songID":"BBBBBBBB-0000-4000-8000-000000000002","id":"CCCCCCCC-0000-4000-8000-000000000002","links":[],"key":"G","arrangement":[],"position":1,"timeSignature":"3\/4"}]}"#)
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/roles"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let roles = json["roles"] as! [[String: String]]
            XCTAssertEqual(Set(roles.map { $0["roleName"]! + ":" + $0["userID"]! }), ["Keys:\(self.other)", "Leader:\(self.me)"])
            return (200, "{}")
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(created, 2)
        let order = SyncStub.log.map(\.key).filter { !$0.hasPrefix("GET") }
        XCTAssertEqual(order, ["POST churches/\(church)/sundays", "POST churches/\(church)/songs", "POST churches/\(church)/songs",
                               "PUT churches/\(church)/sundays/\(newSunday)/songs", "POST churches/\(church)/sundays/\(newSunday)/publish",
                               "PUT churches/\(church)/sundays/\(newSunday)/roles"])
        XCTAssertEqual(store.thisSunday.id, newSunday)
        XCTAssertEqual(store.thisSunday.lineup, .published)
        XCTAssertEqual(store.lineup(for: newSunday).entries.map(\.lineupSongID), ["CCCCCCCC-0000-4000-8000-000000000001", "CCCCCCCC-0000-4000-8000-000000000002"])
        XCTAssertEqual(store.songs.filter { $0.title == "Holy, Holy, Holy" }.count, 1, "the bundled hymn is replaced by the church's copy, not shown twice")
        XCTAssertFalse(store.songs.contains { $0.id == "holy" })
    }

    /// A server that keeps one new Sunday: it makes a church song for each save and answers `/changes` with the lineup it last saved.
    /// `duringSave` runs on the main actor while the given numbered lineup save is on its way, before the server answers it.
    private func stubNewSunday(duringSave: [Int: @MainActor () -> Void] = [:]) -> (sunday: String, saves: () -> [[String]]) {
        let newSunday = "AAAAAAAA-0000-4000-8000-000000000001"
        nonisolated(unsafe) var created = 0
        nonisolated(unsafe) var saves: [[String]] = []
        let answer = { [team] (songs: [String]) -> String in
            let rows = songs.enumerated().map { i, id in
                #"{"notes":"","tempo":72,"songID":"\#(id)","id":"CCCCCCCC-0000-4000-8000-00000000000\#(i)","links":[],"key":"G","arrangement":[],"position":\#(i),"timeSignature":"3\/4"}"#
            }.joined(separator: ",")
            return #"{"roles":[],"scriptNote":"","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(team)","songs":[\#(rows)]}"#
        }
        SyncStub.routes["POST churches/\(church)/sundays"] = { _ in (200, answer([])) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(newSunday)"] = { _ in (200, answer(saves.last ?? [])) }
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            created += 1
            return (200, storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(created)"))
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/songs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let songs = (json["songs"] as! [[String: Any]]).map { $0["songID"] as! String }
            saves.append(songs)
            if let edit = duringSave[saves.count] { DispatchQueue.main.sync { MainActor.assumeIsolated { edit() } } }
            return (200, answer(songs))
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(answer(saves.last ?? []))],"readyMarks":[],"songs":[]}"#)
        }
        return (newSunday, { saves })
    }

    /// Intent (task PREB-27): "its row stays visible and editable once the sync has run". A sheet opened on a starter hymn before its
    /// first save holds the bundled id, which leads nowhere afterwards; the store says what the hymn is called now.
    func testAHymnsBundledIDLeadsToItsChurchSongAfterTheFirstSave() async {
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let (sunday, _) = stubNewSunday()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.thisSunday.id)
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
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let (sunday, saves) = stubNewSunday(duringSave: [1: {
            var lineup = store.lineup(for: store.thisSunday.id)
            lineup.entries.append(LineupEntry(songID: "holy"))
            store.saveLineup(lineup, for: store.thisSunday.id)
        }])
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.thisSunday.id)

        await engine.syncNow()

        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(saves().map(\.count), [1, 2], "the lineup goes again with the hymn added during the first save")
        XCTAssertEqual(store.lineup(for: sunday).entries.count, 2, "the pull did not take the new entry away")
        XCTAssertEqual(store.lineup.map(\.title), ["Amazing Grace", "Holy, Holy, Holy"])
    }

    // MARK: A song save the phone gave up on

    private let firstChurchSong = "BBBBBBBB-0000-4000-8000-000000000001"
    private let songPost = "POST churches/E880D9ED-9385-4F35-9923-A58B20F4C554/songs"
    private let typed = Song(id: "typed-holy", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: ["Public domain"], chordPro: "{title: Holy}\n[D]Holy")

    /// The server as the backend's `createSong` answers: one stored song for each `clientID`, and a save with no key is always a new song.
    /// Answers what each save sent.
    private func stubOneSongPerKey() -> () -> [[String: Any]] {
        nonisolated(unsafe) var sent: [[String: Any]] = []
        nonisolated(unsafe) var stored: [String: String] = [:]
        nonisolated(unsafe) var made = 0
        SyncStub.routes[songPost] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent.append(json)
            let key = json["clientID"] as? String ?? UUID().uuidString
            if stored[key] == nil {
                made += 1
                stored[key] = storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(made)")
            }
            return (200, stored[key]!)
        }
        return { sent }
    }

    /// A leader whose church has no songs yet: the save this test sends is the first the server hears of.
    private func leaderWithNoSongs() async -> (ChurchStore, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        return (store, engine)
    }

    /// Intent (task PREB-32): "A song save the phone repeats after its 20-second timeout leaves one church song on the server, not two."
    /// The server stored the first send and its answer never came, so every try has to say it is the same save, after a relaunch too.
    func testASongSaveRepeatedAfterATimeoutCarriesItsKeyAndLeavesOneSong() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        SyncStub.lostAnswers = [songPost]
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(engine.status, .offline, "the phone gave up on the answer")
        XCTAssertEqual(store.outbox, [.song(typed.id)], "and keeps the save to send again")
        let key = sent().first?["clientID"] as? String
        XCTAssertNotNil(UUID(uuidString: key ?? ""), "the first send carries a key that is not made from the title")
        XCTAssertEqual(ChurchStore(directory: dir).state.sync?.songClientIDs?[typed.id], key, "a relaunch sends the same save")

        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().map { $0["clientID"] as? String }, [key, key])
        XCTAssertEqual(store.state.customSongs.map(\.id), [firstChurchSong], "the one church song, under the server's id")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PUT") }, "nothing changed since the first save, so nothing more goes")
    }

    /// A local id comes from the title, so it names a new song again once the first has the server's id. That song is a new save.
    func testALaterSongWithTheSameLocalIDIsANewSongOnTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        store.add(typed)
        await engine.syncNow()
        var later = typed
        later.chordPro = "{title: Holy}\n[G]Another song called Holy"
        store.add(later)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(Set(sent().compactMap { $0["clientID"] as? String }).count, 2, "two saves carry two keys")
        XCTAssertEqual(store.state.customSongs.map(\.chordPro), [typed.chordPro, later.chordPro], "neither took the other's words")
    }

    /// Intent (task PREB-35): "keeps showing its chart after the server answers its first save". An open chart holds the local id, which
    /// leads to the church song until a later song with the same title takes that id. That song's chart then opens on its own words.
    func testALocalIDLeadsToItsChurchSongUntilALaterSongTakesIt() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSongPerKey()
        store.add(typed)
        XCTAssertEqual(store.currentSongID(typed.id), typed.id, "nothing has been renamed yet")
        await engine.syncNow()
        XCTAssertEqual(store.currentSongID(typed.id), firstChurchSong, "the open chart finds the church song")

        XCTAssertEqual(store.newSongID(ccli: nil, title: typed.title), typed.id, "the title's local id is free again")
        var later = typed
        later.chordPro = "{title: Holy}\n[G]Another song called Holy"
        store.add(later)
        XCTAssertEqual(store.currentSongID(typed.id), typed.id, "the later song's chart opens on the later song")
        await engine.syncNow()
        XCTAssertEqual(store.song(store.currentSongID(typed.id))?.chordPro, later.chordPro, "and follows it to its own church song")
    }

    /// An edit made after the phone gave up: the server answers the repeat with the older copy it stored, and that copy must not
    /// replace the edit. It reaches the server as a change on the version the first save made.
    func testAnEditMadeAfterTheAppGaveUpOnTheFirstSaveReachesTheOneSong() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        SyncStub.lostAnswers = [songPost]
        store.add(typed)
        await engine.syncNow()
        var edited = typed
        edited.bpm = 96
        store.saveEdited(edited)

        nonisolated(unsafe) var puts: [[String: Any]] = []
        let id = firstChurchSong
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            puts.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, storedSong(from: body, id: id, version: 2))
        }
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().count, 2)
        XCTAssertEqual(puts.first?["baseVersion"] as? Int, 1)
        XCTAssertEqual(puts.first?["tempo"] as? Int, 96)
        XCTAssertNil(puts.first?["clientID"], "the key belongs to the first save")
        XCTAssertEqual(store.song(id)?.bpm, 96, "the edit stays on the phone")
        XCTAssertEqual(store.state.customSongs.count, 1)
        XCTAssertEqual(store.state.sync?.songVersions[id], 2)
    }

    /// The same edit while another leader has already changed the stored song: nothing is overwritten, and the person is asked.
    func testAnEditMadeAfterTheAppGaveUpAsksWhenTheStoredSongHasMovedOn() async {
        let (store, engine) = await leaderWithNoSongs()
        SyncStub.lostAnswers = [songPost]
        let id = firstChurchSong
        SyncStub.routes[songPost] = { body in
            var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            json["chordpro"] = "{title: Holy}\n[D]Holy theirs"
            return (200, storedSong(from: try! JSONSerialization.data(withJSONObject: json), id: id, version: 2))
        }
        store.add(typed)
        await engine.syncNow()
        var edited = typed
        edited.bpm = 96
        store.saveEdited(edited)

        let theirs = storedSong(from: try! JSONEncoder().encode(store.state.songBody(typed, baseVersion: nil)), id: id, version: 2).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            XCTAssertEqual((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["baseVersion"] as? Int, 1)
            return (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        let conflict = store.conflicts.first
        XCTAssertEqual(conflict?.mine.bpm, 96)
        XCTAssertEqual(conflict?.theirs.chordPro.contains("Holy theirs"), true)
    }

    /// An edit made while the first save is on its way was left out of that request; the server's answer must not replace it either.
    func testAnEditMadeWhileTheFirstSaveIsOnItsWayReachesTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSongPerKey()
        let plain = SyncStub.routes[songPost]!
        let edit: @MainActor () -> Void = { [typed] in
            var edited = typed
            edited.bpm = 96
            store.saveEdited(edited)
        }
        SyncStub.routes[songPost] = { body in
            DispatchQueue.main.sync { MainActor.assumeIsolated { edit() } }
            return plain(body)
        }
        nonisolated(unsafe) var puts: [[String: Any]] = []
        let id = firstChurchSong
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            puts.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, storedSong(from: body, id: id, version: 2))
        }
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(puts.map { $0["tempo"] as? Int }, [96], "one change, carrying the edit")
        XCTAssertEqual(store.song(id)?.bpm, 96)
    }

    // MARK: A new Sunday's save the phone gave up on

    private let firstSunday = "AAAAAAAA-0000-4000-8000-000000000001"
    private let sundayPost = "POST churches/E880D9ED-9385-4F35-9923-A58B20F4C554/sundays"

    /// The server as the backend's `createSunday` answers: one stored Sunday for each `clientID`, and a save with no key is always a new Sunday.
    /// A `PATCH` changes the stored words, and `/changes` answers with them. Answers what each save sent.
    private func stubOneSundayPerKey() -> () -> [[String: Any]] {
        nonisolated(unsafe) var sent: [[String: Any]] = []
        nonisolated(unsafe) var stored: [String: String] = [:]
        nonisolated(unsafe) var made = 0
        let first = firstSunday
        SyncStub.routes[sundayPost] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent.append(json)
            let key = json["clientID"] as? String ?? UUID().uuidString
            if stored[key] == nil {
                made += 1
                stored[key] = storedSunday(from: body, id: "AAAAAAAA-0000-4000-8000-00000000000\(made)")
            }
            return (200, stored[key]!)
        }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(first)"] = { body in
            let key = stored.keys.first!
            stored[key] = storedSunday(from: body, id: first, teamID: self.team)
            return (200, stored[key]!)
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(first)/songs"] = { _ in (200, stored.values.first!) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(stored.values.joined(separator: ","))],"readyMarks":[],"songs":[]}"#)
        }
        return { sent }
    }

    /// Intent (task PREB-36): "A new Sunday's save that the phone repeats after its 20-second timeout leaves one Sunday on the server, not several."
    /// The server stored the first send and its answer never came, so every try has to say it is the same save, after a relaunch too.
    func testASundaySaveRepeatedAfterATimeoutCarriesItsKeyAndLeavesOneSunday() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSundayPerKey()
        SyncStub.lostAnswers = [sundayPost]
        let local = store.thisSunday.id
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: local)
        await engine.syncNow()
        XCTAssertEqual(engine.status, .offline, "the phone gave up on the answer")
        XCTAssertEqual(store.outbox, [.sunday(local), .lineup(local)], "and keeps the save to send again")
        let key = sent().first?["clientID"] as? String
        XCTAssertNotNil(UUID(uuidString: key ?? ""), "the first send carries a key that is not made from the date")
        XCTAssertEqual(ChurchStore(directory: dir).state.sync?.sundayClientIDs?[local], key, "a relaunch sends the same save")

        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().map { $0["clientID"] as? String }, [key, key])
        XCTAssertEqual(store.state.services?.map(\.id), [firstSunday], "the one Sunday, under the server's id")
        XCTAssertEqual(store.state.sync?.sundayClientIDs?[local], nil, "the key is done once the server answers")
        XCTAssertEqual(store.lineup(for: firstSunday).scriptNote, "Pray first")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PATCH") }, "nothing changed since the first save, so nothing more goes")
    }

    /// A note typed after the phone gave up: the server answers the repeat with the older copy it stored, and that copy must not replace
    /// the note. It reaches the server as a change on the one Sunday.
    func testAScriptNoteTypedAfterTheAppGaveUpOnTheFirstSundaySaveReachesTheOneSunday() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSundayPerKey()
        SyncStub.lostAnswers = [sundayPost]
        let local = store.thisSunday.id
        store.saveLineup(Lineup(), for: local)
        await engine.syncNow()
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: local)

        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().count, 2)
        let patches = SyncStub.log.filter { $0.key == "PATCH churches/\(church)/sundays/\(firstSunday)" }.map { try! JSONSerialization.jsonObject(with: $0.body) as! [String: Any] }
        XCTAssertEqual(patches.map { $0["scriptNote"] as? String }, ["Pray first"], "one change, carrying the note")
        XCTAssertNil(patches.first?["clientID"], "the key belongs to the first save")
        XCTAssertEqual(store.state.services?.map(\.id), [firstSunday])
        XCTAssertEqual(store.lineup(for: firstSunday).scriptNote, "Pray first", "the note stays on the phone through the pull")
    }

    func testStaleSongEditKeepsBothVersionsAsksAndSendsMineOnTheNewVersionWhenChosen() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n[D]Holy mine"
        mine.credits = ["Public domain"]
        store.saveEdited(mine)
        XCTAssertEqual(store.outbox, [.song(song)])
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["baseVersion"] as? Int, 1)
            return (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(theirs)]}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "a conflict is answered, not retried")
        let conflict = try! XCTUnwrap(store.conflicts.first)
        XCTAssertTrue(conflict.mine.chordPro.contains("Holy mine"))
        XCTAssertTrue(conflict.theirs.chordPro.contains("Holy theirs"))
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy theirs"), "theirs is in the library while the person decides")
        XCTAssertEqual(store.revisions(of: song).count, 3, "my save, mine again after the clash, and theirs: nothing is lost")

        let saved = theirs.replacingOccurrences(of: #""version":2"#, with: #""version":3"#).replacingOccurrences(of: "Holy theirs", with: "Holy mine")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["baseVersion"] as? Int, 2, "mine is sent as a change on top of theirs")
            XCTAssertTrue((json["chordpro"] as! String).contains("Holy mine"))
            return (200, saved)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(saved)]}"#) }
        store.resolve(conflict, keepingMine: true)
        await engine.syncNow()
        XCTAssertEqual(store.conflicts, [])
        XCTAssertEqual(store.outbox, [])
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy mine"))
        XCTAssertEqual(store.state.sync?.songVersions[song], 3)
    }

    func testAChangeTheServerRefusesIsDroppedAndTheRestOfTheQueueStillGoes() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        store.setReady(true, for: song)
        store.update(song) { $0.capo = 2 }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (403, #"{"error":true,"reason":"Not allowed"}"#) }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["capo"] as? Int, 2)
            return (200, #"{"songID":"\#(self.song)","capo":2,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.lastRefusal, "Not allowed")
        XCTAssertEqual(engine.status, .idle)
    }

    /// Intent (PLS-7, the captain's answer): "No Pray button and no expiry anywhere". A post goes through the outbox and the local post
    /// becomes the server's; a Pray tap or Keep switch left in an outbox from before is dropped unsent. The answer is the live test
    /// server's for a post, which still carries keep, praying and prayingByMe for older builds.
    func testAPostGoesThroughTheOutboxAndAnOldPrayTapOrKeepSwitchIsDroppedUnsent() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        XCTAssertEqual(store.feed().count, 0, "the sample posts are gone once there is a church")
        SyncStub.offline = true
        let post = store.post(.post, body: "Pray for us")
        store.mutate { $0.sync?.outbox += [.praying(post.id), .keep(post.id)] }
        XCTAssertEqual(store.outbox, [.post(post.id), .praying(post.id), .keep(post.id)])
        XCTAssertEqual(store.feed().map(\.body), ["Pray for us"])
        SyncStub.offline = false
        let server = "DDDDDDDD-0000-4000-8000-000000000001"
        let dto = #"{"pinned":false,"praying":0,"authorID":"\#(me)","authorName":"Anna Probe","teamID":"\#(team)","kind":"post","id":"\#(server)","prayingByMe":false,"body":"Pray for us","keep":false,"createdAt":"2026-10-30T10:55:56Z"}"#
        var sent: [[String: Any]] = []
        SyncStub.routes["POST churches/\(church)/teams/\(team)/posts"] = { body in
            sent.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, dto)
        }
        SyncStub.routes["GET churches/\(church)/teams/\(team)/posts"] = { _ in (200, "[\(dto)]") }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent.map { $0["kind"] as? String }, ["post"])
        XCTAssertEqual(sent.first.map { Set($0.keys) }, ["kind", "body", "clientID"], "no keep or verse goes with a post")
        let keys = SyncStub.log.map(\.key)
        XCTAssertFalse(keys.contains { $0.contains("praying") || $0.hasPrefix("PATCH") }, "\(keys)")
        XCTAssertEqual(store.feed().map(\.id), [server])
        XCTAssertEqual(store.feed().first?.kind, .post)
    }

    /// Intent (PREB-25): "When the server ends a person's session while This Sunday is on screen and their church has no Sunday saved,
    /// the app goes back to Welcome without crashing." This Sunday reads the first service while the app changes over to Welcome.
    func testASessionEndedWithNoSundaySavedShowsFirstRunAndStillHasASundayToRead() async {
        let (store, account, engine) = await signedIn(role: "member", changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        XCTAssertEqual(store.state.services, [], "the church has no Sunday, and that is what is saved")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        XCTAssertNil(store.identity, "first run shows")
        XCTAssertFalse(store.services.isEmpty, "This Sunday still has a service to read")
    }

    func testWithoutAChurchNothingIsQueuedAndTheSampleChurchWorksAsBefore() {
        let store = ChurchStore(directory: dir, reset: true)
        store.setReady(true, for: "holy")
        store.update("holy") { $0.capo = 1 }
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.thisSunday.id, SampleChurch.schedule[0].id)
        XCTAssertEqual(store.lineup.count, 5)
    }

    func testCaseOnlyRenameOfAPersonIsAllowedWhenExcludingTheirCurrentName() async {
        let (store, account, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Sam Drums"])
        // Before the fix: canAddPerson("Maya Keys", excluding: "maya keys") would return false because
        // both lowercase to "maya keys", and the duplicate check would reject it.
        // After the fix: canAddPerson checks $0.lowercased() != excludingLower to exclude the old name.
        // So renaming "maya keys" to "Maya Keys" (case-only) is allowed.
        XCTAssertTrue(store.canAddPerson("Maya Keys", excluding: "maya keys"), "case-only rename to capitalized should be allowed when excluding the old lowercase version")
        XCTAssertTrue(store.canAddPerson("MAYA KEYS", excluding: "maya keys"), "case-only rename to uppercase should be allowed when excluding the old lowercase version")
        // Without the excluding parameter, the name is blocked because it matches an existing person.
        XCTAssertFalse(store.canAddPerson("Maya Keys"), "name matching existing person should be blocked when not excluding")
        XCTAssertFalse(store.canAddPerson("Sam Drums"), "name of existing person should be blocked")
    }

    // MARK: Drawings

    // Intent (PLS-107, the captain: "draw notes ... during practice or rehearsal"; piece 2, PLS-110): a drawing on a group's song follows the
    // person to their other devices as a song note, a leader can share one with the team on a lineup song, and teammates see it read-only until it
    // is unshared. The notes' shapes are the backend's `NoteDTO` and the `/changes` tombstones (PLS-109, merged).
    private let note1 = "DDDDDDDD-0000-4000-8000-000000000001"
    private let note2 = "DDDDDDDD-0000-4000-8000-000000000002"
    private let inkPath = "churches/E880D9ED-9385-4F35-9923-A58B20F4C554/songs/4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03/notes"

    private func inkGroup(_ x: CGFloat) -> InkGroup {
        let points = [CGPoint(x: x, y: 1), CGPoint(x: x + 2, y: 3)].enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) / 10, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let drawing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))])
        return InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: drawing.dataRepresentation())
    }

    /// The server's answer to a note's save: the body it was sent, stored under its own id for this author.
    private func storedNote(from body: Data, id: String, authorID: String, lineupSongID: String? = nil) -> String {
        let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        var out: [String: Any] = ["id": id, "songID": song, "authorID": authorID, "sectionIndex": 0, "lineIndex": 0, "updatedAt": "2026-11-07T10:00:00Z",
                                  "body": json["body"] as? String ?? "", "shared": json["shared"] as? Bool ?? false]
        if let ls = lineupSongID ?? json["lineupSongID"] as? String { out["lineupSongID"] = ls }
        return String(decoding: try! JSONSerialization.data(withJSONObject: out), as: UTF8.self)
    }

    private func tombstone(_ id: String) -> String {
        #"{"id":"\#(id)","songID":"\#(song)","sectionIndex":0,"lineIndex":0,"body":"","shared":false,"deletedAt":"2026-11-07T10:05:00Z"}"#
    }

    private func changes(notes: String, serverTime: String = "2026-10-30T11:00:00Z") -> String {
        #"{"notes":[\#(notes)],"serverTime":"\#(serverTime)","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#
    }

    func testADrawingOnAChurchSongGoesUpAsANoteAndComesBackOnThisPersonsOtherDevice() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var posted: [String] = [], stored = ""
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            posted.append(json["body"] as! String)
            XCTAssertEqual(json["lineupSongID"] as? String, self.lineupSong, "a note on this Sunday's song names its lineup song, so a leader can share it later")
            XCTAssertEqual(json["shared"] as? Bool, false)
            stored = self.storedNote(from: body, id: self.note1, authorID: self.me)
            return (200, stored)
        }
        let group = inkGroup(1)
        store.setInk([group], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
        let sent = try XCTUnwrap(InkLayer.note(in: try XCTUnwrap(posted.first)))
        XCTAssertEqual(sent.key, "D")
        XCTAssertEqual(sent.groups, [group])
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)

        // The same person's other device finds the drawing in the changes feed, in the key it was drawn in, as their own.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: stored)) }
        let other = await device(at: dir.appendingPathComponent("other"))
        await other.2.syncNow()
        XCTAssertEqual(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups, [group])
        XCTAssertEqual(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)
        XCTAssertNil(other.0.ink(song, key: "E", capo: 0, lyricsOnly: false))
        XCTAssertEqual(other.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false), [], "my own drawing is not a teammate's")

        // A second stroke patches the same note; erased to nothing, the note is deleted and the tombstone takes it off the other device.
        var patched: [String] = []
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            patched.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["body"] as! String)
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong))
        }
        let second = inkGroup(5)
        store.setInk([group, second], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(InkLayer.note(in: patched.last ?? "")?.groups, [group, second])
        XCTAssertEqual(posted.count, 1, "the note is made once")

        var deleted = 0
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            // From here the server's feed carries the note's tombstone.
            SyncStub.routes["GET churches/\(self.church)/changes"] = { _ in (200, self.changes(notes: self.tombstone(self.note1), serverTime: "2026-10-30T11:01:00Z")) }
            return (204, "")
        }
        store.setInk([], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(deleted, 1)
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false))
        await other.2.syncNow()
        XCTAssertNil(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "the tombstone took it off the other device")
    }

    func testALeaderSharesADrawingOnALineupSongAndTeammatesSeeItReadOnlyUntilItIsUnshared() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var stored = "", sharedSent: [Bool] = [], made = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            // The leader's note first; a later one (the teammate's own) gets its own id.
            made += 1
            let answer = self.storedNote(from: body, id: made == 1 ? self.note1 : self.note2, authorID: self.me)
            if made == 1 { stored = answer }
            return (200, answer)
        }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            sharedSent.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["shared"] as! Bool)
            stored = self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong)
            return (200, stored)
        }
        let group = inkGroup(2)
        store.setInk([group], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        store.setInkShared(true, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(sharedSent, [true], "the note already names the lineup song, so sharing is one change to it")
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.shared, true)
        XCTAssertNil(store.lastRefusal)

        // A teammate's phone gets the note in the changes feed, by its author: it shows under their own ink, in the leader's key, and is never theirs.
        let theirs = stored.replacingOccurrences(of: me, with: other)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: theirs)) }
        let mate = await device(at: dir.appendingPathComponent("mate"))
        await mate.2.syncNow()
        let seen = try XCTUnwrap(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).first)
        XCTAssertEqual(seen.groups, [group])
        XCTAssertEqual(seen.author, "Daniel Bakker")
        XCTAssertEqual(seen.authorFirstName, "Daniel")
        XCTAssertNil(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "not their own drawing")
        XCTAssertEqual(mate.0.sharedInk(song, key: "E", capo: 0, lyricsOnly: false), [], "shown only in the key it was drawn in")
        XCTAssertEqual(mate.0.otherInk(song, key: "E", capo: 0, lyricsOnly: false)?.key, "D", "and the badge offers the way back to it")
        mate.0.setInk([inkGroup(9)], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).first?.groups, [group], "their own ink goes over it, never into it")
        await mate.2.syncNow()
        XCTAssertEqual(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note2, "their own drawing is its own note")

        // Unshared: the leader's phone turns shared off on the note; the teammate gets a tombstone and the drawing leaves, their own staying.
        store.setInkShared(false, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await engine.syncNow()
        XCTAssertEqual(sharedSent, [true, false])
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: self.tombstone(self.note1), serverTime: "2026-10-30T11:01:00Z")) }
        await mate.2.syncNow()
        XCTAssertEqual(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false), [])
        XCTAssertNotNil(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "their own drawing stays")
    }

    func testSharingADrawingWhoseNoteNamesNoLineupSongMakesTheNoteAgainOnTheLineupSong() async {
        // The song is on no lineup when the drawing is made, so its note names no lineup song.
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songJSON)]}"#)
        await engine.syncNow()
        var calls: [String] = []
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            calls.append("POST \(json["lineupSongID"] as? String ?? "-") \(json["shared"] as! Bool)")
            return (200, self.storedNote(from: body, id: calls.count == 1 ? self.note1 : self.note2, authorID: self.me))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in calls.append("DELETE 1"); return (204, "") }
        store.setInk([inkGroup(4)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(calls, ["POST - false"])
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.lineupSongID)

        // The lineup arrives with the song on it and the leader shares. The server cannot move a note onto a lineup song, so the note is made again.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changesJSON()) }
        await engine.syncNow()
        XCTAssertEqual(store.thisSundayLineupSongID(song), lineupSong)
        store.setInkShared(true, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await engine.syncNow()
        XCTAssertEqual(calls, ["POST - false", "DELETE 1", "POST \(lineupSong) true"])
        let layer = store.ink(song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(layer?.noteID, note2)
        XCTAssertEqual(layer?.shared, true)
        XCTAssertNil(layer?.replacesNoteID)
        XCTAssertNil(store.lastRefusal)
    }

    func testADrawingOnAHymnTheServerHasNotHeardOfStaysHereAndGoesUpOnceTheLineupSavesTheHymn() async {
        let (store, _, engine) = await signedIn(changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let group = inkGroup(3)
        store.setInk([group], for: "grace", key: "G", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [], "a bundled hymn is not on the server, so its drawing stays on this device")
        _ = stubNewSunday()
        let serverID = "BBBBBBBB-0000-4000-8000-000000000001"
        var posted: [String?] = []
        SyncStub.routes["GET churches/\(church)/songs/\(serverID)/notes"] = { _ in (200, "[]") }
        SyncStub.routes["POST churches/\(church)/songs/\(serverID)/notes"] = { body in
            posted.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["lineupSongID"] as? String)
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me).replacingOccurrences(of: self.song, with: serverID))
        }
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.thisSunday.id)
        await engine.syncNow()
        XCTAssertEqual(store.currentSongID("grace"), serverID)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(posted, ["CCCCCCCC-0000-4000-8000-000000000000"], "the hymn became a church song on the lineup, and its drawing went with it")
        XCTAssertEqual(store.ink(serverID, key: "G", capo: 0, lyricsOnly: false)?.groups, [group])
        XCTAssertEqual(store.ink(serverID, key: "G", capo: 0, lyricsOnly: false)?.noteID, note1)
        XCTAssertNil(store.ink("grace", key: "G", capo: 0, lyricsOnly: false))
    }

    func testAFirstSendTheServerAnsweredAfterThePhoneGaveUpIsTakenOverNotMadeTwice() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var made: [String] = [], patched = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[\(made.joined(separator: ","))]") }
        SyncStub.routes["POST \(inkPath)"] = { body in made.append(self.storedNote(from: body, id: self.note1, authorID: self.me)); return (200, made.last!) }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            patched += 1
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong))
        }
        SyncStub.lostAnswers = ["POST \(inkPath)"]
        store.setInk([inkGroup(6)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.ink(song)], "the answer never came, so the change waits")
        XCTAssertEqual(made.count, 1, "but the server made the note")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(made.count, 1, "the note of this view is taken over, not made again")
        XCTAssertEqual(patched, 1)
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)
    }

    func testADrawingStillQueuedWinsOverTheServersOlderCopyOfIt() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.offline = true
        let mine = inkGroup(7)
        store.setInk([mine], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.ink(song)])
        // A pull that lands while the send is queued (this person drew during the fetch) carries the server's older copy of the drawing.
        let older = try XCTUnwrap(InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [inkGroup(8)]).noteBody)
        let body = try JSONSerialization.data(withJSONObject: ["body": older, "shared": false])
        let data = Data(changes(notes: storedNote(from: body, id: note1, authorID: me)).utf8)
        store.applyChanges(try XCTUnwrap(APIClient.decode(ChangesDTO.self, from: data)))
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups, [mine], "what was drawn here stands until it is sent")
    }
}

/// The server's answer to a song's save, in the live server's shape: the body it was sent, stored under its own id.
private func storedSong(from body: Data, id: String, version: Int = 1) -> String {
    var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    json["id"] = id
    json["version"] = version
    json["starter"] = false
    json["archived"] = false
    json["publisher"] = json["publisher"] ?? ""
    return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
}

/// The server's answer to a Sunday's save, in the live server's shape: the body it was sent, stored under its own id.
private func storedSunday(from body: Data, id: String, teamID: String? = nil) -> String {
    var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    json["id"] = id
    json["teamID"] = teamID ?? json["teamID"]
    json["title"] = ""
    json["songs"] = [Any]()
    json["roles"] = [Any]()
    json["clientID"] = nil
    return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
}

/// A server for sync tests: answers from a table of closures keyed "METHOD path", keeps each request, and can drop off the network.
final class SyncStub: URLProtocol, @unchecked Sendable {
    struct Call { var key: String; var query: String?; var body: Data; var appVersion: String? = nil }
    nonisolated(unsafe) static var routes: [String: (Data) -> (Int, String)] = [:]
    nonisolated(unsafe) static var log: [Call] = []
    nonisolated(unsafe) static var offline = false
    /// Requests the server handles once while the phone never gets the answer, as when the app's timeout ends the request.
    nonisolated(unsafe) static var lostAnswers: Set<String> = []
    static func reset() { routes = [:]; log = []; offline = false; lostAnswers = [] }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; body.append(buffer, count: n) }
            stream.close()
        }
        let key = "\(request.httpMethod ?? "GET") \(request.url!.path.dropFirst())"
        if Self.offline {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        Self.log.append(Call(key: key, query: request.url!.query, body: body, appVersion: request.value(forHTTPHeaderField: "X-App-Version")))
        let (status, text) = Self.routes[key]?(body) ?? (404, #"{"error":true,"reason":"Not found"}"#)
        if Self.lostAnswers.remove(key) != nil {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
