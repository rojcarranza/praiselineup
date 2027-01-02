// `SyncLiveTests` (a leader and a member through the real engine against a local server named by `PL_SYNC_SERVER`, a tempo and key a leader
// saves for the team from a chart keeping the date published on the server with its publish time and reaching the member, a tempo a member
// saves for the team from a chart reaching the leader with nothing refused, the sets of a published setlist reaching the member at once and
// its script note with the publish, people without the app added, assigned, linked by a leader, linked on joining by an exact name and
// removed, a removal after a service started earlier today leaving the name on it on the leader's phone, on the server and on a member's
// phone, a drawing over 16 KB following the leader to another device and reaching a member when shared until unshared, and a member's
// report reaching the leader's review list, where Keep and Remove reach the server, and two people who sign in without a name each seeing
// their own part, only their own post as theirs and a block for the other account alone, and three leaders in stage mode on one date, where
// a page turn or tap that waited on the phone, or another leader's late exit, neither takes over nor ends the next leader's set, and a date
// keeping the key, tempo and time it was planned with after its songs change, and its chords after the name of a song's key is corrected,
// and a leader's setlist, tempo, note and parts reaching the server after another leader removed what they name, and, in
// `SyncLiveTests+CatalogKeys`, a licensed song's key keeping its chords when the owner corrects its name while the key is on its way, which
// needs an owner's id too, and, in `SyncLiveTests+SongSettings`, one setting of a song and one word of an event changed on a phone that has
// not read the newer others leaving those on the server, and, in `SyncLiveTests+SharedLists`, away days, parts and a person without the app
// changed on two phones all staying, and a post reported while out of the group showing again after joining again; skipped when no local server is named or it is unreachable; it never uses the
// shared test server)

import PencilKit
import StarterSongs
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (captain's backend plan, piece 6): with two people online, a ready mark reaches the leader and a published lineup reaches the
/// member. This runs the real app code (store, outbox, engine) for a leader and a member against the live test server; it is skipped
/// when no local server is named or it cannot be reached, and each run uses its own people and church.
@MainActor
final class SyncLiveTests: XCTestCase {
    struct Person {
        var store: Store
        var account: AccountModel
        var engine: SyncEngine
    }

    /// The server these tests talk to: a local one on this Mac with a throwaway database of its own (`ios/Tools/with_local_server.sh`), named
    /// by TEST_RUNNER_PL_SYNC_SERVER. They never fall back to the shared test server, which keeps the church's real songs.
    private static var server: URL {
        ProcessInfo.processInfo.environment["PL_SYNC_SERVER"].flatMap(URL.init(string:)) ?? URL(string: "http://127.0.0.1:1")!
    }

    func requireLocalServer() async throws {
        let address = ProcessInfo.processInfo.environment["PL_SYNC_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PL_SYNC_SERVER is not set; run these through ios/Tools/with_local_server.sh")
        var health = URLRequest(url: Self.server.appendingPathComponent("health"), timeoutInterval: 25)
        health.httpMethod = "GET"
        guard let (_, response) = try? await URLSession.shared.data(for: health), (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw XCTSkip("The local server at \(address) cannot be reached.")
        }
    }

    private var dirs: [URL] = []
    override func tearDown() async throws { for dir in dirs { try? FileManager.default.removeItem(at: dir) } }

    /// Each phone's clock stands still, so it syncs only when a test says so. On the real clock the round an edit asks for 1.5 seconds later
    /// can come while another phone saves on a busy Mac, and the phone has then read a change the test says it has not.
    func person(_ tag: String, session: URLSession = .shared, server: URL? = nil) -> Person {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-live-\(UUID().uuidString)", isDirectory: true)
        dirs.append(dir)
        let store = Store(directory: dir)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: server ?? Self.server, session: session)
        return Person(store: store, account: account, engine: SyncEngine(store: store, account: account, clock: ManualClock()))
    }

    /// One phone's way to the live route, which can lose its network.
    @MainActor
    private final class Network: LiveLink {
        var offline = false
        private let server: ServerLiveLink
        init(_ server: ServerLiveLink) { self.server = server }
        func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws {
            if offline { throw APIError(status: nil, message: "offline") }
            try await server.send(position, lead: lead, run: run)
        }
        func read() async throws -> LivePosition? { try await server.read() }
    }

    /// Intent (proofs/tla/FollowTheLeader.tla, issues #1353, #1354 and #1355): a page turn or tap that waited on the phone never takes
    /// over from the next leader, another leader's late exit never ends their set, and two phones do not both say they lead once both
    /// heard from the server. A tap that is slow on its way counts as made later, so it can take the lead. Three phones signed in as one leader are three leaders to the
    /// server, which tells them apart by sign-in.
    func testALateTurnTapOrExitLeavesTheNextLeaderLeading() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let anna = person("anna")
        let ben = person("ben")
        let cara = person("cara")
        await anna.account.signInForTest(id: "live-leader-\(run)", name: "Lea Leader")
        let created = await anna.account.createGroup(name: "Stage check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, anna.account.failure ?? "")
        await anna.engine.syncNow()
        anna.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: anna.store.nextDate.id, publish: true)
        await anna.engine.syncNow()
        XCTAssertEqual(anna.store.outbox, [], anna.store.lastRefusal ?? "")
        for other in [ben, cara] {
            await other.account.signInForTest(id: "live-leader-\(run)", name: "Lea Leader")
            await other.engine.syncNow()
        }
        let church = try XCTUnwrap(anna.store.state.account?.church?.id.uuidString)
        let date = anna.store.nextDate.id
        let songs = anna.store.lineup.map(\.id)

        func stage(_ phone: Person) -> (follow: LeaderFollow, network: Network, session: StageSession) {
            let network = Network(ServerLiveLink(api: phone.account.api, path: "churches/\(church)/sundays/\(date)/live"))
            let follow = LeaderFollow(
                role: .leader, link: network, interval: .milliseconds(50), queueEnd: { phone.store.enqueue(.liveEnd(date, run: $0.name)) })
            return (follow, network, StageSession(count: songs.count))
        }
        func place(_ index: Int) -> LivePosition { LivePosition(songID: songs[index], index: index, page: 0) }
        let a = stage(anna)
        let b = stage(ben)
        let c = stage(cara)

        await a.follow.pollOnce(a.session, songIDs: songs)
        await a.follow.settled()
        await b.follow.pollOnce(b.session, songIDs: songs)
        XCTAssertTrue(a.follow.isLeadingLive)
        XCTAssertTrue(b.follow.following)

        // A page turn made offline, before the next leader's tap.
        a.network.offline = true
        a.session.go(to: 1)
        a.follow.turned(place(1))
        b.follow.takeLead(session: b.session, songIDs: songs)
        await b.follow.settled()
        a.network.offline = false
        await a.follow.settled()
        await b.follow.pollOnce(b.session, songIDs: songs)
        XCTAssertTrue(b.follow.isLeadingLive, "the late turn did not take the lead back")
        XCTAssertFalse(a.follow.isLeadingLive, "two phones never both say they lead")
        XCTAssertTrue(a.follow.following)
        await a.follow.pollOnce(a.session, songIDs: songs)
        XCTAssertEqual(a.session.index, 0)

        // A tap made offline, before another leader's tap.
        await c.follow.pollOnce(c.session, songIDs: songs)
        a.network.offline = true
        a.follow.takeLead(session: a.session, songIDs: songs)
        try await Task.sleep(for: .seconds(1))
        c.session.go(to: 1)
        c.follow.turned(place(1))
        c.follow.takeLead(session: c.session, songIDs: songs)
        await c.follow.settled()
        a.network.offline = false
        await a.follow.settled()
        await c.follow.pollOnce(c.session, songIDs: songs)
        XCTAssertTrue(c.follow.isLeadingLive, "the earlier tap did not take the lead from the later one")
        XCTAssertFalse(a.follow.isLeadingLive)

        // An end that is sent after the next leader took the lead.
        c.follow.stop()
        while !cara.store.outbox.contains(where: { if case .liveEnd(date, _) = $0 { true } else { false } }) { await Task.yield() }
        await b.follow.pollOnce(b.session, songIDs: songs)
        b.follow.takeLead(session: b.session, songIDs: songs)
        await b.follow.settled()
        await cara.engine.syncNow()
        XCTAssertEqual(cara.store.outbox, [], cara.store.lastRefusal ?? "")
        let held = try await a.network.read()
        XCTAssertEqual(held?.index, b.session.index, "the next leader's set is still there for the team")

        _ = await anna.account.deleteAccount()
    }

    func testALeadersPublishedLineupReachesAMemberAndTheirReadyMarksAndPostsComeBack() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let member = person("member")

        await leader.account.signInForTest(id: "sync-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Sync check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()

        // The leader builds this Sunday offline-first: a lineup of two starter hymns, a script note, published.
        let sunday = leader.store.nextDate.id
        var lineup = Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace", bpm: 66)])
        lineup.scriptNote = "Pray after the second song"
        leader.store.saveLineup(lineup, for: sunday, publish: true)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        XCTAssertTrue(SavedState.isServerID(leader.store.nextDate.id))
        XCTAssertEqual(leader.store.nextDate.lineup, .published)

        // The member joins by the leader's code and sees the lineup after one sync.
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "sync-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        XCTAssertEqual(member.store.nextDate.id, leader.store.nextDate.id)
        XCTAssertEqual(member.store.lineup.map(\.title), ["Holy, Holy, Holy", "Amazing Grace"])
        XCTAssertEqual(member.store.lineup.last?.bpm, 66, "the lineup's own tempo came with it")
        XCTAssertEqual(member.store.lineup(for: member.store.nextDate.id).scriptNote, "Pray after the second song")
        XCTAssertEqual(member.store.song(member.store.lineup[0].id)?.title, "Holy, Holy, Holy")

        // The member marks both songs ready; the leader sees that after their next sync.
        let ids = member.store.lineup.map(\.id)
        for id in ids { member.store.setReady(true, for: id) }
        await member.engine.syncNow()
        XCTAssertEqual(member.store.outbox, [])
        await leader.engine.syncNow()
        let dan = try XCTUnwrap(leader.store.people.first { $0.name == "Dan Member" })
        XCTAssertTrue(leader.store.isTeammateReady(dan))

        // A post goes the other way (PLS-7: a prayer request is a post, with no Pray button).
        let post = member.store.post(.post, body: "Pray for the service")
        await member.engine.syncNow()
        await leader.engine.syncNow()
        let seen = try XCTUnwrap(
            leader.store.feed().first { $0.body == "Pray for the service" },
            "member refusal: \(member.store.lastRefusal ?? "none"), member status: \(member.engine.status.outcome), member outbox: \(member.store.outbox), leader feed: \(leader.store.team.posts.count), status \(leader.engine.status.outcome)"
        )
        XCTAssertEqual(seen.author, "Dan Member")
        XCTAssertNotEqual(seen.id, post.id, "the member's local id became the server's")
        XCTAssertEqual(seen.kind, .post)

        _ = await member.account.deleteAccount()
    }

    /// Intent (PRD 6.6 rule 22): a change to the sets of a published setlist reaches the team at once, also from a phone that has not read the
    /// last publish; a script note waits for a publish, and one written while the setlist says Publishing goes with that publish. It holds the
    /// server to what the phone counts on: a word of a date it is not sent stays as it is.
    func testSetsReachTheMemberAtOnceAndANoteWithThePublishOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let otherPhone = person("leader")
        let member = person("member")
        await leader.account.signInForTest(id: "sets-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createBand(name: "Sets check \(run)", part: "Keys")  // Only a band's gig has sets.
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        let gig = leader.store.planDate(kind: .gig, date: PLClock.now.addingTimeInterval(3 * 86_400), place: "Town hall", sets: [], assignments: [:])
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: gig.id, publish: true)
        await leader.engine.syncNow()
        await otherPhone.account.signInForTest(id: "sets-leader-\(run)", name: "Lea Leader")
        await otherPhone.engine.syncNow()
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "sets-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        let date = leader.store.nextDate.id

        func saveSets(_ count: Int, on phone: Person) {
            let held = phone.store.nextDate
            let sets = (1...count).map { GigSet(name: "Set \($0)", minutes: 40) }
            phone.store.updateDate(date, kind: held.kind, date: held.date, place: held.place, sets: sets)
        }
        func saveNote(_ note: String, publish: Bool = false) {
            var lineup = leader.store.lineup(for: date)
            lineup.scriptNote = note
            leader.store.saveLineup(lineup, for: date, publish: publish)
        }

        // Both made before the phone reaches the server.
        saveSets(2, on: leader)
        saveNote("Pray later")
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.nextDate.lineup, .editWaiting)
        await member.engine.syncNow()
        XCTAssertEqual(member.store.nextDate.setCount, 2, "the sets are with the team at once")
        XCTAssertEqual(member.store.lineup(for: date).scriptNote ?? "", "", "the note waits for the publish")

        // The note is changed again while the publish is on its way.
        saveNote("Pray later", publish: true)
        async let round: Void = leader.engine.syncNow()
        while leader.store.outbox.sending != .publish(date), !leader.store.outbox.isEmpty { await Task.yield() }
        XCTAssertEqual(leader.store.outbox.sending, .publish(date))
        saveNote("Pray last")
        await round
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        XCTAssertEqual(leader.store.nextDate.lineup, .published)
        await member.engine.syncNow()
        XCTAssertEqual(member.store.lineup(for: date).scriptNote, "Pray last")

        // The leader's other phone has read neither the note nor the publish.
        XCTAssertEqual(otherPhone.store.lineup(for: date).scriptNote ?? "", "")
        saveSets(3, on: otherPhone)
        await otherPhone.engine.syncNow()
        await member.engine.syncNow()
        XCTAssertEqual(member.store.nextDate.setCount, 3)
        XCTAssertEqual(member.store.nextDate.lineup, .published)
        XCTAssertEqual(member.store.lineup(for: date).scriptNote, "Pray last", "the older note did not come back")

        _ = await member.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PRD 6.6 rule 21): the last save of a setlist wins, also when it was made on a phone that had not read that another leader took a
    /// song out. The server refuses every change that names something it no longer has, and this holds it to the answers the phone counts on.
    /// (`RemovedMeanwhileTests` owns what the phone sends.)
    func testALeadersChangesReachTheServerAfterAnotherLeaderRemovedWhatTheyName() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let anna = person("anna")
        let ben = person("ben")
        let member = person("member")
        await anna.account.signInForTest(id: "removed-leader-\(run)", name: "Anna Leader")
        let created = await anna.account.createGroup(name: "Removed check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, anna.account.failure ?? "")
        await anna.engine.syncNow()
        for name in ["Maya Keys", "Sam Drums"] {
            let added = await anna.account.addPerson(named: name)
            XCTAssertTrue(added, anna.account.failure ?? "")
        }
        let planned = anna.store.planDate(kind: .service, date: PLClock.now.addingTimeInterval(3 * 86_400), place: "", sets: [], assignments: [:]).id
        anna.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: planned, publish: true)
        await anna.engine.syncNow()
        let sunday = anna.store.state.currentServiceID(planned)
        let songs = anna.store.lineup(for: sunday).songIDs
        XCTAssertEqual(songs.count, 2, anna.store.lastRefusal ?? "")
        // Ben is a leader too: the same account on a phone of its own, which the server cannot tell from another leader's.
        await ben.account.signInForTest(id: "removed-leader-\(run)", name: "Anna Leader")
        await ben.engine.syncNow()
        let code = try XCTUnwrap(anna.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "removed-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")

        func benSaves(_ change: (inout [LineupEntry]) -> Void) async {
            var lineup = ben.store.lineup(for: sunday)
            change(&lineup.entries)
            ben.store.saveLineup(lineup, for: sunday, publish: true)
            await ben.engine.syncNow()
            XCTAssertNil(ben.store.lastRefusal)
        }
        func annaSyncs() async {
            await anna.engine.syncNow()
            XCTAssertEqual(anna.store.outbox, [])
            XCTAssertNil(anna.store.lastRefusal)
        }

        // Ben takes the first song out; Anna, who has not read that, adds one and publishes.
        await benSaves { $0.removeFirst() }
        var lineup = anna.store.lineup(for: sunday)
        lineup.entries.append(LineupEntry(songID: "all-hail"))
        anna.store.saveLineup(lineup, for: sunday, publish: true)
        await annaSyncs()
        XCTAssertEqual(anna.store.service(sunday)?.lineup, .published)
        let all = anna.store.lineup(for: sunday).songIDs
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(Array(all.prefix(2)), songs)
        await member.engine.syncNow()
        XCTAssertEqual(member.store.lineup(for: sunday).songIDs, all, "the team has the song Anna added")

        // Ben takes the first song out and puts it back, so it has a new place; Anna saves its tempo for the team.
        await ben.engine.syncNow()
        await benSaves { $0.removeFirst() }
        await benSaves { $0.insert(LineupEntry(songID: songs[0]), at: 0) }
        anna.store.saveTeamTempo(101, for: songs[0], from: .date(sunday))
        await annaSyncs()
        await member.engine.syncNow()
        XCTAssertEqual(member.store.lineup(for: sunday).entries.first?.bpm, 101)

        // Anna's note on that song is shared with the team; Ben takes the song out, and Anna changes the words.
        let place = try XCTUnwrap(anna.store.lineup(for: sunday).entries.first?.lineupSongID)
        anna.store.setLineNote("softly", for: songs[0], section: 0, line: 0)
        anna.store.setLineNoteShared(true, for: songs[0], section: 0, line: 0, lineupSongID: place)
        await annaSyncs()
        await ben.engine.syncNow()
        await benSaves { $0.removeFirst() }
        anna.store.setLineNote("softly here", for: songs[0], section: 0, line: 0)
        await annaSyncs()
        XCTAssertEqual(anna.store.lineNote(songs[0], section: 0, line: 0)?.text, "softly here")

        // Anna has read that Dan is a member and Maya has no app. Then Maya joins, and Ben removes Dan; Anna gives all three a part.
        await anna.account.refreshMembers()
        let maya = person("maya")
        await maya.account.signInForTest(id: "removed-maya-\(run)", name: "Maya Keys")
        let mayaJoined = await maya.account.join(code: code)
        XCTAssertTrue(mayaJoined, maya.account.failure ?? "")
        await ben.account.refreshMembers()
        let dan = try XCTUnwrap(ben.store.account?.members.first { $0.displayName == "Dan Member" })
        let removed = await ben.account.remove(dan)
        XCTAssertTrue(removed, ben.account.failure ?? "")
        anna.store.assign(["Keys": "Maya Keys", "Drums": "Sam Drums", "Bass": member.store.me.key], to: sunday)
        await annaSyncs()
        await maya.engine.syncNow()
        let parts = maya.store.service(sunday)?.assignments.compactMapValues(maya.store.name(of:))
        XCTAssertEqual(parts, ["Keys": "Maya Keys", "Drums": "Sam Drums"])

        _ = await maya.account.deleteAccount()
        _ = await member.account.deleteAccount()
        _ = await anna.account.deleteAccount()
    }

    /// Intent (the follow-up to the server's rule that an edited published setlist returns to draft, PLSB-74): a leader's tempo and key
    /// saved for the team from a chart are tweaks, not edits. What the app sends keeps the date published on the server through the save,
    /// with its publish time as it was, and a member reads the new tempo and key after one sync. (`SetlistPhaseTests` owns that the app
    /// sends no second publish.)
    func testATempoAndKeySavedForTheTeamFromAChartKeepTheDatePublishedOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let member = person("member")
        await leader.account.signInForTest(id: "keep-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Keep published check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: leader.store.nextDate.id, publish: true)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        XCTAssertEqual(leader.store.nextDate.lineup, .published)

        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "keep-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        XCTAssertEqual(member.store.lineup.map(\.bpm), [92, 72])
        XCTAssertEqual(member.store.lineup.map(\.key), ["D", "G"])

        // The server's own record of the date, as the leader reads it.
        let church = try XCTUnwrap(leader.store.state.account?.church?.id.uuidString)
        let date = leader.store.nextDate.id
        func published() async throws -> Date? {
            let dto: DateDTO = try await leader.account.api.value(.get, "churches/\(church)/sundays/\(date)")
            return dto.publishedAt
        }
        let publishedAt = try await published()
        XCTAssertNotNil(publishedAt)

        // The leader saves a tempo for the first song and a key for the second, each for the team, from the chart.
        let songs = leader.store.lineup.map(\.id)
        leader.store.saveTeamTempo(84, for: songs[0], from: .nextDate)
        leader.store.setLineupKey("A", for: songs[1], on: leader.store.nextDate.id)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        XCTAssertNil(leader.store.lastRefusal)
        XCTAssertEqual(leader.store.nextDate.lineup, .published)
        let after = try await published()
        XCTAssertEqual(after, publishedAt, "the server kept the date published as it was")

        await member.engine.syncNow()
        XCTAssertEqual(member.store.nextDate.lineup, .published)
        XCTAssertEqual(member.store.lineup.map(\.bpm), [84, 72], "the member reads the tempo saved for the team")
        XCTAssertEqual(member.store.lineup.map(\.key), ["D", "A"], "and the key")

        _ = await member.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PRD 6.1 D and 6.6 rule 23): a date keeps the key, tempo and time it was planned with after a leader changes the song in the
    /// library, and everyone reads the same. That rests on the server keeping the three on the date and taking a key such as B♭, so the
    /// real one is asked. A corrected key name is the exception, which the date takes with its chords unmoved. (`PlannedDateTests` and
    /// `CorrectedKeyTests` own what a phone does with each answer.)
    func testADateKeepsItsPlanOnTheServerAndEveryPhoneAfterItsSongChanges() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let member = person("member")
        await leader.account.signInForTest(id: "plan-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Planned date check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: leader.store.nextDate.id, publish: true)
        await leader.engine.syncNow()
        let songs = leader.store.lineup.map(\.id)
        leader.store.setLineupKey("B♭", for: songs[0], on: leader.store.nextDate.id)
        await leader.engine.syncNow()
        XCTAssertNil(leader.store.lastRefusal)

        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "plan-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        let planned = ["B♭ 92 4/4", "G 72 3/4"]
        XCTAssertEqual(member.store.lineup.map { "\($0.key) \($0.bpm) \($0.time)" }, planned)

        // What the server answers starts a little before a phone's last read, so for the first seconds it sends the date again with the changed
        // songs, and a phone that lets the date follow them would look right.
        let saved = Date.now
        for phone in [leader, member] {
            for _ in 0..<40 where try XCTUnwrap(phone.store.since) <= saved {
                try await Task.sleep(for: .milliseconds(250))
                await phone.engine.syncNow()
            }
            XCTAssertGreaterThan(try XCTUnwrap(phone.store.since), saved)
        }

        for id in songs {
            var song = try XCTUnwrap(leader.store.song(id))
            let moved = Transposition(from: KeyNames.note(song.key), to: KeyNames.note("E"))
            song.chordPro = ChordPro.write(ChordPro.transposed(song.chart, by: moved))
            (song.key, song.bpm, song.time) = ("E", 120, "6/8")
            leader.store.saveEdited(song)
        }
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        await member.engine.syncNow()
        for (who, store) in [("leader", leader.store), ("member", member.store)] {
            let own = songs.compactMap { store.song($0) }.map { "\($0.key) \($0.bpm) \($0.time)" }
            XCTAssertEqual(own, ["E 120 6/8", "E 120 6/8"], "\(who): the songs changed")
            XCTAssertEqual(store.lineup.map { "\($0.key) \($0.bpm) \($0.time)" }, planned, "\(who): the date did not")
        }
        let church = try XCTUnwrap(leader.store.state.account?.church?.id.uuidString)
        func onTheServer() async throws -> [String] {
            let date: DateDTO = try await leader.account.api.value(.get, "churches/\(church)/sundays/\(leader.store.nextDate.id)")
            XCTAssertNotNil(date.publishedAt, "the date is published")
            return date.songs.sorted { $0.position < $1.position }.map { "\($0.key) \($0.tempo ?? 0) \($0.timeSignature)" }
        }
        let afterTheChange = try await onTheServer()
        XCTAssertEqual(afterTheChange, ["Bb 92 4/4", "G 72 3/4"])

        // The chords were in C♯ minor all along: the name is corrected, and no chord moves.
        let chords = leader.store.lineup.map(\.chart.sections)
        for id in songs {
            let opened = leader.store.editorOpening(try XCTUnwrap(leader.store.song(id)))
            var draft = SongEditorDraft(song: opened.song)
            draft.key = "C♯m"
            leader.store.saveFromEditor(draft.song(existing: opened.song, id: id), openedOn: opened)
        }
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        await member.engine.syncNow()
        for (who, store) in [("leader", leader.store), ("member", member.store)] {
            XCTAssertEqual(songs.compactMap { store.song($0)?.key }, ["C♯m", "C♯m"], "\(who): the songs took the corrected name")
            XCTAssertEqual(store.lineup.map(\.key), ["Gm", "Em"], "\(who): and so did the date")
            XCTAssertEqual(store.lineup.map(\.chart.sections), chords, "\(who): which plays the same chords")
        }
        let afterTheCorrection = try await onTheServer()
        XCTAssertEqual(afterTheCorrection, ["Gm 92 4/4", "Em 72 3/4"])

        _ = await member.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PLS-484): a member's Save for team on a chart opened from This Sunday reaches the leader with nothing refused, so the
    /// member's Settings shows no "The server did not take a change" line, and the date stays published as it was. (`SetlistPhaseTests`
    /// owns that the member's phone sends only the tempo.)
    func testAMembersTempoSavedForTheTeamReachesTheLeaderWithNothingRefused() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let member = person("member")
        await leader.account.signInForTest(id: "tempo-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Member tempo check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy"), LineupEntry(songID: "grace")]), for: leader.store.nextDate.id, publish: true)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")

        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "tempo-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        XCTAssertFalse(member.store.isLeader)
        XCTAssertEqual(member.store.lineup.map(\.bpm), [92, 72])

        let church = try XCTUnwrap(leader.store.state.account?.church?.id.uuidString)
        let date = leader.store.nextDate.id
        func published() async throws -> Date? {
            let dto: DateDTO = try await leader.account.api.value(.get, "churches/\(church)/sundays/\(date)")
            return dto.publishedAt
        }
        let publishedAt = try await published()
        XCTAssertNotNil(publishedAt)

        // The drummer saves 80 for the team on the first song's chart.
        member.store.saveTeamTempo(80, for: member.store.lineup[0].id, from: .nextDate)
        await member.engine.syncNow()
        XCTAssertNil(member.store.lastRefusal, "the server took everything the member's phone sent")
        XCTAssertEqual(member.store.outbox, [])
        XCTAssertEqual(member.store.lineup.map(\.bpm), [80, 72], "the member's own copy keeps the tempo after the sync")
        XCTAssertEqual(member.store.nextDate.lineup, .published)

        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.lineup.map(\.bpm), [80, 72], "the leader reads the tempo the member saved for the team")
        let after = try await published()
        XCTAssertEqual(after, publishedAt, "the date stayed published as it was")

        _ = await member.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PRD 6.1 G, PLS-352): a member's report reaches the leader's review list through the server; the leader keeps one post
    /// and removes the other, and the server's record, read from nothing by the leader's other phone and by the author, says so.
    func testAMembersReportReachesTheLeaderWhoKeepsOneAndRemovesTheOtherOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let leaderAgain = person("leader-2")
        let dan = person("dan")
        let maya = person("maya")
        await leader.account.signInForTest(id: "reports-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Reports check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        for (member, id, name) in [(dan, "reports-dan-\(run)", "Dan Member"), (maya, "reports-maya-\(run)", "Maya Keys")] {
            await member.account.signInForTest(id: id, name: name)
            let joined = await member.account.join(code: code)
            XCTAssertTrue(joined, member.account.failure ?? "")
            await member.engine.syncNow()
        }

        // Dan posts twice; Maya reports both, and they leave her feed at once.
        let sale = "Selling my old amp, message me for a price."
        let swap = "Who can swap Sunday with me? I am away."
        dan.store.post(.post, body: sale)
        dan.store.post(.post, body: swap)
        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.outbox, [], dan.store.lastRefusal ?? "")
        await maya.engine.syncNow()
        for words in [sale, swap] { maya.store.report(try XCTUnwrap(maya.store.feed().first { $0.body == words }).id) }
        XCTAssertNil(maya.store.feed().first { $0.author == "Dan Member" })
        await maya.engine.syncNow()
        XCTAssertEqual(maya.store.outbox, [], maya.store.lastRefusal ?? "")
        XCTAssertEqual(maya.store.reportedPosts, [], "a member keeps no review list")

        // The leader's next full sync lists both, with their words and author.
        await leader.engine.syncNow()
        let listed = leader.store.reportedPosts
        XCTAssertEqual(Set(listed.map(\.body)), [sale, swap])
        XCTAssertEqual(listed.map(\.author), ["Dan Member", "Dan Member"])

        // Keep the swap request, remove the sale.
        leader.store.dismissReport(try XCTUnwrap(listed.first { $0.body == swap }).id)
        leader.store.remove(try XCTUnwrap(listed.first { $0.body == sale }).id)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        XCTAssertNil(leader.store.lastRefusal, "the server took both decisions")
        XCTAssertEqual(leader.store.reportedPosts, [])
        XCTAssertEqual(leader.store.feed().filter { $0.author == "Dan Member" }.map(\.body), [swap], "the kept post stays in the leader's feed")

        await leaderAgain.account.signInForTest(id: "reports-leader-\(run)", name: "Lea Leader")
        await leaderAgain.engine.syncNow()
        XCTAssertEqual(leaderAgain.store.reportedPosts, [], "the server holds no open report")
        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.feed().filter { $0.author == "Dan Member" }.map(\.body), [swap], "the removed post is gone for its author too")

        _ = await maya.account.deleteAccount()
        _ = await dan.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PLS-85, piece three): a leader puts someone with no app on a role and every phone shows the name; a leader links them to a
    /// member who joined; a member who joins under the same name takes over their dates on their own; a removed person leaves the dates still to start.
    func testPeopleWithoutTheAppAreAssignedLinkedAndRemovedAgainstTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let dan = person("dan")
        let maya = person("maya")

        await leader.account.signInForTest(id: "people-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "People check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()

        // The leader adds three people with no app and puts them on roles with a member of the app.
        for name in ["Maya Keys", "Sam Drums", "Tom Bass"] {
            let added = await leader.account.addPerson(named: name)
            XCTAssertTrue(added, leader.account.failure ?? "")
        }
        XCTAssertEqual(leader.store.assignablePeople.map(\.name), ["Lea Leader", "Maya Keys", "Sam Drums", "Tom Bass"])
        XCTAssertEqual(leader.store.people.map(\.name), ["Lea Leader"], "people with no app are not teammates")
        // A date a week ahead is still coming when Tom is removed, at any hour. This Sunday's own date would not do: on a Sunday after
        // ten it is today at ten, already past for the server, and a past date keeps the name.
        let sunday = leader.store.planDate(kind: .service, date: .now.addingTimeInterval(7 * 86400), place: "", sets: [], assignments: [:]).id
        // Members see a date once its lineup is published.
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: sunday, publish: true)
        leader.store.assign(["Leader": leader.store.me.key, "Keys": "Maya Keys", "Drums": "Sam Drums", "Bass": "Tom Bass"], to: sunday)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")

        // A member joins and reads the same names on the same date.
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await dan.account.signInForTest(id: "people-dan-\(run)", name: "Dan Member")
        let danJoined = await dan.account.join(code: code)
        XCTAssertTrue(danJoined, dan.account.failure ?? "")
        await dan.engine.syncNow()
        let danSunday = try XCTUnwrap(dan.store.service(dan.store.nextDate.id))
        XCTAssertEqual(
            danSunday.assignments.compactMapValues(dan.store.name(of:)),
            ["Leader": "Lea Leader", "Keys": "Maya Keys", "Drums": "Sam Drums", "Bass": "Tom Bass"])
        XCTAssertEqual(dan.store.people.map(\.name).sorted(), ["Dan Member", "Lea Leader"])
        XCTAssertEqual(dan.store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Sam Drums", "Tom Bass"])

        // The leader links Sam to Dan: Dan holds Sam's date, and Sam is no longer in the list.
        await leader.account.refreshMembers()
        let sam = try XCTUnwrap(leader.store.peopleWithoutApp.first { $0.displayName == "Sam Drums" })
        let member = try XCTUnwrap(leader.store.account?.members.first { $0.displayName == "Dan Member" })
        let linked = await leader.account.link(sam, to: member)
        XCTAssertTrue(linked, leader.account.failure ?? "")
        XCTAssertEqual(leader.store.service(sunday)?.assignments["Drums"], .account(member.userID), "Dan, by his account")
        XCTAssertFalse(leader.store.assignablePeople.map(\.name).contains("Sam Drums"))
        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.service(dan.store.nextDate.id)?.assignments["Drums"], dan.store.me.key)
        XCTAssertEqual(dan.store.myRoles(in: dan.store.nextDate), ["Drums"])

        // Maya joins under the same name: the server links her on its own, with nothing sent from the app.
        await maya.account.signInForTest(id: "people-maya-\(run)", name: "Maya Keys")
        let mayaJoined = await maya.account.join(code: code)
        XCTAssertTrue(mayaJoined, maya.account.failure ?? "")
        await maya.engine.syncNow()
        XCTAssertEqual(maya.store.myRoles(in: maya.store.nextDate), ["Keys"])
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.service(sunday)?.assignments["Keys"], maya.store.me.key, "Maya, by her account now")
        XCTAssertEqual(leader.store.peopleWithoutApp.map(\.displayName), ["Tom Bass"])

        // Removing Tom frees his coming date, and every phone sees it after a sync.
        let tom = try XCTUnwrap(leader.store.peopleWithoutApp.first)
        let removed = await leader.account.remove(tom)
        XCTAssertTrue(removed, leader.account.failure ?? "")
        XCTAssertNil(leader.store.service(sunday)?.assignments["Bass"])
        await dan.engine.syncNow()
        XCTAssertNil(dan.store.service(dan.store.nextDate.id)?.assignments["Bass"])
        XCTAssertEqual(dan.store.peopleWithoutApp, [])

        _ = await maya.account.deleteAccount()
        _ = await dan.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PLS-587): "Rosters, blocking and the feed tell apart two members of one group who share a display name, such as two people
    /// the server named 'Member'." Two people sign in with no name, so the server names both Member: the leader puts the other on keys and
    /// themself on drums, and each phone, the leader's other phone too, shows each their own part; the other's post is not the leader's,
    /// and the leader's block reaches the server for that account alone and hides only that one's post.
    func testTwoPeopleTheServerNamedMemberStayTwoPeopleOnEveryPhone() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let leaderAgain = person("leader-2")
        let dan = person("dan")

        await leader.account.signInForTest(id: "member-leader-\(run)", name: nil)
        XCTAssertEqual(leader.store.me.name, "Member", "the server names a sign-in that carried no name Member")
        let created = await leader.account.createGroup(name: "Same name check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await dan.account.signInForTest(id: "member-dan-\(run)", name: nil)
        let joined = await dan.account.join(code: code)
        XCTAssertTrue(joined, dan.account.failure ?? "")
        await dan.engine.syncNow()
        await leader.account.refreshMembers()
        XCTAssertEqual(leader.store.people.map(\.name), ["Member", "Member"])
        let other = try XCTUnwrap(leader.store.people.first { $0.key != leader.store.me.key })
        XCTAssertEqual(other.key, dan.store.me.key)

        // A date a week ahead, published so members see it: Dan on keys, the leader on drums.
        let date = leader.store.planDate(kind: .service, date: .now.addingTimeInterval(7 * 86400), place: "", sets: [], assignments: [:]).id
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: date, publish: true)
        leader.store.assign(["Keys": other.key, "Drums": leader.store.me.key], to: date)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        XCTAssertEqual(leader.store.myRoles(in: try XCTUnwrap(leader.store.service(date))), ["Drums"])

        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.myRoles(in: dan.store.nextDate), ["Keys"], "Dan reads keys as his, not the leader's drums")
        await leaderAgain.account.signInForTest(id: "member-leader-\(run)", name: nil)
        await leaderAgain.engine.syncNow()
        let read = try XCTUnwrap(leaderAgain.store.service(leader.store.state.currentServiceID(date)))
        XCTAssertEqual(read.assignments, ["Keys": other.key, "Drums": leaderAgain.store.me.key], "the server holds each by their own account")
        XCTAssertEqual(leaderAgain.store.myRoles(in: read), ["Drums"])

        // Dan posts and the leader posts; only the leader's own is theirs, and blocking Dan hides only his.
        dan.store.post(.post, body: "See you Sunday")
        await dan.engine.syncNow()
        leader.store.post(.post, body: "Thank you all")
        await leader.engine.syncNow()
        let theirs = try XCTUnwrap(leader.store.feed().first { $0.body == "See you Sunday" })
        let mine = try XCTUnwrap(leader.store.feed().first { $0.body == "Thank you all" })
        XCTAssertFalse(leader.store.isMine(theirs), "Dan's post offers Report and Block, not Delete")
        XCTAssertTrue(leader.store.isMine(mine))
        leader.store.setBlocked(true, theirs.by)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        XCTAssertEqual(leader.store.feed().map(\.body), ["Thank you all"])
        await leaderAgain.engine.syncNow()
        XCTAssertEqual(leaderAgain.store.team.blocked, [dan.store.me.key], "the server's list of blocks names Dan's account alone")
        XCTAssertEqual(leaderAgain.store.feed().map(\.body), ["Thank you all"], "and the leader's other phone hides only his post")

        _ = await dan.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PLS-165, issue #156): on the day of a service, after it has started, removing a person without the app gives the same
    /// result on the leader's phone, on the server and on every member's phone. The server counts a service that has started as past,
    /// and a past date keeps the name, so all three keep the person on it.
    func testRemovingAPersonAfterTodaysServiceStartedKeepsThemOnItOnEveryPhone() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let leaderAgain = person("leader-2")
        let dan = person("dan")

        await leader.account.signInForTest(id: "started-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Started check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        let added = await leader.account.addPerson(named: "Tom Bass")
        XCTAssertTrue(added, leader.account.failure ?? "")

        // Today's service started a minute ago (at midnight when run in a day's first minute), with Tom on Bass and its lineup published.
        let now = Date.now
        let startedAt = max(Calendar.current.startOfDay(for: now), now.addingTimeInterval(-60))
        let local = leader.store.planDate(kind: .service, date: startedAt, place: "", sets: [], assignments: [:]).id
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: local, publish: true)
        leader.store.assign(["Leader": leader.store.me.key, "Bass": "Tom Bass"], to: local)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [], leader.store.lastRefusal ?? "")
        let started = try XCTUnwrap(leader.store.service(local)?.id)
        XCTAssertTrue(SavedState.isServerID(started))

        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await dan.account.signInForTest(id: "started-dan-\(run)", name: "Dan Member")
        let joined = await dan.account.join(code: code)
        XCTAssertTrue(joined, dan.account.failure ?? "")
        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.service(started)?.assignments["Bass"], "Tom Bass")

        // The leader removes Tom after the service started.
        let tom = try XCTUnwrap(leader.store.peopleWithoutApp.first { $0.displayName == "Tom Bass" })
        let removed = await leader.account.remove(tom)
        XCTAssertTrue(removed, leader.account.failure ?? "")
        XCTAssertEqual(leader.store.service(started)?.assignments["Bass"], "Tom Bass", "the leader's phone, right after removing him")
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.service(started)?.assignments["Bass"], "Tom Bass", "the leader's phone, after its next sync")

        // The server's record, read from nothing by the leader's other phone.
        await leaderAgain.account.signInForTest(id: "started-leader-\(run)", name: "Lea Leader")
        await leaderAgain.engine.syncNow()
        XCTAssertEqual(leaderAgain.store.peopleWithoutApp, [], "the server removed him")
        XCTAssertEqual(leaderAgain.store.service(started)?.assignments["Bass"], "Tom Bass", "the server")

        await dan.engine.syncNow()
        XCTAssertEqual(dan.store.peopleWithoutApp, [], "the member's phone heard of the removal")
        XCTAssertEqual(dan.store.service(started)?.assignments["Bass"], "Tom Bass", "the member's phone")

        _ = await dan.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (PLS-107 piece 2, the captain: "draw notes ... during practice or rehearsal"): a drawing bigger than the 16 KB a note could hold before
    /// PLS-109 reaches this person's other device through the live server, a leader's shared drawing reaches a member on a lineup song, and unsharing
    /// takes it back.
    func testADrawingFollowsTheLeaderToAnotherDeviceAndASharedOneReachesTheMemberUntilUnshared() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let leader = person("leader")
        let otherDevice = person("leader-2")
        let member = person("member")
        await leader.account.signInForTest(id: "ink-leader-\(run)", name: "Lea Leader")
        let created = await leader.account.createGroup(name: "Ink check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, leader.account.failure ?? "")
        await leader.engine.syncNow()
        leader.store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: leader.store.nextDate.id, publish: true)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        let songID = try XCTUnwrap(leader.store.lineup.first?.id)
        XCTAssertTrue(SavedState.isServerID(songID), "the hymn became a church song")
        let lineupSongID = try XCTUnwrap(leader.store.nextDateLineupSongID(songID))

        // Sixty strokes of twenty points, as a chart marked up through a rehearsal: more than the 16 KB a note could hold before.
        let groups = (0..<60).map { i -> InkGroup in
            let points = (0..<20).map { j -> PKStrokePoint in
                let x = CGFloat(j) / 4
                let y = CGFloat(i % 7) / 3 + CGFloat(sin(Double(j))) / 5
                return PKStrokePoint(
                    location: CGPoint(x: x, y: y), timeOffset: Double(j) / 50,
                    size: CGSize(width: 0.2, height: 0.2), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            let drawing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))])
            return InkGroup(anchor: InkAnchor(section: 0, line: i % 4, segment: 0), drawing: drawing.dataRepresentation())
        }
        leader.store.setInk(groups, for: songID, key: "G", capo: 0, lyricsOnly: false)
        let body = try XCTUnwrap(leader.store.ink(songID, key: "G", capo: 0, lyricsOnly: false)?.noteBody)
        XCTAssertGreaterThan(body.utf8.count, 16_384)
        await leader.engine.syncNow()
        XCTAssertEqual(leader.store.outbox, [])
        XCTAssertNil(leader.store.lastRefusal, "the server refused the drawing")
        XCTAssertNotNil(leader.store.ink(songID, key: "G", capo: 0, lyricsOnly: false)?.noteID)

        // The same person on another device.
        await otherDevice.account.signInForTest(id: "ink-leader-\(run)", name: "Lea Leader")
        await otherDevice.engine.syncNow()
        XCTAssertEqual(otherDevice.store.ink(songID, key: "G", capo: 0, lyricsOnly: false)?.groups, groups)
        XCTAssertEqual(otherDevice.store.sharedInk(songID, key: "G", capo: 0, lyricsOnly: false), [])

        // Shared with the team: a member who joins sees it under their own ink; unshared, it leaves.
        leader.store.setInkShared(true, for: songID, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSongID)
        await leader.engine.syncNow()
        XCTAssertNil(leader.store.lastRefusal, "the server refused the share")
        XCTAssertEqual(leader.store.outbox, [])
        let code = try XCTUnwrap(leader.account.snapshot?.inviteCode)
        await member.account.signInForTest(id: "ink-member-\(run)", name: "Dan Member")
        let joined = await member.account.join(code: code)
        XCTAssertTrue(joined, member.account.failure ?? "")
        await member.engine.syncNow()
        let seen = try XCTUnwrap(member.store.sharedInk(songID, key: "G", capo: 0, lyricsOnly: false).first)
        XCTAssertEqual(seen.groups, groups)
        XCTAssertEqual(seen.author, "Lea Leader")
        XCTAssertNil(member.store.ink(songID, key: "G", capo: 0, lyricsOnly: false), "the leader's drawing is not the member's own")

        leader.store.setInkShared(false, for: songID, key: "G", capo: 0, lyricsOnly: false, lineupSongID: lineupSongID)
        await leader.engine.syncNow()
        await member.engine.syncNow()
        XCTAssertEqual(member.store.sharedInk(songID, key: "G", capo: 0, lyricsOnly: false), [])
        XCTAssertEqual(otherDevice.store.ink(songID, key: "G", capo: 0, lyricsOnly: false)?.groups, groups, "the leader's own copy stays")

        _ = await member.account.deleteAccount()
        _ = await leader.account.deleteAccount()
    }

    /// Intent (the captain's words): "A person's key, capo, chord marks and added chords on a starter song reach their other phones and
    /// iPads, as they do on a group's own songs." The phone has one of the person's groups open and the iPad another, as two devices of a
    /// person in two groups may; the settings go both ways through the real server.
    func testStarterSongSettingsReachThePersonsIPadInTheirOtherGroupAndComeBack() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "starter-prefs-\(run)", name: "Sam Singer")
        let first = await phone.account.createGroup(name: "Starter settings check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(first, phone.account.failure ?? "")
        await phone.engine.syncNow()
        await ipad.account.signInForTest(id: "starter-prefs-\(run)", name: "Sam Singer")
        let second = await ipad.account.createBand(name: "Starter settings band \(run)", part: "Vocals")
        XCTAssertTrue(second, ipad.account.failure ?? "")
        await ipad.engine.syncNow()
        let phoneGroup = try XCTUnwrap(phone.store.state.account?.church?.id)
        XCTAssertNotEqual(ipad.store.state.account?.church?.id, phoneGroup, "the iPad has the person's other group open")

        let song = "holy"
        XCTAssertTrue(SampleGroup.bundled.contains { $0.id == song }, "a starter song the app carries")
        let mark = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", word: "Holy", kind: .play("G"))
        let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 6, chord: "A", word: "holy,")
        phone.store.update(song) {
            $0.key = "E"
            $0.capo = 1
            $0.marks = [mark]
            $0.addedChords = [added]
        }
        await phone.engine.syncLight()
        XCTAssertNil(phone.store.lastRefusal, "the server took the settings")
        XCTAssertFalse(phone.store.state.hasUnsentStarterPrefs(song))

        await ipad.engine.syncLight()
        let there = ipad.store.prefs(song)
        XCTAssertEqual(there.key, "E")
        XCTAssertEqual(there.capo, 1)
        XCTAssertEqual(there.marks, [mark])
        XCTAssertEqual(there.addedChords, [added])

        ipad.store.update(song) { $0.capo = 3 }
        await ipad.engine.syncLight()
        XCTAssertNil(ipad.store.lastRefusal)
        await phone.engine.syncLight()
        XCTAssertEqual(phone.store.prefs(song).capo, 3, "a change on the iPad comes back to the phone")
        XCTAssertEqual(phone.store.prefs(song).marks, [mark], "with the marks it left as they were")

        _ = await ipad.account.deleteAccount()
    }
}
