import Foundation
import Observation

/// Where the leader is in a running set: the song and the page (PRD 6.3, follow-the-leader page turns). `index` is the song's place in the
/// run's songs, kept beside `songID` because a song can stand twice in a lineup. `updatedAt` is the server's stamp on what it holds.
struct LivePosition: Codable, Equatable, Sendable {
    var songID: String
    var index: Int
    var page: Int
    var updatedAt: Date? = nil
    /// The server's word that this sign-in sent the position it holds; nil from a server that does not keep who leads.
    var mine: Bool? = nil

    /// The song and page alone: the server stamps `updatedAt` on what a phone sent, so a phone knows its own position by place.
    var place: LivePosition { LivePosition(songID: songID, index: index, page: page) }
}

/// How a send asks for the lead. The server refuses a `turn` while another leader holds it, and a `tap` on Lead the team made before that
/// leader took it, so `age` is the seconds since the tap: the phone's clock and the server's need not agree.
enum LiveLead: Equatable, Sendable {
    case turn
    case tap(age: Double)
}

/// What a leader's phone sends: the position without the server's own stamp.
private struct LiveBody: Encodable {
    var songID: String
    var index: Int
    var page: Int
    var lead: String
    var tapAge: Double?
    var run: String?

    init(_ position: LivePosition, lead: LiveLead, run: LiveRun) {
        self.run = run.name
        songID = position.songID
        index = position.index
        page = position.page
        switch lead {
        case .turn: self.lead = "turn"
        case .tap(let age): (self.lead, tapAge) = ("tap", age)
        }
    }
}

/// The server's one live position for a published date (`PUT` and `GET churches/{id}/sundays/{id}/live`; the end is `DELETE`, sent from the outbox as `OutboxOp.liveEnd`; backend task). A server
/// that has no such route answers 404 and the date simply has no leader to follow.
protocol LiveLink: Sendable {
    /// Throws an `APIError` with `leadHeldStatus` when another leader holds the lead.
    func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws
    func read() async throws -> LivePosition?
}

struct ServerLiveLink: LiveLink {
    let api: APIClient
    let path: String
    static let leadHeldStatus = 412

    func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws {
        try await api.run(.put, path, body: LiveBody(position, lead: lead, run: run))
    }

    func read() async throws -> LivePosition? {
        do { return try await api.value(.get, path) } catch let error as APIError where error.isNotFound { return nil }
    }
}

/// Follow-the-leader for one run of stage mode. A leader's phone sends each page turn to the server; a teammate's phone asks the server
/// every few seconds and moves its own stage mode to the leader's song and page. Nothing here is needed to play: with no network, no
/// route on the server or no leader, stage mode runs from the phone's own store exactly as before, and a failed call changes nothing.
/// `FollowState` holds who leads and who follows and decides every move (PLS-492 change 25); this class only asks the server, sends and
/// runs the effects it answers with. The first leader in leads: a later leader follows and can tap Lead the team. A teammate who turns a
/// page inside the leader's song keeps following; another song steps them out until they tap Rejoin.
@Observable
@MainActor
final class LeaderFollow {
    typealias Role = FollowState.Role

    private(set) var state: FollowState
    private let run: LiveRun
    private let link: any LiveLink
    /// Queues the end of the set as a change like any other, so it survives no network and a relaunch.
    private let queueEnd: @MainActor (LiveRun) -> Void
    /// How long a follower waits between asks, and a leader between tries after the network failed.
    var interval: Duration
    /// A position older than this is last service's, not the leader's now.
    nonisolated static let freshFor: TimeInterval = 4 * 3600

    private var latest: LivePosition?
    private var sending: Task<Void, Never>?
    private var sendingAtEnd: Task<Void, Never>?
    /// Counts accepted sends, so an ask that started before one does not read this phone's own older position as another leader's.
    private var sendsAccepted = 0
    /// Counts refused sends, so an ask that started before one does not move this phone back to what the server held then.
    private var sendsRefused = 0
    /// When this leader tapped Lead the team, until the server has accepted it.
    private var tappedAt: ContinuousClock.Instant?
    private let now: @MainActor () -> ContinuousClock.Instant

    var role: Role { state.role }
    /// A leader to follow, or turns that reach the team: what the top bar's pill says. Nothing shows until the server has answered.
    var live: Bool { state.isLive }
    /// A teammate still moving with the leader.
    var following: Bool { state.phase == .following }
    /// Turns that reach the team now (not merely a leader who has not been heard by the server yet).
    var isLeadingLive: Bool { state.phase == .leading }
    var canTakeLead: Bool { state.canTakeLead }
    var isSteppedOut: Bool { state.phase == .steppedOut }

    /// `cancelEnd` takes back the end this phone queued on the same date, and says whose end it was: a leader who reopens stage mode before
    /// it was sent is the same leader, so followers keep their place, and this run goes on as that one, whose position the server holds.
    init(
        role: Role, link: any LiveLink, interval: Duration = .seconds(2), queueEnd: @escaping @MainActor (LiveRun) -> Void = { _ in },
        cancelEnd: @MainActor () -> LiveRun? = { nil }, now: @escaping @MainActor () -> ContinuousClock.Instant = { .now }
    ) {
        self.now = now
        state = FollowState(role: role)
        self.link = link
        self.interval = interval
        self.queueEnd = queueEnd
        let resumed = role == .leader ? cancelEnd() : nil
        run = resumed ?? .new()
        if resumed != nil { apply(.resumed) }
    }

    /// The run's own place for a leader's position: the same place when that song is still there, else the nearest copy of the song,
    /// else nothing. Another phone fits its pages by its own text size and part, so a page past this phone's last stays on its last.
    nonisolated static func target(for position: LivePosition, songIDs: [String], now: Date = Date()) -> (index: Int, page: Int)? {
        if isStale(position, now: now) { return nil }
        if songIDs.indices.contains(position.index), songIDs[position.index] == position.songID {
            return (position.index, max(position.page, 0))
        }
        let copies = songIDs.indices.filter { songIDs[$0] == position.songID }
        guard let nearest = copies.min(by: { (abs($0 - position.index), $0) < (abs($1 - position.index), $1) }) else { return nil }
        return (nearest, max(position.page, 0))
    }

    private nonisolated static func isStale(_ position: LivePosition, now: Date) -> Bool {
        position.updatedAt.map { now.timeIntervalSince($0) > freshFor } ?? false
    }

    /// The one place a move is made: the event goes through the machine and the effects it answers with run here.
    private func apply(_ event: FollowState.Event, session: StageSession? = nil, songIDs: [String] = []) {
        let effects = state.handle(event)
        if !state.isLeading { tappedAt = nil }
        for effect in effects {
            switch effect {
            case .send(let position):
                latest = position
                pump()
            case .jump(let index, let page):
                guard let session else { continue }
                let sameSong = songIDs.indices.contains(session.index) && songIDs.indices.contains(index) && songIDs[session.index] == songIDs[index]
                session.jump(index: index, page: page, sameSong: sameSong)
            case .queueEnd:
                let wait = sendingAtEnd
                Task {
                    await wait?.value
                    queueEnd(run)
                }
            }
        }
    }

    // MARK: Sending

    /// The person turned a page or song themselves, to this place. A leader who leads sends it; a teammate who moved to another song than
    /// the leader's steps out.
    func turned(_ position: LivePosition) { apply(.turned(position)) }

    /// A leader taps Lead the team: this phone's place goes to everyone.
    func takeLead(session: StageSession, songIDs: [String]) {
        guard state.canTakeLead, let here = Self.here(session, songIDs) else { return }
        tappedAt = now()
        apply(.takeLead(here: here))
    }

    /// Back to the leader's place at the next ask.
    func rejoin() { apply(.rejoin) }

    /// Only the newest position is kept for sending, one send at a time, so a quick run of turns goes as one call; an offline phone tries
    /// again until the network is back, and a server that refuses the position drops it. A refusal because another leader holds the lead also
    /// makes this phone follow them.
    private func pump() {
        guard sending == nil else { return }
        sending = Task { [weak self] in
            var sent: LivePosition?
            while let self, !Task.isCancelled, let next = self.latest, next != sent {
                let lead = self.tappedAt.map { LiveLead.tap(age: (self.now() - $0) / .seconds(1)) } ?? .turn
                do {
                    try await self.link.send(next, lead: lead, run: self.run)
                    sent = next
                    self.tappedAt = nil
                    self.sendsAccepted += 1
                    self.apply(.sendAccepted(next))
                } catch let error as APIError where error.isOffline {
                    self.apply(.sendFailed)
                    try? await Task.sleep(for: self.interval)
                } catch let error as APIError where error.status == ServerLiveLink.leadHeldStatus {
                    self.latest = nil
                    self.sendsRefused += 1
                    self.apply(.takenOver)
                } catch {
                    sent = next
                    self.apply(.sendFailed)
                }
            }
            self?.sending = nil
        }
    }

    /// Waits until everything the leader turned to so far has been sent or given up on.
    func settled() async { await sending?.value }

    // MARK: Asking

    /// Asks the server until cancelled and moves `session` to the leader's place, while this phone is not leading.
    func poll(_ session: StageSession, songIDs: @escaping @MainActor () -> [String]) async {
        while !Task.isCancelled {
            await pollOnce(session, songIDs: songIDs())
            try? await Task.sleep(for: interval)
        }
    }

    func pollOnce(_ session: StageSession, songIDs: [String], now: Date = Date()) async {
        guard state.asks else { return }
        let accepted = sendsAccepted
        let refused = sendsRefused
        let read: LivePosition?
        do { read = try await link.read() } catch {
            apply(.readFailed, session: session, songIDs: songIDs)
            return
        }
        // A leader who leads reads only when no send was on its way or landed meanwhile: such an answer can hold their own older place.
        if state.isLeading, sending != nil || accepted != sendsAccepted { return }
        if refused != sendsRefused { return }
        // The person's place now, after the wait: turns made while the ask was on its way count.
        let here = Self.here(session, songIDs)
        if let position = read, let target = Self.target(for: position, songIDs: songIDs, now: now) {
            apply(.read(.leader(position, index: target.index, page: target.page)), session: session, songIDs: songIDs)
        } else if state.isLeading, let position = read, position.mine == false, !Self.isStale(position, now: now) {
            // Another leader is on a song this phone does not have: nothing to move to, but the lead is theirs.
            apply(.takenOver)
        } else {
            apply(.read(.nobody(here: here)), session: session, songIDs: songIDs)
        }
    }

    private static func here(_ session: StageSession, _ songIDs: [String]) -> LivePosition? {
        guard songIDs.indices.contains(session.index) else { return nil }
        return LivePosition(songID: songIDs[session.index], index: session.index, page: session.page)
    }

    // MARK: End

    /// The run ended. A leader who leads queues the set's end, after any send already on its way, so nobody opens the next service on its
    /// last position; the queue sends it when the network allows, and a new run on the date takes it back.
    func stop() {
        let pending = sending
        pending?.cancel()
        sending = nil
        sendingAtEnd = pending
        apply(.runEnded)
    }
}
