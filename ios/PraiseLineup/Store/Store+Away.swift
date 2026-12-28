import Domain
import Foundation

/// Away dates (PLS-327) in the store: this person's own list, one for every group, which goes to the server whole; and for a leader
/// the open group's members' lists, as the server last sent them, which the rota reads.
extension Store {
    /// This person's away ranges, soonest first.
    var myAway: [AwayRange] { contentState.myAwayRanges }

    /// Replaces this person's away ranges, leaving out those that have ended. For a signed-in person the list stays marked unsent until the
    /// server has it. That holds with no group open too, or the first full round once one opens would bring the server's older list back.
    func setMyAway(_ ranges: [AwayRange]) {
        let kept = Array(Set(ranges.filter { !$0.hasEnded() })).sorted()
        mutate { $0.myAway = MyAway(userID: $0.account?.user.id, ranges: kept, unsent: $0.account != nil ? true : nil) }
        if isSynced { onOutboxChange?() }
    }

    func addAway(_ range: AwayRange) { setMyAway(myAway + [range]) }
    func removeAway(_ range: AwayRange) { setMyAway(myAway.filter { $0 != range }) }

    /// Whether this person changed their list here and the server has not taken it yet.
    var awayUnsent: Bool { contentState.myAway.unsent == true && contentState.myAway.userID != nil && contentState.myAway.userID == myUserID }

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

    /// The server's copy of this person's list wins, unless a change made here is still waiting to be sent.
    func adoptMyAway(_ ranges: [AwayRange], for userID: UUID) {
        guard myUserID == userID, !awayUnsent, ranges.sorted() != myAway || state.myAway.userID != userID else { return }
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
