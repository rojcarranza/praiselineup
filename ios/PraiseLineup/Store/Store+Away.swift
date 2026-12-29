import Domain
import Foundation

/// Away dates (PLS-327) in the store: this person's own list, one for every group, which goes to the server whole; and for a leader
/// the open group's members' lists, as the server last sent them, which the rota reads.
extension Store {
    /// This person's away ranges, soonest first.
    var myAway: [AwayRange] { contentState.myAwayRanges }

    /// Replaces this person's away ranges, leaving out those that have ended. For a signed-in person the list stays marked unsent until the
    /// server has it. That holds with no group open too, or the first full round once one opens would bring the server's older list back.
    /// Before the server's list was ever read here, the ranges are only what was added on this phone, and wait for that read instead.
    /// Once the server has ended the sign-in the kept list is hidden and still that person's: a change then would start from an empty
    /// list, file it under nobody and take the kept one's place, unsent days included, so nothing changes until they sign in again.
    func setMyAway(_ ranges: [AwayRange]) {
        if case .ended = state.session { return }
        let kept = Array(Set(ranges.filter { !$0.hasEnded() })).sorted()
        let unread = awayNeverRead
        mutate { $0.myAway = MyAway(userID: $0.account?.user.id, ranges: kept, unsent: $0.account != nil && !unread ? true : nil, unread: unread ? true : nil) }
        if isSynced { onOutboxChange?() }
    }

    func addAway(_ range: AwayRange) { setMyAway(myAway + [range]) }
    func removeAway(_ range: AwayRange) { setMyAway(myAway.filter { $0 != range }) }

    /// Whether this person changed their list here and the server has not taken it yet.
    var awayUnsent: Bool { contentState.myAway.unsent == true && contentState.myAway.userID != nil && contentState.myAway.userID == myUserID }

    /// Whether a person is signed in whose list this phone has not read from the server.
    private var awayNeverRead: Bool {
        guard let me = state.account?.user.id else { return false }
        return state.myAway.userID != me || state.myAway.unread == true
    }

    /// What Settings and the sign-out question count as not sent: `waitingChangeCount`, and the away days that wait for the list to be read.
    var changesToSend: Int { waitingChangeCount + (contentState.myAway.unread == true && !myAway.isEmpty ? 1 : 0) }

    /// The server took `sent` and keeps `kept`. A change made while it was on its way stays unsent, to go next.
    func awaySent(_ sent: [AwayRange], kept: [AwayRange]) {
        guard state.myAway.ranges == sent else { return }
        mutate {
            $0.myAway.ranges = kept.sorted()
            $0.myAway.unsent = nil
        }
    }

    /// The server refused the list: it is not what leaders see, so the server's copy comes next, and Settings' sync line says why.
    func awayRefused(because message: String) {
        mutate {
            $0.myAway.unsent = nil
            $0.sync?.lastRefusal = message
        }
    }

    /// The server's copy of this person's list wins, unless a change made here is still waiting to be sent. Days added here before the
    /// list was ever read join it, and the joined list goes to the server next.
    func adoptMyAway(_ ranges: [AwayRange], for userID: UUID) {
        guard myUserID == userID, !awayUnsent else { return }
        let added = awayNeverRead ? myAway.filter { !$0.hasEnded() && !ranges.contains($0) } : []
        guard added.isEmpty else {
            // In one step, so a phone that stops here has either the days that wait or the joined list to send.
            mutate { $0.myAway = MyAway(userID: userID, ranges: (ranges.filter { !$0.hasEnded() } + added).sorted(), unsent: true) }
            onOutboxChange?()
            return
        }
        guard awayNeverRead || ranges.sorted() != myAway else { return }
        mutate { $0.myAway = MyAway(userID: userID, ranges: ranges.sorted()) }
    }

    /// For a leader: the open group's members' ranges, as the server just sent them.
    func applyGroupAway(_ dtos: [MemberAwayDTO]) { mutate { $0.applyGroupAway(dtos) } }

    /// Someone who is no longer a leader of the open group keeps no one else's ranges.
    func clearGroupAway() { if state.sync?.away.isEmpty == false { mutate { $0.sync?.away = [:] } } }

    /// A person's ranges: this person's own list, else what the server told this leader. A member knows only their own.
    func awayRanges(of person: PersonKey) -> [AwayRange] { contentState.awayRanges(of: person, me: me.key, sample: launchOptions.sampleAway) }

    /// Whether the person marked the day of `date` away.
    func isAway(_ person: PersonKey, on date: Date) -> Bool { awayRanges(of: person).contains { $0.contains(date) } }

    /// Everyone the leader can put on the date who marked its day away, in the order the rota lists them.
    func awayPeople(on date: Date) -> [Member] { assignablePeople.filter { isAway($0.key, on: date) } }
}

extension SavedState {
    /// The list kept here, when it is the signed-in person's (or, before there is an account, this phone's).
    var myAwayRanges: [AwayRange] { myAway.userID == account?.user.id ? myAway.ranges : [] }

    func awayRanges(of person: PersonKey, me: PersonKey, sample: [String: [AwayRange]] = [:]) -> [AwayRange] {
        if person == me { return myAwayRanges }
        switch person {
        case .account(let id): return sync?.away[id.uuidString] ?? []
        case .name(let name): return isSynced ? [] : sample[name] ?? []
        }
    }

    mutating func applyGroupAway(_ dtos: [MemberAwayDTO]) {
        var all: [String: [AwayRange]] = [:]
        for d in dtos { all[d.userID.uuidString, default: []].append(AwayRange(startsOn: d.startsOn, endsOn: d.endsOn)) }
        sync?.away = all
    }
}
