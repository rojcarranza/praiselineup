import Foundation
import Observation

/// Where the leader is in a running set: the song and the page (PRD 6.3, follow-the-leader page turns). `index` is the song's place in the
/// run's songs, kept beside `songID` because a song can stand twice in a lineup. `updatedAt` is the server's stamp on what it holds.
struct LivePosition: Codable, Equatable, Sendable {
    var songID: String
    var index: Int
    var page: Int
    var updatedAt: Date? = nil
}

/// What a leader's phone sends: the position without the server's own stamp.
private struct LiveBody: Encodable { var songID: String; var index: Int; var page: Int }

/// The server's one live position for a published date (`PUT`, `GET` and `DELETE churches/{id}/sundays/{id}/live`; backend task). A server
/// that has no such route answers 404 and the date simply has no leader to follow.
protocol LiveLink: Sendable {
    func send(_ position: LivePosition) async throws
    func read() async throws -> LivePosition?
    func end() async
}

struct ServerLiveLink: LiveLink {
    let api: APIClient
    let path: String

    func send(_ position: LivePosition) async throws {
        try await api.run(.put, path, body: LiveBody(songID: position.songID, index: position.index, page: position.page))
    }

    func read() async throws -> LivePosition? {
        do { return try await api.value(.get, path) } catch let error as APIError where error.isNotFound { return nil }
    }

    func end() async { try? await api.run(.delete, path) }
}

/// Follow-the-leader for one run of stage mode. A leader's phone sends each page turn to the server; a teammate's phone asks the server
/// every few seconds and moves its own stage mode to the leader's song and page. Nothing here is needed to play: with no network, no
/// route on the server or no leader, stage mode runs from the phone's own store exactly as before, and a failed call changes nothing.
/// A teammate who turns a page or song themselves steps out of following until they tap Rejoin.
@Observable
@MainActor
final class LeaderFollow {
    enum Role: Equatable { case leader, follower }

    let role: Role
    private let link: any LiveLink
    /// How long a follower waits between asks, and a leader between tries after the network failed.
    var interval: Duration
    /// A position older than this is last service's, not the leader's now.
    nonisolated static let freshFor: TimeInterval = 4 * 3600

    /// A teammate: still moving with the leader (false once they turned a page themselves). A leader: always true.
    private(set) var following = true
    /// A teammate has heard the leader on this run; a leader has had a position accepted. Until then nothing shows on stage.
    private(set) var live = false

    private var latest: LivePosition?
    private var sent: LivePosition?
    private var sending: Task<Void, Never>?
    private var lastApplied: LivePosition?
    private var seenMoves = 0

    init(role: Role, link: any LiveLink, interval: Duration = .seconds(2)) {
        self.role = role
        self.link = link
        self.interval = interval
    }

    /// The run's own place for a leader's position: the same place when that song is still there, else the nearest copy of the song,
    /// else nothing. Another phone fits its pages by its own text size and part, so a page past this phone's last stays on its last.
    nonisolated static func target(for position: LivePosition, songIDs: [String], now: Date = Date()) -> (index: Int, page: Int)? {
        if let stamp = position.updatedAt, now.timeIntervalSince(stamp) > freshFor { return nil }
        if songIDs.indices.contains(position.index), songIDs[position.index] == position.songID {
            return (position.index, max(position.page, 0))
        }
        let copies = songIDs.indices.filter { songIDs[$0] == position.songID }
        guard let nearest = copies.min(by: { (abs($0 - position.index), $0) < (abs($1 - position.index), $1) }) else { return nil }
        return (nearest, max(position.page, 0))
    }

    // MARK: Leader

    /// The leader turned a page or song. Only the newest position is kept for sending, one send at a time, so a quick run of turns goes as
    /// one call; an offline phone tries again until the network is back, and a server that refuses the position drops it.
    func leaderMoved(_ position: LivePosition) {
        guard role == .leader, position != latest else { return }
        latest = position
        guard sending == nil else { return }
        sending = Task { [weak self] in
            while let self, !Task.isCancelled, let next = self.latest, next != self.sent {
                do {
                    try await self.link.send(next)
                    self.live = true
                    self.sent = next
                } catch let error as APIError where error.isOffline {
                    try? await Task.sleep(for: self.interval)
                } catch {
                    self.sent = next
                }
            }
            self?.sending = nil
        }
    }

    /// Waits until everything the leader turned to so far has been sent or given up on.
    func settled() async { await sending?.value }

    // MARK: Teammate

    /// Asks the server until cancelled and moves `session` to the leader's place. A turn the person made themselves ends the following;
    /// a leader who ended the set, or a position from last service, takes the leader's sign off the stage.
    func poll(_ session: StageSession, songIDs: @escaping @MainActor () -> [String]) async {
        guard role == .follower else { return }
        while !Task.isCancelled {
            await pollOnce(session, songIDs: songIDs())
            try? await Task.sleep(for: interval)
        }
    }

    func pollOnce(_ session: StageSession, songIDs: [String], now: Date = Date()) async {
        guard role == .follower else { return }
        if following, session.moves != seenMoves { stepOut(session) }
        let read: LivePosition?
        do { read = try await link.read() } catch { return }
        guard let position = read, let target = Self.target(for: position, songIDs: songIDs, now: now) else { live = false; return }
        live = true
        guard following else { return }
        if session.moves != seenMoves { stepOut(session); return }
        guard position != lastApplied else { return }
        lastApplied = position
        let sameSong = songIDs.indices.contains(session.index) && songIDs[session.index] == position.songID
        session.jump(index: target.index, page: target.page, sameSong: sameSong)
    }

    /// The person turned a page or song themselves: the leader no longer moves them until they rejoin.
    private func stepOut(_ session: StageSession) {
        seenMoves = session.moves
        following = false
    }

    /// Back to the leader's place at the next ask.
    func rejoin(_ session: StageSession) {
        seenMoves = session.moves
        lastApplied = nil
        following = true
    }

    // MARK: End

    /// The run ended. A leader tells the server the set is over, after any send already on its way, so nobody opens the next service on
    /// its last position.
    func stop() {
        let pending = sending
        pending?.cancel()
        sending = nil
        guard role == .leader else { return }
        let link = link
        Task {
            await pending?.value
            await link.end()
        }
    }
}
