import XCTest

@testable import Domain
@testable import PraiseLineup

/// How often a new song, church event or date stands in its group while the answer to its first save is missing, or after the server refused
/// it, and another group is open. After a lost answer the phone reads the group's lists before it sends the save again, and the server lists
/// the thing under an id the phone has not heard; after a refusal no list holds it. Each test plays an order of
/// `docs/state-machines/NewInAClosedGroup.tla` on the app's own code, for its rules StandsOnce, RefusedStays, RemovedStaysAway and AllShown.
@MainActor
final class NewInAClosedGroupTests: SyncTestCase {
    private let hope = GroupDTO(
        id: UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!, name: "Hope Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
    private let evening = ISO8601DateFormatter().date(from: "2036-12-24T19:00:00Z")!
    private let typed = Song(id: "typed-holy", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[D]Holy")
    private var post: String { "POST churches/\(church)/songs" }
    private var postEvent: String { "POST churches/\(church)/events" }
    private var postDate: String { "POST churches/\(church)/sundays" }
    private var grace: UUID { UUID(uuidString: church)! }

    /// The songs, events and dates the server holds for Probe Church, in the live server's shape. The key of a first save is in no answer.
    private final class Server {
        var songs: [[String: Any]] = []
        var events: [[String: Any]] = []
        var dates: [[String: Any]] = []
        private var keys: [String: String] = [:]
        /// How many saves the server answers with a 503, storing nothing.
        var down = 0
        /// The server refuses every save for good, storing nothing, as it does one it cannot read or one of a person who no longer leads.
        var refuses = false

        static func json(_ value: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self) }
        private static func object(_ json: String) -> [String: Any] {
            try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
        }

        /// A song another leader adds.
        func add(song title: String) {
            let body = Self.json([
                "title": title, "artist": "", "writers": "", "copyright": "", "chordpro": "[D]\(title)", "key": "D", "tempo": 80,
                "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true,
            ])
            songs.append(Self.object(storedSong(from: Data(body.utf8), id: UUID().uuidString)))
        }
        func add(event title: String, at time: String) {
            events.append(["id": UUID().uuidString, "title": title, "startsAt": time, "place": "", "note": "", "updatedAt": "2036-11-01T10:00:00Z"])
        }

        /// A first save: a key that came before is answered with what it made.
        func create(_ list: ReferenceWritableKeyPath<Server, [[String: Any]]>, _ body: Data) -> (Int, String) {
            if down > 0 {
                down -= 1
                return (503, "")
            }
            if refuses { return (400, #"{"error":true,"reason":"Unknown key"}"#) }
            var sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let key = sent.removeValue(forKey: "clientID") as! String
            if let id = keys[key] { return (200, Self.json(self[keyPath: list].first { $0["id"] as? String == id }!)) }
            let id = UUID().uuidString
            keys[key] = id
            if list == \Server.songs {
                songs.append(Self.object(storedSong(from: Data(Self.json(sent).utf8), id: id)))
            } else if list == \Server.dates {
                dates.append(Self.object(storedSunday(from: Data(Self.json(sent).utf8), id: id)))
            } else {
                if sent["endsAt"] is NSNull { sent["endsAt"] = nil }
                sent["id"] = id
                sent["updatedAt"] = "2036-11-01T10:00:00Z"
                events.append(sent)
            }
            return (200, Self.json(self[keyPath: list].last!))
        }

        func remove(_ list: ReferenceWritableKeyPath<Server, [[String: Any]]>, _ id: String) -> (Int, String) {
            self[keyPath: list].removeAll { $0["id"] as? String == id }
            return (200, "{}")
        }
    }

    /// A leader of Probe Church, who is also in Hope Church, with Probe Church open.
    private func leader() async -> (Store, SyncEngine, Server) {
        let server = Server()
        let (store, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches"] = { [church, hope] _ in
            (
                200,
                #"[{"name":"Probe Church","id":"\#(church)","role":"leader","country":"NL"},{"name":"Hope Church","id":"\#(hope.id)","role":"member","country":"NL"}]"#
            )
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":\#(Server.json(server.dates)),"readyMarks":[],"songs":\#(Server.json(server.songs)),"events":\#(Server.json(server.events))}"#
            )
        }
        SyncStub.routes["GET churches/\(church)/events"] = { _ in (200, Server.json(server.events)) }
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, Server.json(server.dates)) }
        SyncStub.routes["GET churches/\(hope.id)/sundays"] = { _ in (200, "[]") }
        SyncStub.routes["GET churches/\(hope.id)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        SyncStub.routes[post] = { server.create(\.songs, $0) }
        SyncStub.routes[postEvent] = { server.create(\.events, $0) }
        SyncStub.routes[postDate] = { server.create(\.dates, $0) }
        store.mutate { $0.parked[hope.id.uuidString] = ParkedGroup(church: hope) }
        await engine.syncNow()
        return (store, engine, server)
    }

    private func songs(_ store: Store) -> [String] { store.librarySongs.filter { $0.groupID == grace }.map(\.song.title).sorted() }
    private func events(_ store: Store) -> [String] { store.lineupEvents(now: evening).filter { $0.group.id == grace }.map(\.event.title).sorted() }
    private func dates(_ store: Store) -> [Date] { store.builtLineupDates(now: evening).filter { $0.group.id == grace }.map(\.date.date) }

    private func addSong(_ store: Store) {
        store.addTarget = .group(grace)
        XCTAssertTrue(store.add(typed))
    }

    private func addEvent(_ store: Store) {
        XCTAssertNotNil(store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: ""))
    }

    /// The save reaches the server, its answer is lost, and the next try fails after the group was read, as when the server is down for a moment.
    private func loseTheAnswer(_ request: String, _ store: Store, _ engine: SyncEngine, _ server: Server, _ add: () -> Void) async {
        SyncStub.lostAnswers = [request]
        add()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the answer never came")
        server.down = 1
    }

    /// The report: "the song stands twice in Library", and again as two rows with one id once the save is sent again.
    func testANewSongStandsOnceWhenItsGroupIsReadBeforeItsSaveIsAnswered() async {
        let (store, engine, server) = await leader()
        await loseTheAnswer(post, store, engine, server) { addSong(store) }
        server.add(song: "Glory")
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(server.down, 0, "the save went again, after the read, and failed")
        XCTAssertEqual(songs(store), ["Holy"], "any song the phone does not know can be its own, so another leader's waits too")
        await engine.syncNow()
        XCTAssertEqual(store.waitingChangeCount, 0, "the save is answered")
        XCTAssertEqual(songs(store), ["Holy"])
        await engine.syncNow()
        XCTAssertEqual(songs(store), ["Glory", "Holy"], "the next read brings the other leader's song")
        store.open(group: grace)
        await engine.syncNow()
        XCTAssertEqual(songs(store), ["Glory", "Holy"], "and opening the group again keeps each once")
    }

    /// The same rule for a church event, which stood twice on Home and in Calendar until its save was answered.
    func testANewEventStandsOnceWhenItsGroupIsReadBeforeItsSaveIsAnswered() async {
        let (store, engine, server) = await leader()
        await loseTheAnswer(postEvent, store, engine, server) {
            addEvent(store)
        }
        server.add(event: "Supper", at: "2036-12-24T20:00:00Z")
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(server.down, 0, "the save went again, after the read, and failed")
        XCTAssertEqual(events(store), ["Carols"])
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(events(store), ["Carols", "Supper"], "the read after the answer brings the other leader's event")
    }

    /// The same rule for a new date on Home, which lists the server's copy or the one made here, never both.
    func testANewDateStandsOnceWhenItsGroupIsReadBeforeItsSaveIsAnswered() async {
        let (store, engine, server) = await leader()
        await loseTheAnswer(postDate, store, engine, server) {
            store.planDate(kind: .service, date: evening, place: "", sets: [], assignments: [:])
        }
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(server.down, 0, "the save went again, after the read, and failed")
        XCTAssertEqual(dates(store), [evening])
        await engine.syncNow()
        XCTAssertEqual(store.waitingChangeCount, 0, "the save is answered")
        XCTAssertEqual(dates(store), [evening])
        await engine.syncNow()
        XCTAssertEqual(dates(store), [evening])
    }

    /// A new song or event removed here after its answer was lost: the server still lists it until the removal has followed the save.
    func testANewSongOrEventRemovedHereStaysAwayWhenItsGroupIsRead() async throws {
        let (store, engine, server) = await leader()
        await loseTheAnswer(post, store, engine, server) { addSong(store) }
        XCTAssertEqual(store.removeSong(typed.id), false)
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(songs(store), [], "the server's copy of the removed song is not shown as a song of its own")
        let copy = try XCTUnwrap(server.songs.first?["id"] as? String)
        SyncStub.routes["DELETE churches/\(church)/songs/\(copy)"] = { _ in server.remove(\.songs, copy) }
        await engine.syncNow()
        XCTAssertEqual(server.songs.count, 0, "the removal reached the server")
        XCTAssertEqual(songs(store), [])

        store.open(group: grace)
        var event = ""
        await loseTheAnswer(postEvent, store, engine, server) {
            event = store.addGroupEvent(title: "Carols", startsAt: evening, endsAt: nil, place: "", note: "")?.id ?? ""
        }
        store.deleteGroupEvent(event)
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(events(store), [], "nor is the removed event")
    }

    /// A phone that already holds both rows, saved by an earlier version: the answer makes them one, and it stays one in the open group,
    /// where a pull asks only for what changed.
    func testTheSecondRowAnEarlierVersionSavedGoesWithTheAnswer() async throws {
        let (store, engine, server) = await leader()
        await loseTheAnswer(post, store, engine, server) { addSong(store) }
        server.down = 0
        let copy = try XCTUnwrap(server.songs.first?["id"] as? String)
        store.mutate {
            var twin = typed
            twin.id = copy
            $0.customSongs.append(twin)
        }
        XCTAssertEqual(songs(store), ["Holy", "Holy"], "as the earlier version left it")
        await engine.syncNow()
        XCTAssertEqual(store.waitingChangeCount, 0)
        XCTAssertEqual(store.state.customSongs.map(\.id), [copy])
        XCTAssertEqual(songs(store), ["Holy"])
    }

    // MARK: Refused

    /// Intent: "A new group song the server refused stays on the phone that made it, also after its person opens another group, until they send
    /// it again or delete it." Library reads the group that is not open, and no list there holds the song. Refused while its group is open, and
    /// refused from the group that is not open any more.
    func testARefusedNewSongStaysWhenAnotherGroupOpensUntilItIsSentAgain() async throws {
        for refusedWhileOpen in [true, false] {
            let order = refusedWhileOpen ? "refused, then another group opens" : "another group opens, then refused"
            SyncStub.reset()
            try? FileManager.default.removeItem(at: dir)
            let (store, engine, server) = await leader()
            server.refuses = true
            addSong(store)
            if refusedWhileOpen { await engine.syncNow() }
            store.open(group: hope.id)
            await engine.syncNow()
            XCTAssertEqual(store.waitingChangeCount, 0, "\(order): nothing waits any more")
            server.add(song: "Glory")
            await engine.syncNow()
            XCTAssertEqual(songs(store), ["Glory", "Holy"], "\(order): Library, with the song another leader added")
            store.open(group: grace)
            await engine.syncNow()
            XCTAssertEqual(songs(store), ["Glory", "Holy"], "\(order): its group opened again and read whole")
            XCTAssertEqual(songs(Store(directory: dir)), ["Glory", "Holy"], "\(order): after a relaunch")

            server.refuses = false
            var edited = try XCTUnwrap(store.song(typed.id), order)
            edited.key = "E"
            XCTAssertTrue(store.add(edited))
            store.open(group: hope.id)
            await engine.syncNow()
            await engine.syncNow()
            XCTAssertEqual(songs(store), ["Glory", "Holy"], "\(order): sent again, once")
            XCTAssertEqual(server.songs.compactMap { $0["title"] as? String }.sorted(), ["Glory", "Holy"], "\(order): the server has it")
        }
    }

    /// "Until they … delete it", also when the refusal came because the person no longer leads the group: nobody else has the song to delete.
    func testARefusedNewSongCanBeDeletedByItsPersonWhoNoLongerLeads() async throws {
        for role in ["leader", "member"] {
            SyncStub.reset()
            try? FileManager.default.removeItem(at: dir)
            let (store, engine, server) = await leader()
            server.add(song: "Glory")
            await engine.syncNow()
            server.refuses = true
            addSong(store)
            SyncStub.routes["GET churches"] = { [church, hope] _ in
                (
                    200,
                    #"[{"name":"Probe Church","id":"\#(church)","role":"\#(role)","country":"NL"},{"name":"Hope Church","id":"\#(hope.id)","role":"member","country":"NL"}]"#
                )
            }
            store.open(group: hope.id)
            await engine.syncNow()
            store.open(group: grace)
            await engine.syncNow()
            XCTAssertEqual(store.isLeader, role == "leader")
            XCTAssertEqual(songs(store), ["Glory", "Holy"], role)
            let glory = try XCTUnwrap(server.songs.first?["id"] as? String)
            XCTAssertEqual(store.removableSongIDs, role == "leader" ? [typed.id, glory] : [typed.id], "\(role): what Library offers to delete")
            XCTAssertEqual(store.removeSong(typed.id), false, role)
            let sent = await requests { await engine.syncNow() }
            XCTAssertFalse(sent.contains { $0.hasPrefix("DELETE") }, "\(role): the server has nothing to delete: \(sent)")
            store.open(group: hope.id)
            await engine.syncNow()
            XCTAssertEqual(songs(store), ["Glory"], "\(role): it stays away")
        }
    }

    /// The same for an event: one the server refused stays in its group when another group opens and when the group is read again.
    func testARefusedNewEventStaysWhenAnotherGroupOpens() async {
        let (store, engine, server) = await leader()
        server.refuses = true
        addEvent(store)
        await engine.syncNow()
        store.open(group: hope.id)
        server.add(event: "Supper", at: "2036-12-24T20:00:00Z")
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(events(store), ["Carols", "Supper"])
        store.open(group: grace)
        await engine.syncNow()
        XCTAssertEqual(events(store), ["Carols", "Supper"])
    }
}
