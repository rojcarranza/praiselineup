import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is a step of the order.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// The app cannot do the step the order asks for.
struct Stuck: Error { var why: String }

/// The app's own link to the live route, with each request stopped on its way until the order moves it. As a real request does, a send that
/// the phone gives up on ends for the phone at once and may still reach the server.
@MainActor
final class Road: LiveLink {
    private let server: ServerLiveLink
    private(set) var put: (position: LivePosition, lead: LiveLead, run: LiveRun)?
    private var putAnswer: Result<Void, any Error>?
    private var putWaits: CheckedContinuation<Void, any Error>?
    private var askAnswer: Result<LivePosition?, any Error>?
    private var askWaits: CheckedContinuation<LivePosition?, any Error>?

    init(_ server: ServerLiveLink) { self.server = server }

    static let offline = APIError(status: nil, message: "offline")

    func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws {
        put = (position, lead, run)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { putWaits = $0 }
        } onCancel: {
            Task { @MainActor in self.endPut(.failure(Self.offline)) }
        }
    }

    func read() async throws -> LivePosition? {
        try await withCheckedThrowingContinuation { askWaits = $0 }
    }

    var asks: Bool { askWaits != nil }

    func reachServer() async throws {
        guard let put, putAnswer == nil else { throw Stuck(why: "no send is on its way") }
        do {
            try await server.send(put.position, lead: put.lead, run: put.run)
            putAnswer = .success(())
        } catch { putAnswer = .failure(error) }
    }
    /// The server's answer reaches the phone; `refused` is what the order says it is.
    func hearPut(refused: Bool) throws {
        guard let answer = putAnswer else { throw Stuck(why: "the send has no answer") }
        if case .failure = answer, !refused { throw Stuck(why: "the server refused the send") }
        if case .success = answer, refused { throw Stuck(why: "the server took the send") }
        (put, putAnswer) = (nil, nil)
        endPut(answer)
    }
    func losePut() {
        (put, putAnswer) = (nil, nil)
        endPut(.failure(Self.offline))
    }
    private func endPut(_ answer: Result<Void, any Error>) {
        putWaits?.resume(with: answer)
        putWaits = nil
    }

    func askReachesServer() async {
        do { askAnswer = .success(try await server.read()) } catch { askAnswer = .failure(error) }
    }
    func hearAsk() { endAsk(askAnswer!) }
    func loseAsk() { endAsk(.failure(Self.offline)) }
    private func endAsk(_ answer: Result<LivePosition?, any Error>) {
        askWaits?.resume(with: answer)
        (askWaits, askAnswer) = (nil, nil)
    }
}

/// One leader's phone: the app's own store, sign-in, sync, stage run and leader follow. What `RootView` and `StageView` do between them is repeated
/// here, since a screen cannot be built for the Mac: they join the run to the leader and pass on the person's own turns.
@MainActor
final class LeaderPhone {
    private let store: Store, account: AccountModel, engine: SyncEngine
    private let run = StageRun()
    private var road: Road
    private var follow: LeaderFollow?
    private var asking: Task<Void, Never>?
    private var ending: Task<Void, Never>?

    init(_ name: String, in folder: URL) async {
        store = Store(directory: folder.appendingPathComponent(name))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LiveChurchLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://live.invalid")!, session: URLSession(configuration: config))
        await account.signInForTest(id: name, name: name)
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        road = Road(ServerLiveLink(api: account.api, path: LiveChurch.live))
        await engine.syncNow()
    }

    private var endWaits: Bool {
        store.outbox.waiting.contains { if case .liveEnd(LiveChurch.date, _) = $0 { true } else { false } }
    }

    /// What the person sees: the follow phase and the page.
    var shows: String { run.isPlaying ? "\(follow!.state.phase) \(run.session.page + 1)" : "closed" }
    var ends: String { endWaits ? "waits" : "none" }

    func take(_ step: String, name: String) async throws {
        switch step {
        case "Open":
            guard run.start(dateID: LiveChurch.date, songIDs: store.stageSongs(on: LiveChurch.date).map(\.id)) == .none, store.teamSees(date: LiveChurch.date),
                store.account?.church?.role.isLeader == true
            else { throw Stuck(why: "stage mode did not open for a leader") }
            road = Road(ServerLiveLink(api: account.api, path: LiveChurch.live))
            follow = LeaderFollow(
                role: .leader, link: road, interval: .milliseconds(1), queueEnd: { [store] in store.enqueue(.liveEnd(LiveChurch.date, run: $0.name)) },
                cancelEnd: { [store] in store.takeBackLiveEnd(on: LiveChurch.date) },
                now: { [start = ContinuousClock.now] in start + .seconds(LiveChurch.now.clock) })
            run.joinLeader(follow)
            run.session.pageCount = 2
        case "Turn":
            let session = run.session
            if session.page == 0 { session.advance() } else { session.back() }
            follow!.turned(LivePosition(songID: run.play!.songIDs[session.index], index: session.index, page: session.page))
        case "TakeLead":
            guard follow!.canTakeLead else { throw Stuck(why: "Lead the team does not show") }
            LiveChurch.now.clock += 1
            follow!.takeLead(session: run.session, songIDs: run.play!.songIDs)
        case "Leave":
            let leads = follow!.state.isLeading
            run.exit()
            asking?.cancel()
            if road.asks { road.loseAsk() }
            await asking?.value
            if leads { try await until("the end is queued") { endWaits } }
        case "Put": try await until("the phone sends") { road.put != nil }
        case "ServerPut": try await road.reachServer()
        case "HearPut": try road.hearPut(refused: false)
        case "HearRefused": try road.hearPut(refused: true)
        case "LosePut": road.losePut()
        case "Ask":
            let (follow, run) = (follow!, run)
            asking = Task { await follow.pollOnce(run.session, songIDs: run.play?.songIDs ?? []) }
            try await until("the phone asks") { road.asks }
            await road.askReachesServer()
        case "HearAsk", "LoseAsk":
            if step == "HearAsk" { road.hearAsk() } else { road.loseAsk() }
            await asking?.value
        case "SendEnd":
            ending = Task { [engine] in await engine.syncLight() }
            try await until("the end leaves") { LiveChurch.now.heldEnds[name] != nil }
        case "ServerEnds":
            LiveChurch.now.heldEnds.removeValue(forKey: name)!()
            await ending?.value
        default: throw Stuck(why: "no step is named \(step)")
        }
        try await sendingRests()
    }

    /// What the step woke in the app's sending loop is over once the loop has ended or its next send is on its way. The spec's Put is that send, so an
    /// order may put nothing that changes it (a turn, or a move of the clock after a tap) between a lost send and the next Put.
    private func sendingRests() async throws {
        guard let follow else { return }
        var ended = false
        let loop = Task {
            await follow.settled()
            ended = true
        }
        try await until("the sending loop rests") { ended || road.put != nil }
        loop.cancel()
    }

    private func until(_ what: String, _ holds: () -> Bool) async throws {
        for _ in 0..<5_000 {
            if holds() { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw Stuck(why: "never: \(what)")
    }
}
