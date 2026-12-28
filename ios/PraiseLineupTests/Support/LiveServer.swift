import Foundation

@testable import PraiseLineup

/// The backend's live route for one date, as its `openapi.yaml` describes it: one position, the sign-in that leads and when it took the
/// lead. A turn is refused while another sign-in leads, and so is a tap made before that one took the lead. Each `Phone` is one sign-in's
/// own way to it, with its own network.
final class LiveServer: @unchecked Sendable {
    private let lock = NSLock()
    private var held: LivePosition?
    private var leader: Int?
    private var takenAt = Date.distantPast
    private var phones = 0

    func phone() -> Phone {
        lock.withLock {
            phones += 1
            return Phone(self, id: phones)
        }
    }

    var position: LivePosition? { lock.withLock { held } }

    fileprivate func put(_ position: LivePosition, lead: LiveLead, by sender: Int) throws {
        try lock.withLock {
            let tapped: Date? = if case .tap(let age) = lead { Date().addingTimeInterval(-age) } else { nil }
            if let leader, leader != sender, tapped.map({ takenAt > $0 }) ?? true {
                throw APIError(status: ServerLiveLink.leadHeldStatus, message: "Another leader leads")
            }
            if let tapped { takenAt = tapped } else if leader != sender { takenAt = Date() }
            leader = sender
            held = stamped(position)
        }
    }

    fileprivate func read(by reader: Int) -> LivePosition? {
        lock.withLock {
            var answer = held
            answer?.mine = leader.map { $0 == reader }
            return answer
        }
    }

    /// Puts a position on the server with no request, from a leader who took the lead before anything the test does: `by` is that leader,
    /// 0 one no test drives.
    fileprivate func place(_ position: LivePosition?, by sender: Int) {
        lock.withLock {
            held = position.map(stamped)
            leader = position == nil ? nil : sender
            takenAt = .distantPast
        }
    }

    private func stamped(_ position: LivePosition) -> LivePosition {
        var kept = position.place
        kept.updatedAt = position.updatedAt ?? Date()
        return kept
    }

    final class Phone: LiveLink, @unchecked Sendable {
        private let server: LiveServer
        private let id: Int
        private let lock = NSLock()
        private var down = false
        private var wait: TimeInterval = 0
        private var accepted: [LiveLead] = []

        fileprivate init(_ server: LiveServer, id: Int) {
            self.server = server
            self.id = id
        }

        var offline: Bool {
            get { lock.withLock { down } }
            set { lock.withLock { down = newValue } }
        }
        /// How long a send takes on the way to the server; one already sent still lands after the phone gave up on it.
        var sendTime: TimeInterval {
            get { lock.withLock { wait } }
            set { lock.withLock { wait = newValue } }
        }
        /// The server's position; setting it is another leader's write.
        var position: LivePosition? {
            get { server.position }
            set { server.place(newValue, by: 0) }
        }
        /// The server holds what this phone sent before.
        func holdsOwn(_ position: LivePosition) { server.place(position, by: id) }

        /// How each accepted send asked for the lead.
        var leads: [LiveLead] { lock.withLock { accepted } }
        var sends: Int { leads.count }

        func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws {
            let delay = sendTime
            if delay > 0 { await withCheckedContinuation { done in DispatchQueue.global().asyncAfter(deadline: .now() + delay) { done.resume() } } }
            if offline { throw APIError(status: nil, message: "offline") }
            try server.put(position, lead: lead, by: id)
            lock.withLock { accepted.append(lead) }
        }

        func read() async throws -> LivePosition? {
            if offline { throw APIError(status: nil, message: "offline") }
            return server.read(by: id)
        }
    }
}
