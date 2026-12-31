import XCTest

@testable import Domain
@testable import PraiseLineup

/// What the server answers about a group changes only that group on the phone, whichever group is open when the answer comes (#1568).
/// Anna leads three churches and asks for something in the open one, Riverside. While the answer is on its way she opens another church,
/// leaves the open one, is taken out of it, or joins a church she lost again. The test plays every order of up to two of those moves for
/// every request, with each of the request's answers held in turn. Maya, who has no app, serves in all three churches, so an answer
/// written by her name shows as well.
@MainActor
final class LateAnswerGroupTests: XCTestCase {
    private var dir: URL!
    private var session: URLSession!
    private nonisolated static let anna = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private nonisolated static let daniel = "5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A"

    /// One of Anna's churches as the server holds it.
    private struct Church: Sendable {
        var id: String, name: String, third: (id: String, name: String), song: String, code: String
        var team: String { "7E" + id.dropFirst(2) }
        var maya: String { "3A" + id.dropFirst(2) }
        var path: String { "churches/\(id)" }
        var uuid: UUID { UUID(uuidString: id)! }
    }
    private nonisolated static let riverside = Church(
        id: "A70D0099-4019-42AF-B2B2-5CA463ED2D9A", name: "Riverside", third: ("1B0D0099-4019-42AF-B2B2-5CA463ED2D9A", "Priya"),
        song: "Holy, Holy, Holy", code: "RT4MWL")
    private nonisolated static let newLife = Church(
        id: "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A", name: "New Life", third: ("2B0D0099-4019-42AF-B2B2-5CA463ED2D9A", "Tom"),
        song: "Amazing Grace", code: "HQ7ZKD")
    private nonisolated static let praise = Church(
        id: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A", name: "Praise Church", third: ("4B0D0099-4019-42AF-B2B2-5CA463ED2D9A", "Sarah"),
        song: "Be Thou My Vision", code: "M3XV9P")
    private nonisolated static let churches = [riverside, newLife, praise]

    /// What this phone holds of one church.
    private struct Shown: Equatable {
        var name: String, role = "church_admin", icon: String?
        var members: [String], withoutApp = ["Maya Jansen"], keys: String? = "Maya Jansen", songs: [String], code: String
        nonisolated init(_ church: Church, _ change: (inout Shown) -> Void = { _ in }) {
            name = church.name
            members = ["Anna", "Daniel", church.third.name]
            songs = [church.song]
            code = church.code
            change(&self)
        }
        @MainActor init?(_ id: UUID, on store: Store) {
            guard let held = store.inGroup(id, { ($0.account, $0.peopleWithoutApp, $0.services, $0.state.currentRows.songs) }), let church = held.0?.church
            else { return nil }
            name = church.name
            role = church.role.rawValue
            icon = church.icon
            members = held.0?.members.map(\.displayName).sorted() ?? []
            withoutApp = held.1.map(\.displayName).sorted()
            keys = held.2.first?.assignments["Keys"].map { key in
                switch key {
                case .account(let user): held.0?.members.first { $0.userID == user }?.displayName ?? "someone else"
                case .name(let name): name
                }
            }
            songs = held.3.map(\.title)
            code = held.0?.inviteCode ?? "none"
        }
        func differences(from other: Shown) -> String {
            let pairs = zip(Mirror(reflecting: self).children, Mirror(reflecting: other).children).filter { "\($0.value)" != "\($1.value)" }
            return "\(name) shows " + pairs.map { "\($0.label!) \($0.value), not \($1.value)" }.joined(separator: "; ")
        }
    }

    /// What Anna's phone holds as the app opens: her churches, nothing, or her sign-in alone, since the server's list of her churches never came.
    private enum Phone { case settled, new, signedInOnly }

    /// One thing the app asks the server about Riverside: its requests, what the server answers those that change something, Riverside in the
    /// server's list from then on, and Riverside on this phone once the answers are in (nil: Anna has left it).
    private struct Ask {
        var name: String, requests: [String], answers: [String: (Int, String)] = [:]
        var listed = group(LateAnswerGroupTests.riverside)
        var riverside: Shown? = Shown(LateAnswerGroupTests.riverside)
        /// Where Anna is while the first answer is on its way.
        var start = Whereabouts(isIn: churches, open: LateAnswerGroupTests.riverside)
        var phone = Phone.settled
        var send: @MainActor (AccountModel) async -> Void
    }

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-late-group-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: The server

    private nonisolated static func group(_ church: Church, name: String? = nil, role: String = "church_admin") -> String {
        #"{"name":"\#(name ?? church.name)","id":"\#(church.id)","role":"\#(role)","country":"NL","kind":"church"}"#
    }
    private static func person(_ name: String, id: String, linkedTo user: String? = nil) -> String {
        #"{"id":"\#(id)","displayName":"\#(name)"\#(user.map { #","userID":"\#($0)""# } ?? "")}"#
    }

    /// What the server answers about a church while Anna is in it, `listed` as its list has it.
    private static func answers(about church: Church, listed: String) -> [String: (Int, String)] {
        let people = [(anna, "Anna", "church_admin"), (daniel, "Daniel", "leader"), (church.third.id, church.third.name, "member")]
        let members = people.map { #"{"teamIDs":["\#(church.team)"],"role":"\#($0.2)","displayName":"\#($0.1)","userID":"\#($0.0)","part":"Vocals"}"# }
        let date =
            #"{"id":"D0\#(church.id.dropFirst(2))","teamID":"\#(church.team)","serviceAt":"2036-11-09T09:00:00Z","title":"","notes":"","scriptNote":"","kind":"service","place":"","sets":[],"songs":[],"roles":[{"personID":"\#(church.maya)","personName":"Maya Jansen","roleName":"Keys"}]}"#
        let song =
            #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"50\#(church.id.dropFirst(2))","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","copyright":"","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"[D]\#(church.song)","title":"\#(church.song)","archived":false}"#
        return [
            "GET \(church.path)": (200, listed),
            "GET \(church.path)/members": (200, "[\(members.joined(separator: ","))]"),
            "GET \(church.path)/teams": (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(anna)"],"id":"\#(church.team)"}]"#),
            "GET \(church.path)/invites": (
                200, #"[{"expiresAt":"2036-11-06T08:51:17Z","code":"\#(church.code)","role":"member","usedCount":0,"teamID":"\#(church.team)"}]"#
            ),
            "GET \(church.path)/changes": (
                200,
                #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[],"sundays":[\#(date)],"readyMarks":[],"songs":[\#(song)],"people":[\#(person("Maya Jansen", id: church.maya))]}"#
            ),
            "GET \(church.path)/sundays": (200, "[\(date)]"),
            "GET \(church.path)/events": (200, "[]"),
            "GET \(church.path)/teams/\(church.team)/posts": (200, "[]"),
            "POST \(church.path)/leave": (204, ""),
        ]
    }

    /// The churches the server has Anna in, in its list and at their own addresses, once it has done what `ask` wants; a church she is not
    /// in answers 404.
    private func serve(_ churches: [Church], after ask: Ask? = nil) {
        func listed(_ church: Church) -> String { church.id == Self.riverside.id ? ask?.listed ?? Self.group(church) : Self.group(church) }
        for church in Self.churches {
            var answers = Self.answers(about: church, listed: listed(church))
            if church.id == Self.riverside.id { answers.merge(ask?.answers ?? [:]) { $1 } }
            let isIn = churches.contains { $0.id == church.id }
            for (key, answer) in answers { StubServer.routes[key] = isIn ? answer : nil }
            StubServer.routes["POST invites/\(church.code)/accept"] = (200, listed(church))
        }
        StubServer.routes["GET churches"] = (200, "[\(churches.map(listed).joined(separator: ","))]")
    }

    // MARK: The phone

    private func phone(in folder: URL, token: String?) -> (account: AccountModel, store: Store) {
        let store = Store(directory: folder)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: token), baseURL: URL(string: "https://pe.test")!, session: session)
        return (account, store)
    }

    /// Anna's phone with everything the server has of her three churches, Riverside open.
    private func settledPhone() async -> URL {
        let user = #"{"ageConfirmed16":true,"displayName":"Anna","id":"\#(Self.anna)"}"#
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"anna"}"#)
        StubServer.routes["GET me"] = (200, user)
        for list in ["GET starter-songs", "GET blocks", "GET me/away"] { StubServer.routes[list] = (200, "[]") }
        serve(Self.churches)
        let settled = dir.appendingPathComponent("settled", isDirectory: true)
        let (account, store) = phone(in: settled, token: nil)
        await account.signInForTest(id: "anna", name: "Anna")
        let engine = SyncEngine(store: store, account: account, clock: ManualClock())
        for church in Self.churches.reversed() {
            await account.open(group: church.uuid)
            await engine.syncNow()
        }
        XCTAssertEqual(store.account?.church?.name, "Riverside")
        for church in Self.churches { XCTAssertEqual(Shown(church.uuid, on: store), Shown(church)) }
        return settled
    }

    /// Anna's phone after a sign-in that ended before the server's list of her churches came.
    private func signedInOnlyPhone() async -> URL {
        StubServer.routes["GET churches"] = nil
        let folder = dir.appendingPathComponent("signed-in", isDirectory: true)
        let (account, store) = phone(in: folder, token: nil)
        await account.signInForTest(id: "anna", name: "Anna")
        XCTAssertEqual(store.account?.user.displayName, "Anna")
        XCTAssertTrue(store.groups.isEmpty)
        return folder
    }

    // MARK: The moves while an answer is on its way

    private enum Move: String, CaseIterable { case openRiverside, openNewLife, openPraise, leave, takenOut, joinAgain }

    /// Where the moves leave Anna: the churches she is in, the open one, and those she lost on the way.
    private struct Whereabouts {
        var isIn: [Church], open: Church?, lost: [Church] = []

        /// Whether a church she never lost, so what this phone held of it is still here.
        func kept(_ church: Church) -> Bool { !lost.contains { $0.id == church.id } }

        /// She leaves a church, or a leader takes her out: the first by name of the others opens.
        mutating func lose(_ church: Church) {
            isIn.removeAll { $0.id == church.id }
            if open?.id == church.id { open = isIn.min { $0.name < $1.name } }
        }

        /// nil when the move cannot be made: that church is open already or not hers, none is open to leave, or none was lost.
        func after(_ move: Move) -> Whereabouts? {
            var next = self
            switch move {
            case .openRiverside, .openNewLife, .openPraise:
                let church = move == .openRiverside ? riverside : move == .openNewLife ? newLife : praise
                guard open?.id != church.id, isIn.contains(where: { $0.id == church.id }) else { return nil }
                next.open = church
            case .leave, .takenOut:
                guard let church = open else { return nil }
                next.lose(church)
                next.lost.append(church)
            case .joinAgain:
                guard let church = lost.last, !isIn.contains(where: { $0.id == church.id }) else { return nil }
                next.isIn.append(church)
                next.open = church
            }
            return next
        }

        /// Every order of up to `most` moves from here, each with where it leaves her.
        func orders(upTo most: Int) -> [[(move: Move, at: Whereabouts)]] {
            guard most > 0 else { return [] }
            return Move.allCases.flatMap { move in
                after(move).map { next in [[(move, next)]] + next.orders(upTo: most - 1).map { [(move, next)] + $0 } } ?? []
            }
        }
    }

    /// Makes a move on the phone and the server, where it leaves Anna at `next`.
    private func make(_ move: Move, to next: Whereabouts, after ask: Ask, _ account: AccountModel, _ store: Store) async {
        switch move {
        case .openRiverside, .openNewLife, .openPraise: store.open(group: next.open!.uuid)
        case .leave:
            await account.leaveChurch()
            serve(next.isIn, after: ask)
        case .takenOut:
            serve(next.isIn, after: ask)
            try? await account.refreshGroupList()
        case .joinAgain:
            serve(next.isIn, after: ask)
            await account.join(code: next.open!.code)
        }
    }

    // MARK: The check

    /// Every case of `ask` that leaves something else on the phone than its moves and its own church's answer.
    private func faults(of ask: Ask, from saved: URL?, upTo most: Int) async throws -> [String] {
        var faults: [String] = []
        for request in ask.requests {
            for order in ask.start.orders(upTo: most) {
                let folder = dir.appendingPathComponent("case", isDirectory: true)
                try? FileManager.default.removeItem(at: folder)
                if let saved { try FileManager.default.copyItem(at: saved, to: folder) }
                serve(ask.start.isIn, after: ask)
                let (account, store) = phone(in: folder, token: saved == nil ? nil : "anna")

                StubServer.hold(request)
                let asking = Task { await ask.send(account) }
                await StubServer.waitUntilHeld(request)
                StubServer.stopHolding(request)
                // The server has given this answer; what it would say after the moves is not in it.
                let answer = StubServer.routes[request]
                for step in order { await make(step.move, to: step.at, after: ask, account, store) }
                let later = StubServer.routes[request]
                StubServer.routes[request] = answer
                StubServer.release(request)
                StubServer.routes[request] = later
                await asking.value

                var at = order.last!.at
                // Taken out and joined again since, she is in it now, whatever the leave she asked for before says.
                if ask.riverside == nil, at.kept(Self.riverside) { at.lose(Self.riverside) }
                let title = "\(ask.name), \(request.replacing(Self.riverside.path, with: "Riverside")) held, \(order.map(\.move.rawValue)): "
                let open = Self.churches.first { $0.uuid == store.account?.church?.id }
                if open?.id != at.open?.id { faults.append(title + "Anna has \(at.open?.name ?? "no church") open, the phone \(open?.name ?? "none")") }
                for church in Self.churches {
                    let shown = Shown(church.uuid, on: store)
                    let isIn = at.isIn.contains { $0.id == church.id }
                    if (shown != nil) != isIn { faults.append(title + "Anna is \(isIn ? "" : "not ")in \(church.name), the phone says otherwise") }
                    // A church she joins again, or one this phone never opened, holds what its next sync brings.
                    guard isIn, at.kept(church), ask.phone == .settled, let shown else { continue }
                    let expected = church.id == Self.riverside.id ? ask.riverside! : Shown(church)
                    if shown != expected { faults.append(title + shown.differences(from: expected)) }
                }
            }
        }
        return faults
    }

    private static let maya = riverside.maya
    private static let people: [Ask] = [
        Ask(
            name: "add a person", requests: ["POST \(riverside.path)/people"],
            answers: [
                "GET \(riverside.path)/people": (200, "[\(person("Maya Jansen", id: maya))]"),
                "POST \(riverside.path)/people": (200, person("Noor Bakker", id: "4E0D0099-4019-42AF-B2B2-5CA463ED2D9A")),
            ],
            riverside: Shown(riverside) { $0.withoutApp = ["Maya Jansen", "Noor Bakker"] }
        ) { await $0.addPerson(named: "Noor Bakker") },
        Ask(
            name: "rename a person", requests: ["PATCH \(riverside.path)/people/\(maya)"],
            answers: ["PATCH \(riverside.path)/people/\(maya)": (200, person("Maya de Vries", id: maya))],
            riverside: Shown(riverside) {
                $0.withoutApp = ["Maya de Vries"]
                $0.keys = "Maya de Vries"
            }
        ) { await $0.rename(mayaDTO, to: "Maya de Vries") },
        Ask(
            name: "remove a person", requests: ["DELETE \(riverside.path)/people/\(maya)"],
            answers: ["DELETE \(riverside.path)/people/\(maya)": (204, "")],
            riverside: Shown(riverside) {
                $0.withoutApp = []
                $0.keys = nil
            }
        ) { await $0.remove(mayaDTO) },
        Ask(
            name: "link a person", requests: ["PUT \(riverside.path)/people/\(maya)/link"],
            answers: ["PUT \(riverside.path)/people/\(maya)/link": (200, person("Maya Jansen", id: maya, linkedTo: daniel))],
            riverside: Shown(riverside) {
                $0.withoutApp = []
                $0.keys = "Daniel"
            }
        ) { await $0.link(mayaDTO, to: danielDTO) },
    ]
    private static var mayaDTO: PersonDTO { PersonDTO(id: UUID(uuidString: maya)!, displayName: "Maya Jansen") }
    private static var danielDTO: MemberDTO {
        MemberDTO(userID: UUID(uuidString: daniel)!, displayName: "Daniel", role: .leader, teamIDs: [UUID(uuidString: riverside.team)!], part: "Vocals")
    }
    private static let load = ["members", "teams", "invites"].map { "GET \(riverside.path)/\($0)" }

    private static let group: [Ask] = [
        Ask(
            name: "hand over", requests: ["POST \(riverside.path)/transfer", "GET \(riverside.path)"] + load,
            answers: ["POST \(riverside.path)/transfer": (204, "")], listed: group(riverside, role: "leader"),
            riverside: Shown(riverside) { $0.role = "leader" }
        ) { await $0.handOver(to: danielDTO) },
        Ask(
            name: "rename the group", requests: ["PATCH \(riverside.path)"],
            answers: ["PATCH \(riverside.path)": (200, group(riverside, name: "Riverside North"))], listed: group(riverside, name: "Riverside North"),
            riverside: Shown(riverside) { $0.name = "Riverside North" }
        ) { await $0.renameGroup(to: "Riverside North") },
        Ask(
            name: "remove a member", requests: ["DELETE \(riverside.path)/members/\(daniel)"],
            answers: ["DELETE \(riverside.path)/members/\(daniel)": (204, "")], riverside: Shown(riverside) { $0.members = ["Anna", "Priya"] }
        ) { await $0.remove(danielDTO) },
        Ask(
            name: "pick a look", requests: ["PUT \(riverside.path)/look"], answers: ["PUT \(riverside.path)/look": (204, "")],
            riverside: Shown(riverside) { $0.icon = "leaf" }
        ) { await $0.setLook(GroupLook(icon: .leaf, color: .teal), for: riverside.uuid) },
        Ask(name: "leave", requests: ["POST \(riverside.path)/leave"], riverside: nil) { await $0.leaveChurch(riverside.uuid) },
    ]

    /// What the app reads by itself: as it opens, as a church opens, and in every round of sync.
    private static let reads: [Ask] = [
        Ask(name: "read the members", requests: ["GET \(riverside.path)/members"]) { await $0.refreshMembers() },
        Ask(name: "refresh", requests: ["GET \(riverside.path)"] + load) { await $0.refresh() },
        Ask(name: "open the app", requests: ["GET me"] + load) { await $0.restore() },
        Ask(
            name: "open the app, taken out of Riverside", requests: ["members", "teams", "invites"].map { "GET \(newLife.path)/\($0)" },
            start: Whereabouts(isIn: [newLife, praise], open: newLife)
        ) { await $0.restore() },
        Ask(name: "open the app, no church read yet", requests: load, start: Whereabouts(isIn: churches, open: nil), phone: .signedInOnly) {
            await $0.restore()
        },
        Ask(name: "sign in on a new phone", requests: load, start: Whereabouts(isIn: churches, open: nil), phone: .new) {
            await $0.signInForTest(id: "anna", name: "Anna")
        },
        Ask(name: "sign in on a new phone, in one church", requests: load, start: Whereabouts(isIn: [riverside], open: nil), phone: .new) {
            await $0.signInForTest(id: "anna", name: "Anna")
        },
        Ask(name: "read the other churches", requests: ["members", "changes", "events", "sundays"].map { "GET \(newLife.path)/\($0)" }) {
            await $0.refreshGroups()
        },
    ]

    func testAnAnswerAboutAChurchChangesOnlyThatChurch() async throws {
        let saved: [Phone: URL] = [.settled: await settledPhone(), .signedInOnly: await signedInOnlyPhone()]
        for ask in Self.people + Self.group + Self.reads {
            let found = try await faults(of: ask, from: saved[ask.phone], upTo: 2)
            XCTAssertEqual(found, [], ask.name)
        }
    }
}
