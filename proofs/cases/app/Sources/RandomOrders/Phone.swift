import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One phone: the app's own store, sign-in and sync, with whoever is signed in on it.
@MainActor
final class Phone {
    let name: String
    /// Who is signed in, or was last.
    private(set) var person: String
    private let folder: URL
    /// The sign-in the phone keeps while the app is closed.
    private let signIn = MemorySessionStorage()
    private(set) var store: Store, account: AccountModel, engine: SyncEngine
    /// The song editor while it is open.
    var editor: (opening: SongEditorOpening, draft: SongEditorDraft)?
    /// A round whose answer is held back.
    private(set) var round: Task<Void, Never>?
    /// A leave whose answer is held back.
    private(set) var leaving: Task<Void, Never>?
    /// The date and run of stage mode this phone leads now.
    var leads: (date: String, run: LiveRun)?
    /// The name of a person without the app whose add failed, and the group of the page it stands on.
    var unanswered: (name: String, group: Int)?
    /// The rounds that apps closed since were in, each with the answer it still waits for.
    private var dropped: [(answer: Server.Held, round: Task<Void, Never>)] = []
    /// What Settings said the server did not take, by group, until the facts have read it: the next round that ends well takes the line away.
    var refusals: [Int: Set<String>] = [:]
    /// Something of the person's own that waited before the last round and waits still, though that round ended well.
    private(set) var leftBehind: String?
    /// The last round was a full one that ended well, and it never read the person's away days.
    private(set) var missedAwayDays = false
    /// The app asked for a round while one was held back; it runs once that one ends.
    private var owesRound = false

    /// A new phone with nobody signed in; `person` is who signs in first.
    init(_ name: String, person: String, in folder: URL) {
        (self.name, self.person, self.folder) = (name, person, folder)
        (store, account, engine) = Self.app(name, at: folder, signIn)
    }

    private static func app(_ name: String, at folder: URL, _ signIn: MemorySessionStorage) -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Link.self]
        let account = AccountModel(
            store: store, storage: signIn, baseURL: URL(string: "https://\(name.lowercased()).orders.invalid")!, session: URLSession(configuration: config))
        return (store, account, SyncEngine(store: store, account: account, clock: StoppedClock()))
    }

    // MARK: Where it stands

    var isSignedIn: Bool { store.account != nil }
    var isOnline: Bool { !Server.now.offline.contains(name) }
    /// The number of the group that is open.
    var open: Int? { store.account?.church.flatMap { church in Server.now.groups.firstIndex { $0.id == church.id.uuidString } } }
    /// What the phone keeps of a group, open or not, and also while an ended sign-in hides it.
    func rows(of g: Int) -> GroupRows? { store.state.groups[Server.now.groups[g].id]?.rows }
    /// Whether the phone says the group is blocked, as it last heard.
    func showsBlocked(_ g: Int) -> Bool { store.groups.contains { $0.church.id.uuidString == Server.now.groups[g].id && $0.church.blocked } }
    func waits(in g: Int) -> Bool { rows(of: g)?.sync?.outbox.isEmpty == false }
    /// What the person changed that is in no group and not sent yet.
    private var ownWaiting: [String] { (store.awayUnsent ? ["away days"] : []) + store.starterPrefsToSend().map { "settings on \($0.id)" } }

    // MARK: Sync, and the app itself

    func sync(full: Bool) async {
        guard round == nil else {
            owesRound = true
            return
        }
        let engine = engine
        // No round runs without a group.
        let opened = open
        let waited = opened == nil ? [] : ownWaiting
        if full { await engine.syncNow() } else { await engine.syncLight() }
        ended(engine)
        let isWell = engine.status.outcome == .idle
        leftBehind = isWell ? ownWaiting.first { waited.contains($0) } : nil
        // A round that finds the person out of its group leaves the reading to the next.
        missedAwayDays =
            full && isWell && isSignedIn && opened != nil && open == opened && !store.awayUnsent && !Server.now.isAwayRead(on: name, of: person)
    }

    private func ended(_ engine: SyncEngine) {
        Server.now.roundEnded(on: name, well: engine.status.outcome == .idle)
        for g in Server.now.groups.indices { if let line = rows(of: g)?.sync?.lastRefusal { refusals[g, default: []].insert(line) } }
    }

    /// Starts a round and comes back once its next request of a kind is answered with the answer held back, or once the round ends without one.
    func sync(holding request: Server.Request) async {
        let server = Server.now
        let engine = engine
        let name = name
        server.holds[name] = request
        round = await untilHeld { [self] in
            await engine.syncLight()
            ended(engine)
        }
        server.holds[name] = nil
        if server.held[name] == nil { round = nil }
    }

    /// Leaves the group that is open: the server has taken it, and its answer is held back.
    func leaveHeld() async {
        editor = nil
        let account = account
        Server.now.holds[name] = .leaving
        leaving = await untilHeld { await account.leaveChurch() }
    }

    func hearOfLeaving() async {
        guard let leaving else { return }
        Server.now.held.removeValue(forKey: leavingAnswer)?.hear()
        await leaving.value
        self.leaving = nil
    }
    private var leavingAnswer: String { "\(name) leaving" }

    /// Starts work and comes back once an answer to this phone is held back, or once the work ends without one.
    private func untilHeld(_ work: @escaping @MainActor () async -> Void) async -> Task<Void, Never>? {
        let server = Server.now
        let name = name
        var task: Task<Void, Never>?
        await withCheckedContinuation { (stopped: CheckedContinuation<Void, Never>) in
            var waiting: CheckedContinuation<Void, Never>? = stopped
            func stop() {
                waiting?.resume()
                waiting = nil
            }
            server.onHold = { if $0 == name { stop() } }
            task = Task {
                await work()
                stop()
            }
        }
        server.onHold = nil
        return task
    }

    /// The held answer reaches the phone, and the round goes on.
    func hear() async { await end { $0.hear() } }

    /// The connection breaks with the answer still on its way.
    func hearNothing() async { await end { $0.lose() } }

    private func end(_ answer: (Server.Held) -> Void) async {
        guard let round else { return }
        Server.now.held.removeValue(forKey: name).map(answer)
        await round.value
        self.round = nil
        guard owesRound else { return }
        owesRound = false
        await sync(full: true)
    }

    /// The app is closed, by the person or by the system, and opened again (PraiseLineupApp and RootView). What was on its way is never heard.
    func reopen() async {
        drop()
        (store, account, engine) = Self.app(name, at: folder, signIn)
        (editor, leads, unanswered) = (nil, nil, nil)
        await account.restore()
        await sync(full: true)
    }

    /// Lets go of a held answer for good. Its round belongs to an app that is no longer there, so it stands still until the order is over.
    private func drop() {
        if let answer = Server.now.held.removeValue(forKey: name), let round { dropped.append((answer, round)) }
        if let answer = Server.now.held.removeValue(forKey: leavingAnswer), let leaving { dropped.append((answer, leaving)) }
        leaving = nil
        Server.now.roundEnded(on: name, well: false)
        (round, owesRound) = (nil, false)
    }

    /// Ends every round that still waits for an answer. The next order has a server of its own with the same people and sign-ins, where such a
    /// round would go on sending and count as a read.
    func close() async {
        precondition(Server.now.isOver, "a round of a closed app would go on in its order")
        drop()
        for (answer, round) in dropped {
            answer.lose()
            await round.value
        }
        dropped = []
    }

    /// Groups, then the other group (RootView syncs once it is open).
    func switchGroup() async {
        (editor, unanswered) = (nil, nil)
        await account.open(group: store.groups.first { !$0.isOpen }!.id)
        await sync(full: true)
    }

    func leave() async {
        editor = nil
        await account.leaveChurch()
        await sync(full: true)
    }

    func join(_ g: Int) async {
        editor = nil
        _ = await account.join(code: Server.now.groups[g].code)
        await sync(full: true)
    }

    func signOut(keepingSongs: Bool) async {
        editor = nil
        await account.signOut(keepingSongs ? .keepSongs : .erase)
        if round != nil { await hear() }
        await hearOfLeaving()
        unanswered = nil
    }

    func signIn(as person: String) async {
        await hearOfLeaving()
        self.person = person
        await account.signInForTest(id: person, name: person)
        await sync(full: true)
    }
}
