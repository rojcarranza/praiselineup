import Foundation

/// Who leads and who follows in one run of stage mode (PRD 6.3, PLS-492 change 25). One value holds the state and `handle(_:)` makes every
/// move; it does no network and keeps no clock, so every rule is a unit test. `LeaderFollow` owns the value and runs the effects.
///
/// - A teammate starts `listening`, and a leader too: the first answer says whether somebody already leads.
/// - The first leader in leads. A later leader follows, with a Lead the team button.
/// - A leader whom the server says another leader holds the lead over follows them.
/// - A follower who turns a page inside the leader's song keeps following; moving to another song steps out until Rejoin.
struct FollowState: Equatable {
    enum Role: Equatable { case leader, follower }

    enum Phase: Equatable {
        /// No answer from the server yet on this run.
        case listening
        /// Moving with the leader.
        case following
        /// Turned to another song than the leader's: stays where they put it until Rejoin.
        case steppedOut
        /// The server holds no fresh position: nobody leads.
        case leaderGone
        /// A leader whose last send reached the server: the team follows these turns.
        case leading
        /// A leader whose turns are not known to reach the server yet: just started, offline, or refused. Turns are still sent.
        case leadingOffline
        /// The run is over; nothing moves any more.
        case ending
    }

    /// What the server answered an ask with, as the phone read it.
    enum Reading: Equatable {
        /// A fresh position and the place it has in this run.
        case leader(LivePosition, index: Int, page: Int)
        /// No position, a stale one, or one for a song this run does not have. `here` is where this phone is now.
        case nobody(here: LivePosition?)
    }

    enum Event: Equatable {
        /// A leader's run opened and its own end was still waiting to be sent: the same leader carries on, so nothing is sent.
        case resumed
        case read(Reading)
        /// The ask failed (no network, no route, a bad answer).
        case readFailed
        /// The person turned a page or song themselves, to this place.
        case turned(LivePosition)
        /// A leader taps Lead the team.
        case takeLead(here: LivePosition)
        case rejoin
        /// A send reached the server: this is the position it holds now.
        case sendAccepted(LivePosition)
        /// A send did not reach the server: offline, or refused.
        case sendFailed
        /// The server says another leader holds the lead, by refusing a send or in an answer with no song to move to.
        case takenOver
        case runEnded
    }

    enum Effect: Equatable {
        /// Send this position to the server (the newest only; one send at a time).
        case send(LivePosition)
        /// Move this phone's stage mode to the leader's place.
        case jump(index: Int, page: Int)
        /// Queue the end of the set, so it survives offline and a relaunch.
        case queueEnd
    }

    let role: Role
    private(set) var phase: Phase = .listening
    /// The last leader position this phone moved to (a teammate), so the same position is not applied twice.
    private(set) var applied: LivePosition?
    /// The last position a send put on the server, with the server's stamp once read back. On a server that does not say whose position it
    /// holds, a leader who leads and then reads another place, or the same place with another stamp, knows another leader took over.
    private(set) var sent: LivePosition?

    init(role: Role) { self.role = role }

    /// The pill and the Rejoin button show only while the server has answered with a leader to follow or a send has reached it.
    var isLive: Bool { phase == .following || phase == .steppedOut || phase == .leading }
    var isLeading: Bool { phase == .leading || phase == .leadingOffline }
    /// Asks the server on a timer, a leader who leads too: the only way to learn that another leader took over.
    var asks: Bool { phase != .ending }
    var canTakeLead: Bool { role == .leader && (phase == .following || phase == .steppedOut || phase == .leaderGone) }

    mutating func handle(_ event: Event) -> [Effect] {
        if phase == .ending { return [] }
        switch event {
        case .takenOver:
            guard isLeading else { return [] }
            phase = .following
            applied = nil
            sent = nil
            return []
        case .runEnded:
            let leading = isLeading
            phase = .ending
            return leading ? [.queueEnd] : []
        case .resumed:
            guard role == .leader, phase == .listening else { return [] }
            phase = .leadingOffline
            return []
        case .read(let reading):
            guard asks else { return [] }
            return read(reading)
        case .readFailed:
            // A teammate keeps what they had: a short drop of the network must not flicker the pill. A leader whose ask failed leads from their next turn, without sending where they opened.
            // It sends nothing on opening: a leader may already lead, and the next real turn is sent.
            guard phase == .listening, role == .leader else { return [] }
            return lead(nil)
        case .turned(let position):
            return turned(position)
        case .takeLead(let here):
            guard canTakeLead else { return [] }
            return lead(here)
        case .rejoin:
            guard phase == .steppedOut else { return [] }
            phase = .following
            applied = nil
            return []
        case .sendAccepted(let position):
            sent = position
            if phase == .leadingOffline { phase = .leading }
            return []
        case .sendFailed:
            if phase == .leading { phase = .leadingOffline }
            return []
        }
    }

    private mutating func read(_ reading: Reading) -> [Effect] {
        switch reading {
        case .leader(let position, let index, let page):
            switch phase {
            case .steppedOut:
                return []
            case .leadingOffline where position.mine != false:
                return []
            case .leading where position.mine == true:
                sent = position
                return []
            case .leading
            where position.mine == nil && position.place == sent?.place && (sent?.updatedAt == nil || sent?.updatedAt == position.updatedAt):
                sent = position
                return []
            case .following where position.place == applied?.place:
                return []
            default:
                phase = .following
                applied = position
                return [.jump(index: index, page: page)]
            }
        case .nobody(let here):
            // A leader who leads keeps leading: the server lost their position (or never had it), and their next turn puts it back.
            if isLeading { return [] }
            if phase == .listening, role == .leader { return lead(here) }
            phase = .leaderGone
            applied = nil
            return []
        }
    }

    private mutating func turned(_ position: LivePosition) -> [Effect] {
        switch phase {
        case .leading, .leadingOffline:
            return [.send(position)]
        case .following:
            // A page inside the leader's song keeps following; another song steps out.
            if let applied, applied.songID != position.songID { phase = .steppedOut }
            return []
        case .leaderGone where role == .leader:
            return lead(position)
        default:
            return []
        }
    }

    private mutating func lead(_ here: LivePosition?) -> [Effect] {
        phase = .leadingOffline
        applied = nil
        sent = nil
        return here.map { [.send($0)] } ?? []
    }
}
