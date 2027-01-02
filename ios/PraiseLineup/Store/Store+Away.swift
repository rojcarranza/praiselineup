import Domain
import Foundation

/// Away dates (PLS-327) in the store: this person's own list, one for every group, which goes to the server whole, joined with what their
/// other phones saved meanwhile; and for a leader the open group's members' lists, as the server last sent them, which the rota reads.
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
        let shown = myAway
        mutate {
            // A list kept for somebody else says nothing of this person's change.
            if $0.myAway.userID != $0.account?.user.id { $0.unsent.handle(.awayDropped) }
            $0.myAway = MyAway(userID: $0.account?.user.id, ranges: kept, unread: unread ? true : nil)
            if $0.account != nil { $0.unsent.handle(.awayChanged(from: shown, to: kept, heard: unread ? [] : shown)) }
        }
        if isSynced { onOutboxChange?() }
    }

    func addAway(_ range: AwayRange) { setMyAway(myAway + [range]) }
    func removeAway(_ range: AwayRange) { setMyAway(myAway.filter { $0 != range }) }

    /// Whether this person changed their list here and the server has not taken it yet.
    var awayUnsent: Bool {
        let state = contentState
        return state.unsent.awayDays != nil && state.myAway.unread != true && state.myAway.userID != nil && state.myAway.userID == myUserID
    }

    /// Whether a person is signed in whose list this phone has not read from the server.
    private var awayNeverRead: Bool {
        guard let me = state.account?.user.id else { return false }
        return state.myAway.userID != me || state.myAway.unread == true
    }

    /// What Settings and the sign-out question count as not sent: `waitingChangeCount`, and the away days that wait for the list to be read.
    var changesToSend: Int { waitingChangeCount + (contentState.myAway.unread == true && !myAway.isEmpty ? 1 : 0) }

    /// Right before the unsent list goes, and at the first read: joins it with the one the server holds now, so a day marked or taken off on
    /// another phone since this phone last read them stays so. Where that is the same list, nothing is left to send. In one step, so a phone
    /// that stops here has either the days that wait or the joined list to send.
    func joinMyAway(_ theirs: [AwayRange], for userID: UUID) {
        guard myUserID == userID, awayUnsent || awayNeverRead else { return }
        let theirs = theirs.sorted()
        let joined = myAway.joined(with: theirs, from: state.ownAwayCountedFrom ?? []).filter { !$0.hasEnded() }.sorted()
        let isSent = joined == theirs.filter { !$0.hasEnded() }
        mutate {
            $0.myAway = MyAway(userID: userID, ranges: isSent ? theirs : joined)
            $0.unsent.handle(isSent ? .awayDropped : .awayCounted(from: theirs))
        }
    }

    /// The server took `sent` and keeps `kept`. A change made while it was on its way stays unsent, to go next.
    func awaySent(_ sent: [AwayRange], kept: [AwayRange], by userID: UUID) {
        guard myUserID == userID, awayUnsent else { return }
        guard state.myAway.ranges == sent else {
            mutate { $0.unsent.handle(.awayCounted(from: sent)) }
            return
        }
        mutate {
            $0.myAway.ranges = kept.sorted()
            $0.unsent.handle(.awayDropped)
        }
    }

    /// The server refused the list: it is not what leaders see, so the server's copy comes next, and Settings' sync line says why.
    func awayRefused(because message: String, by userID: UUID) {
        guard myUserID == userID, awayUnsent else { return }
        mutate {
            $0.unsent.handle(.awayDropped)
            $0.sync?.lastRefusal = message
        }
    }

    /// The server's copy of this person's list wins, unless a change made here is still waiting to be sent. Days added here before the
    /// list was ever read join it, and the joined list goes to the server next.
    func adoptMyAway(_ ranges: [AwayRange], for userID: UUID) {
        guard myUserID == userID, !awayUnsent else { return }
        if awayNeverRead {
            joinMyAway(ranges, for: userID)
            if awayUnsent { onOutboxChange?() }
        } else if ranges.sorted() != myAway {
            mutate {
                $0.myAway = MyAway(userID: userID, ranges: ranges.sorted())
                $0.unsent.handle(.awayDropped)
            }
        }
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
    /// The list kept here with its marks, when it is the signed-in person's (or, before there is an account, this phone's), or else an empty one.
    /// The server may have ended the sign-in of somebody whose change still waits: that change and what it is counted from say nothing of the
    /// days of the next person.
    var ownAway: MyAway { myAway.userID == account?.user.id ? myAway : MyAway(userID: account?.user.id) }
    var myAwayRanges: [AwayRange] { ownAway.ranges }
    /// What a change of `ownAway` is counted from.
    var ownAwayCountedFrom: [AwayRange]? { myAway.userID == account?.user.id ? unsent.awayDays : nil }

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
