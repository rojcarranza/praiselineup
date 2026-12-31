import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1581): a change a person made in a group stays as they left it after they open another group, while it waits to be sent and after
/// it is sent. A full round reads the lists of a group that is not open before it sends that group's changes, so the server's list is the
/// older one, and Home and Calendar showed a date's old part again until the next full round.
///
/// Every kind of thing a round reads of such a group is here (its dates, songs, church events and list of parts), and every change of it that
/// Home, Calendar, Library or Groups shows.
@MainActor
final class ChangeInAClosedGroupTests: SyncTestCase {
    private let hope = GroupDTO(
        id: UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!, name: "Hope Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
    private let glory = "5B1EC2CC-1B66-40CF-BFFC-636ED1A59F04"
    private let supper = "6C2FD3DD-2C77-40CF-BFFC-636ED1A59F05"
    private var grace: UUID { UUID(uuidString: church)! }
    private var now: Date { time("2036-11-01T09:00:00Z") }
    private func time(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    /// What the server holds for Probe Church, in the live server's shape. It takes every save the phone sends, or answers each with a 503
    /// while it is `down`; reads are always answered, as when only a save runs into the fault.
    private final class Server {
        typealias Row = [String: Any]
        var songs: [Row], events: [Row], dates: [Row]
        var parts = ["Keys", "Bass"]
        var marks: Set<String> = []
        var down = false
        /// It refuses each new date for good, as when the person may not add one at the moment.
        var refusesDates = false
        private var made = 0
        /// The date each first save made, by the key the save came with: sent again, it is answered with the same date.
        private var firstSaves: [String: String] = [:]

        init(songs: [Row], events: [Row], dates: [Row]) { (self.songs, self.events, self.dates) = (songs, events, dates) }

        static func json(_ value: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self) }
        static func row(_ json: String) -> Row { try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! Row }

        private func newID() -> String {
            made += 1
            return "AAAAAAAA-0000-4000-8000-00000000000\(made)"
        }

        /// The answer to a save, by its path under the group.
        func save(_ request: String, _ body: Data) -> (Int, String) {
            if down { return (503, "") }
            let words = request.split(separator: "/").map(String.init)
            let sent = body.isEmpty ? [:] : Self.row(String(decoding: body, as: UTF8.self)).filter { !($0.value is NSNull) }
            switch (words[0], words.count) {
            case ("PUT parts", _):
                parts = sent["parts"] as! [String]
                return (204, "")
            case ("POST sundays", 1):
                if refusesDates { return (400, #"{"error":true,"reason":"Not now"}"#) }
                let key = sent["clientID"] as! String
                if let id = firstSaves[key] { return change(\.dates, id, [:]) }
                let id = newID()
                firstSaves[key] = id
                return add(\.dates, Self.row(storedSunday(from: body, id: id)))
            case ("POST songs", 1): return add(\.songs, Self.row(storedSong(from: body, id: newID())))
            case ("POST events", 1): return add(\.events, sent.merging(["id": newID(), "updatedAt": "2036-11-01T10:00:00Z"]) { $1 })
            case ("DELETE sundays", 2): return remove(\.dates, words[1])
            case ("DELETE songs", 2): return remove(\.songs, words[1])
            case ("DELETE events", 2): return remove(\.events, words[1])
            case ("PATCH sundays", 2): return change(\.dates, words[1], sent)
            case ("PUT songs", 2): return change(\.songs, words[1], sent.merging(["version": 2]) { $1 })
            case ("PATCH events", 2): return change(\.events, words[1], sent)
            case ("PUT sundays", 3) where words[2] == "roles": return change(\.dates, words[1], ["roles": sent["roles"]!])
            case ("PUT sundays", 3) where words[2] == "songs":
                let rows = (sent["songs"] as! [Row]).enumerated().map { place, song in
                    ["id": newID(), "position": place, "key": "D", "tempo": 80, "timeSignature": "4/4", "notes": ""].merging(song) { $1 }
                }
                return change(\.dates, words[1], ["songs": rows])
            case ("PUT sundays", 5) where words[4] == "ready":
                marks.insert(words[3])
                return (204, "")
            default: fatalError("the server has no answer to \(request)")
            }
        }

        private func add(_ list: ReferenceWritableKeyPath<Server, [Row]>, _ row: Row) -> (Int, String) {
            self[keyPath: list].append(row)
            return (200, Self.json(row))
        }
        private func change(_ list: ReferenceWritableKeyPath<Server, [Row]>, _ id: String, _ words: Row) -> (Int, String) {
            let i = self[keyPath: list].firstIndex { $0["id"] as? String == id }!
            self[keyPath: list][i].merge(words) { $1 }
            return (200, Self.json(self[keyPath: list][i]))
        }
        private func remove(_ list: ReferenceWritableKeyPath<Server, [Row]>, _ id: String) -> (Int, String) {
            self[keyPath: list].removeAll { $0["id"] as? String == id }
            return (204, "")
        }
    }

    /// Anna leads Probe Church, which is open, and is in Hope Church. She plays Bass on its one date, with one song on the setlist.
    private func leader() async -> (Store, AccountModel, SyncEngine, Server) {
        SyncStub.reset()
        try? FileManager.default.removeItem(at: dir)
        var date = Server.row(sundayJSON())
        date["roles"] = [["userID": me, "roleName": "Bass"]]
        var second = Server.row(songJSON)
        second.merge(["id": glory, "title": "Glory"]) { $1 }
        let event = ["id": supper, "title": "Supper", "startsAt": "2036-11-10T18:00:00Z", "place": "", "note": "", "updatedAt": "2036-11-01T10:00:00Z"]
        let server = Server(songs: [Server.row(songJSON), second], events: [event], dates: [date])

        stubChurch(role: "leader")
        func probe() -> [String: Any] { ["name": "Probe Church", "id": church, "role": "leader", "country": "NL", "parts": server.parts] }
        SyncStub.routes["GET churches/\(church)"] = { _ in (200, Server.json(probe())) }
        SyncStub.routes["GET churches"] = { [hope] _ in
            (200, Server.json([probe(), ["name": hope.name, "id": hope.id.uuidString, "role": "member", "country": "NL"]]))
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { [me] _ in
            let marks = server.marks.map { ["lineupSongID": $0, "userID": me, "ready": true, "updatedAt": "2026-10-30T10:55:56Z"] as [String: Any] }
            return (
                200,
                Server.json([
                    "notes": [Any](), "prefs": [Any](), "serverTime": "2026-10-30T10:55:54Z", "readyMarks": marks, "sundays": server.dates,
                    "songs": server.songs, "events": server.events,
                ])
            )
        }
        SyncStub.routes["GET churches/\(church)/events"] = { _ in (200, Server.json(server.events)) }
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, Server.json(server.dates)) }
        for list in ["members", "teams", "sundays", "events"] { SyncStub.routes["GET churches/\(hope.id)/\(list)"] = { _ in (200, "[]") } }
        SyncStub.routes["GET churches/\(hope.id)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        }
        let made = "AAAAAAAA-0000-4000-8000-000000000001"
        let saves = [
            "PUT parts", "POST sundays", "POST songs", "POST events", "PATCH sundays/\(sunday)", "DELETE sundays/\(sunday)", "PUT sundays/\(sunday)/roles",
            "PUT sundays/\(sunday)/songs", "PUT sundays/\(sunday)/songs/\(lineupSong)/ready", "PUT sundays/\(made)/roles", "PATCH sundays/\(made)",
            "PUT songs/\(song)", "DELETE songs/\(glory)", "PUT songs/\(glory)", "PATCH events/\(supper)", "DELETE events/\(supper)",
        ]
        for request in saves {
            let words = request.split(separator: " ")
            SyncStub.routes["\(words[0]) churches/\(church)/\(words[1])"] = { server.save(request, $0) }
        }
        let (store, account, engine) = await device(at: dir)
        store.mutate { $0.parked[hope.id.uuidString] = ParkedGroup(church: hope) }
        await engine.syncNow()
        XCTAssertEqual(store.state.account?.church?.id, grace)
        return (store, account, engine, server)
    }

    // MARK: What the person sees of Probe Church

    private func iso(_ date: Date) -> String { String(ISO8601DateFormatter().string(from: date).dropFirst(5).prefix(11)) }

    private func home(_ store: Store) -> [String] {
        store.builtLineupDates(now: now).filter { $0.group.id == grace }.map { row in
            let date = row.date
            return "\(iso(date.date)) \(date.kind?.rawValue ?? "?") \(date.myPart ?? "no part"), \(date.ready ?? -1) of \(date.songs ?? -1) ready"
        }
    }

    /// The person's own calendar. An event the app takes away loses the alerts and notes the person gave it, also when it is written again.
    private final class PhoneCalendar: CalendarWriting {
        private(set) var events: [String: CalendarEntry] = [:]
        private(set) var taken = 0
        var hasAccess: Bool { true }
        func requestAccess() async -> Bool { true }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
            let id = id ?? UUID().uuidString
            events[id] = entry
            return id
        }
        func remove(_ id: String) {
            events[id] = nil
            taken += 1
        }
    }

    /// The entries with these words in the person's calendar once the app has brought it in step, and how many it has taken away so far.
    private func calendar(_ words: String) async -> (Store) -> [String] {
        let phone = PhoneCalendar()
        let sync = CalendarSync(writer: phone, defaults: UserDefaults(suiteName: "pl-closed-group-\(UUID().uuidString)")!)
        await sync.turnOn()
        return { [self] store in
            sync.refresh(from: store, now: now)
            let entries = phone.events.values.filter { $0.title.contains(words) }.sorted { $0.start < $1.start }
            return entries.map { "\(iso($0.start)) \($0.title)" } + (phone.taken == 0 ? [] : ["\(phone.taken) taken away"])
        }
    }

    private func library(_ store: Store) -> [String] { store.librarySongs.filter { $0.groupID == grace }.map(\.song.title).sorted() }

    private func events(_ store: Store) -> [String] {
        store.lineupEvents(now: now).filter { $0.group.id == grace }.map { "\(iso($0.event.startsAt)) \($0.event.title)" }
    }

    private struct Change {
        var name: String
        var make: (Store) -> Void
        var shows: [String]
        init(_ name: String, shows: [String], _ make: @escaping (Store) -> Void) { (self.name, self.make, self.shows) = (name, make, shows) }
    }

    /// Makes each change in the open group, opens another group, and looks at the change after every round that could bring the old list back:
    /// two the server takes no saves in, the one that sends the change, the next one, and once the group is open again.
    private func stays(_ changes: [Change], on open: () async -> (Store) -> [String], before: [String]) async {
        for change in changes {
            let page = await open()
            let (store, _, engine, server) = await leader()
            XCTAssertEqual(page(store), before, "\(change.name): before")
            change.make(store)
            XCTAssertEqual(page(store), change.shows, "\(change.name): as it was made")
            store.open(group: hope.id)
            XCTAssertEqual(page(store), change.shows, "\(change.name): as another group opens")
            server.down = true
            for round in 1...2 {
                await engine.syncNow()
                XCTAssertGreaterThan(store.waitingChangeCount, 0, "\(change.name): it waits")
                XCTAssertEqual(page(store), change.shows, "\(change.name): while it waits, round \(round)")
            }
            server.down = false
            await engine.syncNow()
            XCTAssertEqual(store.waitingChangeCount, 0, "\(change.name): it is sent")
            XCTAssertEqual(page(store), change.shows, "\(change.name): once it is sent")
            await engine.syncNow()
            XCTAssertEqual(page(store), change.shows, "\(change.name): read back from the server")
            store.open(group: grace)
            await engine.syncNow()
            XCTAssertEqual(page(store), change.shows, "\(change.name): with its group open again")
        }
    }

    // MARK: Dates

    private var dateChanges: [(name: String, home: [String], calendar: [String], make: (Store) -> Void)] {
        let bass = "11-08T09:00 service Bass, 0 of 1 ready"
        return [
            ("another part", ["11-08T09:00 service Keys, 0 of 1 ready"], ["11-08T09:00 Band · Keys"], { [self] in $0.assign(["Keys": key(me)], to: sunday) }),
            ("no part", ["11-08T09:00 service no part, 0 of 1 ready"], ["1 taken away"], { [sunday] in $0.assign([:], to: sunday) }),
            (
                "another time", ["11-08T19:30 service Bass, 0 of 1 ready"], ["11-08T19:30 Band · Bass"],
                { [self] in $0.updateDate(sunday, kind: .service, date: time("2036-11-08T19:30:00Z"), place: "", sets: []) }
            ),
            (
                "another kind", ["11-08T09:00 rehearsal Bass, 0 of 1 ready"], ["11-08T09:00 Band · Bass"],
                { [self] in $0.updateDate(sunday, kind: .rehearsal, date: time("2036-11-08T09:00:00Z"), place: "", sets: []) }
            ),
            (
                "a longer setlist", ["11-08T09:00 service Bass, 0 of 2 ready"], ["11-08T09:00 Band · Bass"],
                { [glory, sunday] in
                    var lineup = $0.lineup(for: sunday)
                    lineup.entries.append(LineupEntry(songID: glory))
                    $0.saveLineup(lineup, for: sunday)
                }
            ),
            ("a song marked ready", ["11-08T09:00 service Bass, 1 of 1 ready"], ["11-08T09:00 Band · Bass"], { [song] in $0.setReady(true, for: song) }),
            (
                "a new date", [bass, "11-15T09:00 service Keys, 0 of 0 ready"], ["11-08T09:00 Band · Bass", "11-15T09:00 Band · Keys"],
                { [self] in $0.planDate(kind: .service, date: time("2036-11-15T09:00:00Z"), place: "", sets: [], assignments: ["Keys": key(me)]) }
            ),
            ("a removed date", [], ["1 taken away"], { [sunday] in $0.removeService(sunday) }),
        ]
    }

    func testAChangedDateStaysOnHome() async {
        await stays(dateChanges.map { Change($0.name, shows: $0.home, $0.make) }, on: { home }, before: ["11-08T09:00 service Bass, 0 of 1 ready"])
    }

    func testAChangedDateStaysInCalendar() async {
        await stays(dateChanges.map { Change($0.name, shows: $0.calendar, $0.make) }, on: { await self.calendar("Band") }, before: ["11-08T09:00 Band · Bass"])
    }

    /// The answer to a new date's first save was lost and the save sent again was refused, so the phone holds the date made here and the
    /// server's copy of it. Edited, the date goes again from the group that is not open, and Home then lists it once, with the time the person
    /// gave it and the kind another leader did.
    func testANewDateBesideItsCopyStandsOnceAfterItIsSent() async throws {
        let (store, _, engine, server) = await leader()
        SyncStub.lostAnswers = ["POST churches/\(church)/sundays"]
        store.planDate(kind: .service, date: time("2036-11-15T09:00:00Z"), place: "", sets: [], assignments: [:])
        await engine.syncNow()
        XCTAssertEqual(server.dates.count, 2, "the server made it")
        server.dates[1]["kind"] = "rehearsal"
        server.refusesDates = true
        await engine.syncNow()
        let mine = try XCTUnwrap(store.state.services?.first { UUID(uuidString: $0.id) == nil }?.id)
        XCTAssertEqual(store.state.services?.count, 3, "the date made here, its copy and the first one")
        server.refusesDates = false
        store.updateDate(mine, kind: .service, date: time("2036-11-15T10:00:00Z"), place: "", sets: [])
        store.open(group: hope.id)
        await engine.syncNow()
        XCTAssertEqual(store.waitingChangeCount, 0)
        XCTAssertEqual(home(store), ["11-08T09:00 service Bass, 0 of 1 ready", "11-15T10:00 rehearsal no part, 0 of 0 ready"])
    }

    // MARK: Songs, church events and the group's parts

    func testAChangedSongStaysInLibrary() async {
        await stays(
            [
                Change("a new name", shows: ["Glory", "Holy Ground"]) { [song] in
                    var edited = $0.song(song)!
                    edited.title = "Holy Ground"
                    XCTAssertTrue($0.add(edited))
                },
                Change("a new song", shows: ["Glory", "Holy", "Mercy"]) { [grace] in
                    $0.addTarget = .group(grace)
                    XCTAssertTrue(
                        $0.add(Song(id: "typed-mercy", title: "Mercy", artist: "", key: "G", time: "4/4", bpm: 76, chordPro: "[G]Mercy")))
                },
                Change("a deleted song", shows: ["Holy"]) { [glory] in XCTAssertEqual($0.removeSong(glory), false) },
                Change("a deleted song a setlist plays", shows: ["Glory"]) { [song] in XCTAssertEqual($0.removeSong(song), true) },
            ], on: { library }, before: ["Glory", "Holy"])
    }

    private var eventChanges: [(name: String, home: [String], taken: Bool, make: (Store) -> Void)] {
        [
            (
                "another time and name", ["11-10T19:00 Potluck"], false,
                { [self] in
                    XCTAssertTrue($0.updateGroupEvent(supper, title: "Potluck", startsAt: time("2036-11-10T19:00:00Z"), endsAt: nil, place: "", note: ""))
                }
            ),
            (
                "a new event", ["11-10T18:00 Supper", "12-24T19:00 Carols"], false,
                { [self] in XCTAssertNotNil($0.addGroupEvent(title: "Carols", startsAt: time("2036-12-24T19:00:00Z"), endsAt: nil, place: "", note: "")) }
            ),
            ("a deleted event", [], true, { [supper] in $0.deleteGroupEvent(supper) }),
        ]
    }

    func testAChangedEventStaysOnHome() async {
        await stays(eventChanges.map { Change($0.name, shows: $0.home, $0.make) }, on: { events }, before: ["11-10T18:00 Supper"])
    }

    func testAChangedEventStaysInCalendar() async {
        let church = " · Probe Church"
        await stays(
            eventChanges.map { Change($0.name, shows: $0.home.map { $0 + church } + ($0.taken ? ["1 taken away"] : []), $0.make) },
            on: { await self.calendar(church) }, before: ["11-10T18:00 Supper" + church])
    }

    func testTheGroupsChangedPartsStay() async {
        await stays(
            [Change("a new part", shows: ["Keys", "Bass", "Cello"]) { $0.setParts(["Keys", "Bass", "Cello"]) }],
            on: { [grace] in { store in store.groups.first { $0.id == grace }?.church.parts ?? [] } }, before: ["Keys", "Bass"])
    }

    /// A person who leaves the group takes the waiting change with them: nothing of the group comes back, and nothing is sent to it.
    func testAGroupLeftWithAChangeWaitingStaysAway() async {
        let (store, account, engine, server) = await leader()
        store.assign(["Keys": key(me)], to: sunday)
        store.open(group: hope.id)
        server.down = true
        await engine.syncNow()
        SyncStub.routes["POST churches/\(church)/leave"] = { _ in (204, "") }
        let left = await account.leaveChurch(grace)
        XCTAssertTrue(left)
        XCTAssertEqual(home(store), [], "as they leave")
        server.down = false
        SyncStub.routes["GET churches"] = { [hope] _ in (200, #"[{"name":"Hope Church","id":"\#(hope.id)","role":"member","country":"NL"}]"#) }
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(sent.filter { $0.contains(church) }, [])
        XCTAssertEqual(home(store), [])
        let page = await calendar("")
        XCTAssertEqual(page(store), [])
        XCTAssertEqual(store.waitingChangeCount, 0)
    }
}
