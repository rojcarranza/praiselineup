import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (#1575): when two reads of the same thing are on their way at once, the phone keeps what the newer one says, whichever answer comes
/// last (NewerListStays of `proofs/tla/SessionGroups.tla`, here for everything a read brings). Anna is in three groups, Riverside open. One read
/// waits for one of its answers; meanwhile something changes on the server and a second read, or Anna's own change, is answered; then the
/// first answer, from before the change, lands. Each answer of the first read is held in turn.
@MainActor
final class OverlappingReadsTests: XCTestCase {
    private var dir: URL!
    private var session: URLSession!
    private nonisolated static let anna = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"

    // MARK: The server

    /// One group as the server holds it. A removed row is still in its changes, as a deletion.
    private struct Group: Sendable {
        var id: String, name: String, team: String, code: String
        var role = "church_admin", hasAnna = true, icon = "church", parts = ["Keys", "Drums"]
        var members: [String], songs: [String], events: [String], dates: [String]
        /// Two people without the app; the first serves in the choir on the first date.
        var people = ["Maya", "Levi"], choir: String? = "Maya", linked: String?
        var goneSongs: [String] = [], goneEvents: [String] = [], goneDates: [String] = [], gonePeople: [String] = []
        var path: String { "churches/\(id)" }
        var leads: Bool { role != "member" }
        var uuid: UUID { UUID(uuidString: id)! }
        func id(_ kind: String, _ word: String) -> String {
            // The same thing keeps its id when its words change: "Holy" and "Holy (new)" are one song.
            let key = word.replacing(" (new)", with: "").utf8.reduce(UInt32(7)) { $0 &* 31 &+ UInt32($1) }
            return kind + String(format: "%06X", key & 0xFFFFFF) + id.dropFirst(8)
        }
        /// Its record changes, and of everything in it one leaves, one changes and one is new.
        mutating func changeEverything() {
            (name, team, role, code) = (name + " (new)", team + " (new)", "leader", "NEW" + code.dropFirst(3))
            gonePeople = [people.removeLast()]
            (people, choir) = (["Maya (new)", "Femke"], "Maya (new)")
            changeRows()
            members = ["Anna", members[1] + " (new)", "Noor"]
        }
        /// Of its songs, events and dates one leaves, one changes and one is new.
        mutating func changeRows() {
            goneSongs = [songs.removeLast()]
            goneEvents = [events.removeLast()]
            goneDates = [dates.removeLast()]
            songs = [songs[0] + " (new)", "How Great Thou Art"]
            events = [events[0] + " (new)", "Picnic"]
            dates = [dates[0] + " (new)", "Flute"]
        }
    }

    private struct Server: Sendable {
        var name = "Anna", age = false, starterSongs = false, photo = 1, time = "2026-11-04T10:00:00Z"
        var groups = [
            Group(
                id: "A70D0099-4019-42AF-B2B2-5CA463ED2D9A", name: "Riverside", team: "Sunday band", code: "RT4MWL", members: ["Anna", "Daniel", "Priya"],
                songs: ["Holy, Holy, Holy", "Abide with Me"], events: ["Prayer night", "Choir day"], dates: ["Keys", "Drums"]),
            Group(
                id: "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A", name: "New Life", team: "Evening band", code: "HQ7ZKD", members: ["Anna", "Daniel", "Tom"],
                songs: ["Amazing Grace", "Be Still"], events: ["Youth night", "Barbecue"], dates: ["Bass", "Vocals"]),
            Group(
                id: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A", name: "Grace Chapel", team: "Worship team", code: "M3XV9P", members: ["Anna", "Sarah", "Ben"],
                songs: ["Be Thou My Vision", "Rock of Ages"], events: ["Easter lunch", "Open house"], dates: ["Guitar", "Violin"]),
            Group(
                id: "D1D1D1D1-4019-42AF-B2B2-5CA463ED2D9A", name: "Hillside", team: "Band", code: "K7Q4MD", hasAnna: false, members: ["Anna", "Ruth"],
                songs: ["It Is Well"], events: ["Carols"], dates: ["Piano"]),
        ]

        private func user() -> String {
            #"{"ageConfirmed16":\#(age),"displayName":"\#(name)","id":"\#(anna)","photoVersion":\#(photo),"showStarterSongs":\#(starterSongs)}"#
        }
        private static func record(_ g: Group) -> String {
            #"{"name":"\#(g.name)","id":"\#(g.id)","role":"\#(g.role)","country":"NL","kind":"church","icon":"\#(g.icon)","color":"teal","parts":\#(g.parts)}"#
        }
        private static func deleted(_ gone: Bool) -> String { gone ? #","deletedAt":"2026-11-04T10:04:00Z""# : "" }
        private static func song(_ g: Group, _ title: String) -> String {
            #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(g.id("50", title))","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","copyright":"","feel":"","version":\#(title.hasSuffix("(new)") ? 2 : 1),"writers":"","chordpro":"[D]\#(title)","title":"\#(title)","archived":false\#(deleted(g.goneSongs.contains(title)))}"#
        }
        private static func event(_ g: Group, _ title: String) -> String {
            #"{"id":"\#(g.id("E0", title))","title":"\#(title)","startsAt":"2036-11-08T18:00:00Z","place":"","note":""\#(deleted(g.goneEvents.contains(title)))}"#
        }
        private static func date(_ g: Group, _ part: String) -> String {
            var roles = [#"{"userID":"\#(anna)","roleName":"\#(part)"}"#]
            if part == g.dates.first, g.linked != nil {
                roles.append(#"{"userID":"\#(g.id("3A", "Daniel"))","roleName":"Choir"}"#)
            } else if part == g.dates.first, let choir = g.choir {
                roles.append(#"{"personID":"\#(g.id("4E", choir))","personName":"\#(choir)","roleName":"Choir"}"#)
            }
            return
                #"{"id":"\#(g.id("DA", part))","teamID":"\#(g.id("7E", "team"))","serviceAt":"2036-11-09T09:00:00Z","title":"","notes":"","scriptNote":"","kind":"service","place":"","sets":[],"songs":[],"roles":[\#(roles.joined(separator: ","))]\#(deleted(g.goneDates.contains(part)))}"#
        }
        private static func person(_ g: Group, _ name: String) -> String {
            let user = name == g.linked ? #","userID":"\#(g.id("3A", "Daniel"))""# : ""
            return #"{"id":"\#(g.id("4E", name))","displayName":"\#(name)"\#(user)\#(deleted(g.gonePeople.contains(name)))}"#
        }
        private static func list(_ rows: [String]) -> String { "[\(rows.joined(separator: ","))]" }

        /// Everything the server answers as it stands now. A group Anna is not in answers 404.
        var answers: [String: (Int, String)] {
            var all: [String: (Int, String)] = [
                "POST auth/test": (200, #"{"user":\#(user()),"token":"anna"}"#), "GET me": (200, user()), "PUT me/photo": (200, user()),
                "PATCH me": (200, user()), "POST churches": (200, Self.record(groups[3])),
                "GET churches": (200, Self.list(groups.filter(\.hasAnna).map(Self.record))),
            ]
            for path in ["starter-songs", "blocks", "me/away"] { all["GET \(path)"] = (200, "[]") }
            for g in groups { all["POST \(g.path)/leave"] = (204, "") }
            for g in groups where g.hasAnna {
                let team = g.id("7E", "team")
                let members = g.members.map { name in
                    let id = name == "Anna" ? anna : g.id("3A", name)
                    return
                        #"{"teamIDs":["\#(team)"],"role":"\#(name == "Anna" ? g.role : "member")","displayName":"\#(name == "Anna" ? self.name : name)","userID":"\#(id)","part":"Vocals"}"#
                }
                all["GET \(g.path)"] = (200, Self.record(g))
                all["PATCH \(g.path)"] = (200, Self.record(g))
                for path in ["look", "parts"] { all["PUT \(g.path)/\(path)"] = (204, "") }
                all["POST \(g.path)/transfer"] = (204, "")
                all["DELETE me/photo"] = (204, "")
                all["DELETE \(g.path)/members/\(g.id("3A", "Priya"))"] = (204, "")
                all["GET \(g.path)/people"] = (200, Self.list(g.people.map { Self.person(g, $0) }))
                all["PUT \(g.path)/sundays/\(g.id("DA", g.dates[0]))/roles"] =
                    g.name == "Riverside" ? (404, #"{"error":true,"reason":"Not Found"}"#) : (204, "")
                all["POST \(g.path)/people"] = (200, Self.person(g, "Femke"))
                all["PATCH \(g.path)/people/\(g.id("4E", "Maya"))"] = (200, Self.person(g, g.people[0]))
                all["DELETE \(g.path)/people/\(g.id("4E", "Maya"))"] = (204, "")
                all["PUT \(g.path)/people/\(g.id("4E", "Maya"))/link"] = (200, Self.person(g, "Maya"))
                for (rows, id, json) in [("songs", "50", Self.song), ("events", "E0", Self.event), ("sundays", "DA", Self.date)] {
                    let (names, gone) = rows == "songs" ? (g.songs, g.goneSongs) : rows == "events" ? (g.events, g.goneEvents) : (g.dates, g.goneDates)
                    all["POST \(g.path)/\(rows)"] = (200, json(g, names.last!))
                    for change in ["PUT", "PATCH"] { all["\(change) \(g.path)/\(rows)/\(g.id(id, names[0]))"] = (200, json(g, names[0])) }
                    for name in gone { all["DELETE \(g.path)/\(rows)/\(g.id(id, name))"] = (204, "") }
                }
                all["GET \(g.path)/members"] = (200, Self.list(members))
                all["GET \(g.path)/teams"] = (200, #"[{"name":"\#(g.team)","archived":false,"memberIDs":["\#(anna)"],"id":"\#(team)"}]"#)
                all["GET \(g.path)/invites"] = (
                    200, #"[{"expiresAt":"2036-11-06T08:51:17Z","code":"\#(g.code)","role":"member","usedCount":0,"teamID":"\#(team)"}]"#
                )
                all["GET \(g.path)/changes"] = (
                    200,
                    #"{"notes":[],"serverTime":"\#(time)","prefs":[],"readyMarks":[],"people":\#(Self.list((g.people + g.gonePeople).map { Self.person(g, $0) })),"sundays":\#(Self.list((g.dates + g.goneDates).map { Self.date(g, $0) })),"songs":\#(Self.list((g.songs + g.goneSongs).map { Self.song(g, $0) })),"events":\#(Self.list((g.events + g.goneEvents).map { Self.event(g, $0) }))}"#
                )
                all["GET \(g.path)/sundays"] = (200, Self.list(g.dates.map { Self.date(g, $0) }))
                all["GET \(g.path)/events"] = (200, Self.list(g.events.map { Self.event(g, $0) }))
                for path in ["teams/\(team)/posts", "away", "reports", "catalog-songs"] { all["GET \(g.path)/\(path)"] = (200, "[]") }
                all["POST invites/\(g.code)/accept"] = (200, Self.record(g))
            }
            return all
        }
    }

    // MARK: What the phone shows

    /// Every fact about Anna's groups, by name, as the server holds it.
    private static func facts(_ server: Server) -> [String: String] {
        var facts = [
            "Anna": server.name, "Anna is 16": "\(server.age)", "Anna's picture": "\(server.photo)", "Starter songs": "\(server.starterSongs)",
        ]
        for g in server.groups {
            facts["\(g.id) in"] = "\(g.hasAnna)"
            guard g.hasAnna else { continue }
            facts["\(g.id) name"] = g.name
            facts["\(g.id) role"] = g.role
            facts["\(g.id) look"] = g.icon
            facts["\(g.id) parts"] = g.parts.joined(separator: ", ")
            facts["\(g.id) members"] = g.members.map { $0 == "Anna" ? server.name : $0 }.sorted().joined(separator: ", ")
            facts["\(g.id) team"] = g.team
            facts["\(g.id) invite"] = g.leads ? g.code : "none"
            facts["\(g.id) songs"] = g.songs.sorted().joined(separator: ", ")
            facts["\(g.id) events"] = g.events.sorted().joined(separator: ", ")
            facts["\(g.id) dates"] = g.dates.sorted().joined(separator: ", ")
            facts["\(g.id) without the app"] = g.people.filter { $0 != g.linked }.sorted().joined(separator: ", ")
            facts["\(g.id) choir"] = g.linked == nil ? g.choir ?? "nobody" : "Daniel"
        }
        return facts
    }

    /// The same facts as the phone holds them.
    private static func facts(_ store: Store) -> [String: String] {
        let anna = store.account?.user
        var facts = [
            "Anna": anna?.displayName ?? "", "Anna is 16": "\(anna?.ageConfirmed16 == true)", "Anna's picture": "\(anna?.photoVersion ?? 0)",
            "Starter songs": "\(store.showStarterSongs)",
        ]
        for g in Server().groups {
            let row = store.groups.first { $0.id == g.uuid }
            facts["\(g.id) in"] = "\(row != nil)"
            guard let row else { continue }
            facts["\(g.id) name"] = row.church.name
            facts["\(g.id) role"] = row.church.role.rawValue
            facts["\(g.id) look"] = row.church.icon
            facts["\(g.id) parts"] = row.church.parts.joined(separator: ", ")
            store.inGroup(g.uuid) { store in
                facts["\(g.id) members"] = store.account?.members.map(\.displayName).sorted().joined(separator: ", ")
                facts["\(g.id) team"] = store.account?.teamName
                facts["\(g.id) invite"] = store.account?.inviteCode ?? "none"
                facts["\(g.id) songs"] = store.state.currentRows.songs.map(\.title).sorted().joined(separator: ", ")
                facts["\(g.id) events"] = (store.state.sync?.events ?? []).map(\.title).sorted().joined(separator: ", ")
                facts["\(g.id) dates"] = (store.services).compactMap { date in
                    date.assignments.first { $0.value == .account(anna!.id) }?.key
                }.sorted().joined(separator: ", ")
                facts["\(g.id) without the app"] = store.peopleWithoutApp.map(\.displayName).sorted().joined(separator: ", ")
                let choir = store.services.compactMap { $0.assignments["Choir"] }.first
                facts["\(g.id) choir"] = choir.map { store.name(of: $0) } ?? "nobody"
            }
            if !row.isOpen { facts["\(g.id) dates"] = store.parkedGroup(g.uuid)?.dates.compactMap(\.myPart).sorted().joined(separator: ", ") }
        }
        return facts
    }

    // MARK: The reads and the changes

    private struct Phone {
        var account: AccountModel, store: Store, engine: SyncEngine
    }

    /// One way the app reads the server, on a phone that holds Anna's groups or on one she signs in on.
    private struct Read {
        var name: String, isSignIn = false
        var run: @MainActor (Phone) async -> Void
    }
    private static let launch = Read(name: "launch") { await $0.account.restore() }
    /// What a sign-in reads of the closed groups, on a phone that already holds them.
    private static let closedGroups = Read(name: "read of the closed groups") { await $0.account.refreshGroups() }
    /// The same read once Anna has opened another group, so it reads Riverside too.
    private static let closedRiverside = Read(name: "read of the closed groups, Riverside among them") { phone in
        phone.store.open(group: Server().groups[1].uuid)
        await phone.account.refreshGroups()
    }
    private static let refresh = Read(name: "refresh of the open group") { await $0.account.refresh() }
    private static let round = Read(name: "sync round") { await $0.engine.syncNow() }
    private static let signIn = Read(name: "sign-in", isSignIn: true) { await $0.account.signInForTest(id: "anna", name: "Anna") }
    /// The person opens a closed group and comes back to the first, each with the round that starts then. Only the first is due for a full one,
    /// so nothing reads New Life again once it is closed.
    private static let visit = Read(name: "visit to New Life") { phone in
        guard let open = phone.store.account?.church?.id else { return }
        phone.store.open(group: Server().groups[1].uuid)
        await phone.engine.syncNow()
        phone.store.open(group: open)
        await phone.engine.syncLight()
    }
    /// Anna gives a part to Priya, who is out of the group: the server refuses, and the round reads who is there now.
    private static let part = Read(name: "a part for a member who left") { phone in
        let riverside = Server().groups[0]
        let priya = PersonKey.account(UUID(uuidString: riverside.id("3A", "Priya"))!)
        phone.store.assign(["Keys": .account(UUID(uuidString: anna)!), "Choir": .name("Maya"), "Drums": priya], to: riverside.id("DA", "Keys"))
        await phone.engine.syncLight()
    }
    /// What Anna changes herself on this phone. The server's answer to it is newer than any read that left before.
    private static let rename = Read(name: "her new name for the open group") { _ = await $0.account.renameGroup(to: "Riverside (new)") }
    private static let noPicture = Read(name: "her removal of her picture") { _ = await $0.account.removePhoto() }
    private static let newName = Read(name: "her own new name") { _ = await $0.account.rename(to: "Anna (new)") }
    private static let starterSongs = Read(name: "her Starter songs switch") { await $0.account.setStarterSongs(true) }
    private static let join = Read(name: "her joining Hillside") { _ = await $0.account.join(code: Server().groups[3].code) }
    private static let leave = Read(name: "her leaving Grace Chapel") { _ = await $0.account.leaveChurch(Server().groups[2].uuid) }
    /// The answer to an invite holds the group's record, for a group she is already in too.
    private static let joinAgain = Read(name: "her joining the open group again") { _ = await $0.account.join(code: Server().groups[0].code) }
    private static let make = Read(name: "her making Hillside") {
        _ = await $0.account.createGroup(name: "Hillside", country: "NL", ccli: "", team: "Band")
    }
    private static let look = Read(name: "her look for the open group") {
        _ = await $0.account.setLook(GroupLook(icon: .leaf, color: .teal), for: Server().groups[0].uuid)
    }
    private static let parts = Read(name: "her new part for the open group") { phone in
        phone.store.addRole("Flute")
        await phone.engine.syncLight()
    }
    private static let picture = Read(name: "her new picture") { _ = await $0.account.setPhoto(Data([0xFF, 0xD8])) }
    private static let handOver = Read(name: "her handing over of the open group") { phone in
        guard let daniel = phone.store.account?.members.first(where: { $0.displayName == "Daniel" }) else { return }
        _ = await phone.account.handOver(to: daniel)
    }
    private static let addPerson = Read(name: "her adding a person") { _ = await $0.account.addPerson(named: "Femke") }
    private static let renamePerson = Read(name: "her new name for a person") { _ = await $0.account.rename(maya, to: "Maya (new)") }
    private static let removePerson = Read(name: "her removal of a person") { _ = await $0.account.remove(maya) }
    private static let linkPerson = Read(name: "her linking a person to a member") { phone in
        guard let daniel = phone.store.account?.members.first(where: { $0.displayName == "Daniel" }) else { return }
        _ = await phone.account.link(maya, to: daniel)
    }
    private static let renamePersonThere = Read(name: "her new name for a person in the group she opened") { phone in
        phone.store.open(group: Server().groups[0].uuid)
        await renamePerson.run(phone)
    }
    private static let maya = PersonDTO(id: UUID(uuidString: Server().groups[0].id("4E", "Maya"))!, displayName: "Maya")
    /// Anna opens a closed group, adds, changes and removes in it, and goes back at once: the round sends that after the group is closed.
    private static let edits = Read(name: "her changes in New Life") { phone in
        let g = Server().groups[1]
        let store = phone.store
        store.open(group: g.uuid)
        let day = Date(timeIntervalSince1970: 2_110_000_000)
        store.addGroupEvent(title: "Picnic", startsAt: day, endsAt: nil, place: "", note: "")
        store.updateGroupEvent(g.id("E0", g.events[0]), title: g.events[0] + " (new)", startsAt: day, endsAt: nil, place: "", note: "")
        store.deleteGroupEvent(g.id("E0", g.events[1]))
        guard var song = store.song(g.id("50", g.songs[0])) else { return XCTFail("New Life's songs are not on the phone") }
        song.title += " (new)"
        store.add(song)
        (song.id, song.title) = ("new-song", "How Great Thou Art")
        store.addTarget = .group(g.uuid)
        store.add(song)
        store.removeSong(g.id("50", g.songs[1]))
        store.assign([g.dates[0] + " (new)": .account(UUID(uuidString: anna)!), "Choir": .name("Maya")], to: g.id("DA", g.dates[0]))
        store.removeService(g.id("DA", g.dates[1]))
        store.planDate(kind: .service, date: day, place: "", sets: [], assignments: ["Flute": .account(UUID(uuidString: anna)!)])
        store.open(group: Server().groups[0].uuid)
        await phone.engine.syncLight()
        var after = Server()
        rowsOfNewLife.apply(&after)
        let mine = facts(store).filter { $0.key.hasPrefix(g.id) }
        XCTAssertEqual(mine, facts(after).filter { $0.key.hasPrefix(g.id) }, "not every change of hers went to the server and stayed here")
    }
    private static let removal = Read(name: "her removal of a member") { phone in
        guard let priya = phone.store.account?.members.first(where: { $0.displayName == "Priya" }) else { return }
        _ = await phone.account.remove(priya)
    }

    private struct Change {
        var name: String
        var apply: @Sendable (inout Server) -> Void
    }
    /// Riverside and New Life change in every way a group can, Anna is taken out of Grace Chapel and put in Hillside, and has a new picture.
    private static let everything = Change(name: "everything changes") { server in
        server.photo = 2
        for i in 0...1 { server.groups[i].changeEverything() }
        server.groups[2].hasAnna = false
        server.groups[3].hasAnna = true
    }
    private static let renamed = Change(name: "Anna has a new name") { $0.name = "Anna (new)" }
    private static let pictureGone = Change(name: "Anna has no picture") { $0.photo = 0 }
    private static let switched = Change(name: "the Starter songs are on") { $0.starterSongs = true }
    /// She says she is 16 or older as she joins or makes a group.
    private static let inHillside = Change(name: "Anna is in Hillside") { server in
        server.groups[3].hasAnna = true
        server.age = true
    }
    private static let looked = Change(name: "Riverside has a new look") { $0.groups[0].icon = "leaf" }
    private static let partAdded = Change(name: "Riverside has a new part") { $0.groups[0].parts.append("Flute") }
    private static let openGroupGone = Change(name: "Anna is taken out of the open group") { $0.groups[0].hasAnna = false }
    private static let noLeader = Change(name: "Anna leads Riverside no more") { $0.groups[0].role = "member" }
    private static let outOfGrace = Change(name: "Anna is out of Grace Chapel") { $0.groups[2].hasAnna = false }
    private static let memberGone = Change(name: "Priya leaves Riverside") { $0.groups[0].members.removeLast() }
    private static let personAdded = Change(name: "Femke serves too") { $0.groups[0].people.append("Femke") }
    private static let personRenamed = Change(name: "Maya has a new name") { server in
        server.groups[0].people[0] = "Maya (new)"
        server.groups[0].choir = "Maya (new)"
    }
    private static let personGone = Change(name: "Maya serves no more") { server in
        server.groups[0].gonePeople = [server.groups[0].people.removeFirst()]
        server.groups[0].choir = nil
    }
    private static let personLinked = Change(name: "Maya is Daniel") { $0.groups[0].linked = "Maya" }
    private static let rowsOfNewLife = Change(name: "New Life's songs, events and dates change") { $0.groups[1].changeRows() }

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-overlap-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func phone(in folder: URL, token: String?) -> Phone {
        let store = Store(directory: folder)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: token), baseURL: URL(string: "https://pe.test")!, session: session)
        return Phone(account: account, store: store, engine: SyncEngine(store: store, account: account, clock: ManualClock()))
    }

    /// Anna's phone with everything the server has of her groups, Riverside open.
    private func settledPhone() async -> URL {
        StubServer.routes = Server().answers
        let folder = dir.appendingPathComponent("settled", isDirectory: true)
        let phone = phone(in: folder, token: nil)
        await phone.account.signInForTest(id: "anna", name: "Anna")
        for g in Server().groups.filter(\.hasAnna).reversed() {
            await phone.account.open(group: g.uuid)
            await phone.engine.syncNow()
        }
        XCTAssertEqual(Self.facts(phone.store), Self.facts(Server()))
        return folder
    }

    private func start(_ read: Read, from settled: URL) throws -> Phone {
        let folder = dir.appendingPathComponent("case-\(UUID().uuidString)", isDirectory: true)
        if !read.isSignIn { try FileManager.default.copyItem(at: settled, to: folder) }
        return phone(in: folder, token: read.isSignIn ? nil : "anna")
    }

    // MARK: The check

    /// Plays `first` with each answer the change makes old held in turn, while the change happens and `second` reads it. What the second read
    /// brought must still be there once the first is through.
    private func check(_ first: Read, _ seconds: [(Read, [Change])]) async throws {
        let settled = await settledPhone()
        let before = Server()
        StubServer.log = []
        await first.run(try start(first, from: settled))
        let asked = StubServer.log.filter { $0.hasPrefix("GET ") }
        for (second, changes) in seconds {
            var brought = 0
            for change in changes {
                var after = before
                after.time = "2026-11-04T10:05:00Z"
                change.apply(&after)
                for (i, request) in asked.enumerated() where before.answers[request]?.1 != after.answers[request]?.1 {
                    let nth = asked[...i].count { $0 == request }
                    let (kept, shown) = try await play(first, holding: request, nth, second, change, before, after, from: settled)
                    brought += kept.count
                    XCTAssertEqual(
                        shown.filter { kept[$0.key] != nil }, kept,
                        "\(first.name), answer \(nth) to \(request) comes last, after \(second.name): \(change.name)")
                }
            }
            XCTAssertGreaterThan(brought, 0, "\(second.name) read nothing new during \(first.name)")
        }
    }

    /// The facts of the change that the second read brought, and every fact the phone shows at the end.
    private func play(
        _ first: Read, holding request: String, _ nth: Int, _ second: Read, _ change: Change, _ before: Server, _ after: Server, from settled: URL
    ) async throws -> (brought: [String: String], shown: [String: String]) {
        StubServer.routes = before.answers
        let phone = try start(first, from: settled)
        StubServer.hold(request)
        let reading = Task { await first.run(phone) }
        for _ in 1..<nth {
            await StubServer.waitUntilHeld(request)
            StubServer.release(request)
            StubServer.hold(request)
        }
        await StubServer.waitUntilHeld(request)
        StubServer.stopHolding(request)
        StubServer.routes = after.answers
        let old = Self.facts(before)
        let new = Self.facts(after)
        let was = Self.facts(phone.store)
        await second.run(phone)
        let read = Self.facts(phone.store)
        // The server gave the held answer before the change.
        StubServer.routes[request] = before.answers[request]
        StubServer.release(request)
        StubServer.routes = after.answers
        await reading.value
        let brought = new.filter { old[$0.key] != $0.value && read[$0.key] == $0.value && was[$0.key] != $0.value }
        return (brought, Self.facts(phone.store))
    }

    private static let fromServer = [everything, openGroupGone, noLeader]
    private static let ownPeople = [
        (addPerson, [personAdded]), (renamePerson, [personRenamed]), (removePerson, [personGone]), (linkPerson, [personLinked]),
    ]
    private static let ownInTheGroup = [(rename, [everything]), (handOver, [everything]), (removal, [memberGone]), (look, [looked]), (joinAgain, [looked])]
    private static let ownGroups = [(join, [inHillside]), (make, [inHillside]), (leave, [outOfGrace])]
    private static let ownUser = [(picture, [everything]), (noPicture, [pictureGone]), (newName, [renamed]), (starterSongs, [switched])]

    func testALaunchIsOvertaken() async throws {
        try await check(
            Self.launch,
            [(Self.launch, Self.fromServer), (Self.refresh, Self.fromServer), (Self.round, Self.fromServer), (Self.part, [Self.memberGone])])
    }

    func testALaunchIsOvertakenByHerOwnChange() async throws {
        try await check(Self.launch, Self.ownInTheGroup + Self.ownGroups + Self.ownUser + [(Self.parts, [Self.partAdded])])
    }

    func testARefreshIsOvertaken() async throws {
        try await check(
            Self.refresh,
            [(Self.launch, Self.fromServer), (Self.refresh, Self.fromServer), (Self.round, Self.fromServer), (Self.part, [Self.memberGone])]
                + Self.ownInTheGroup + [(Self.parts, [Self.partAdded])])
    }

    /// One round never overtakes another: a round waits for the one before it.
    func testASyncRoundIsOvertaken() async throws {
        try await check(
            Self.round, [(Self.launch, Self.fromServer), (Self.refresh, Self.fromServer), (Self.closedRiverside, [Self.everything])])
    }

    func testASyncRoundIsOvertakenByHerOwnChange() async throws {
        try await check(Self.round, Self.ownInTheGroup + Self.ownGroups + Self.ownPeople)
    }

    func testAReadOfWhoIsLeftIsOvertaken() async throws {
        try await check(Self.part, [(Self.removal, [Self.memberGone])] + Self.ownPeople)
    }

    func testAReadOfTheClosedGroupsIsOvertaken() async throws {
        try await check(Self.closedGroups, [(Self.edits, [Self.rowsOfNewLife]), (Self.visit, [Self.everything])])
    }

    /// The dates of a group that is not open name the people in it too (`DateListTests`), so they can be older than a name Anna gave there.
    func testAReadOfTheClosedGroupsIsOvertakenByANewNameForAPerson() async throws {
        try await check(Self.closedRiverside, [(Self.renamePersonThere, [Self.personRenamed])])
    }

    func testASignInIsOvertaken() async throws {
        try await check(
            Self.signIn, [(Self.launch, Self.fromServer), (Self.refresh, Self.fromServer), (Self.round, Self.fromServer), (Self.visit, [Self.everything])])
    }

    /// Anna signs in on a new phone and opens an invite while it still reads her groups: that list, from before the join, is no use, and nothing
    /// else has read her other groups yet.
    func testAJoinDuringASignInLeavesNoGroupOut() async throws {
        let phone = try start(Self.signIn, from: await settledPhone())
        StubServer.hold("GET churches")
        let signingIn = Task { await Self.signIn.run(phone) }
        await StubServer.waitUntilHeld("GET churches")
        StubServer.stopHolding("GET churches")
        var after = Server()
        after.groups[3].hasAnna = true
        StubServer.routes = after.answers
        await Self.join.run(phone)
        StubServer.release("GET churches")
        await signingIn.value
        XCTAssertEqual(Set(phone.store.groups.map(\.church.name)), ["Riverside", "New Life", "Grace Chapel", "Hillside"])
    }

    /// Anna adds or renames a person while the round reads who is left, and the round gets no further answer to put an older list right. The list
    /// on its way does not know the new name: she stays on the phone, and Maya keeps her part in what goes up.
    func testAPersonChangedWhileTheRoundReadsWhoIsLeftStays() async throws {
        let settled = await settledPhone()
        for (own, change) in [(Self.renamePerson, Self.personRenamed), (Self.addPerson, Self.personAdded)] {
            var before = Server()
            Self.memberGone.apply(&before)
            var after = before
            change.apply(&after)
            let riverside = before.groups[0]
            let people = "GET \(riverside.path)/people"
            let phone = try start(Self.part, from: settled)
            StubServer.routes = before.answers
            StubServer.hold(people)
            let sending = Task { await Self.part.run(phone) }
            await StubServer.waitUntilHeld(people)
            StubServer.stopHolding(people)
            StubServer.routes = after.answers
            await own.run(phone)
            StubServer.routes[people] = before.answers[people]
            StubServer.release(people)
            StubServer.routes = after.answers
            StubServer.routes["GET \(riverside.path)/changes"] = (500, "")
            await sending.value
            let fact = "\(riverside.id) without the app"
            XCTAssertEqual(Self.facts(phone.store)[fact], Self.facts(after)[fact], own.name)
            let sent = String(decoding: try XCTUnwrap(StubServer.bodies["PUT \(riverside.path)/sundays/\(riverside.id("DA", "Keys"))/roles"]), as: UTF8.self)
            XCTAssertTrue(sent.contains(riverside.id("4E", "Maya")), "\(own.name): \(sent)")
        }
    }

    /// Anna joins Hillside and is taken out of it while the phone still reads it: the newer list, without it, stays.
    func testAJoinIsOvertaken() async throws {
        let settled = await settledPhone()
        let alone = Server()
        var joined = alone
        joined.groups[3].hasAnna = true
        for request in ["members", "teams", "invites"].map({ "GET \(joined.groups[3].path)/\($0)" }) {
            StubServer.routes = joined.answers
            let phone = try start(Self.launch, from: settled)
            StubServer.hold(request)
            let joining = Task { await phone.account.join(code: joined.groups[3].code) }
            await StubServer.waitUntilHeld(request)
            StubServer.stopHolding(request)
            StubServer.routes = alone.answers
            await phone.engine.syncNow()
            StubServer.routes = joined.answers
            StubServer.release(request)
            await joining.value
            XCTAssertEqual(Self.facts(phone.store), Self.facts(alone), request)
        }
    }

    /// A newer read that failed brought nothing, so the older answer still counts, and nothing is asked for again.
    func testAFailedNewerReadLeavesTheOlderAnswer() async throws {
        let phone = try start(Self.launch, from: await settledPhone())
        StubServer.hold("GET churches")
        let older = Task { try? await phone.account.refreshGroupList() }
        await StubServer.waitUntilHeld("GET churches")
        StubServer.stopHolding("GET churches")
        StubServer.routes["GET churches"] = (500, "")
        try? await phone.account.refreshGroupList()
        var after = Server()
        after.groups[3].hasAnna = true
        StubServer.routes = after.answers
        StubServer.release("GET churches")
        StubServer.routes["GET churches"] = (500, "")
        await older.value
        XCTAssertEqual(Set(phone.store.groups.map(\.church.name)), ["Riverside", "New Life", "Grace Chapel", "Hillside"])
    }
}
