import Domain
import Foundation
import PretendServer

@testable import PraiseLineup

/// What a group shares beside its songs and dates, in the facts an order must keep.
extension Facts {
    // MARK: What people do

    /// The person is out of the group while their phone does not know it yet: what still waits there may arrive once they are back, and need not.
    func outOfGroup(_ person: String, in g: Int) {
        for i in changes.indices where changes[i].person == person && changes[i].group == g && !changes[i].isAway { changes[i].mustArrive = false }
        left(person, in: g)
        own.outOfGroup(person, in: g)
        ends.removeAll { $0.person == person && $0.group == g }
    }

    /// The person decided on something they reported themselves, before the report was sent: it may not go any more.
    func takesBack(_ word: String, of row: String, by person: String) {
        changes.removeAll { $0.person == person && same($0.row, row) && $0.wanted[word] != nil }
    }

    /// The server takes an end from a leader only, and their phone may not know yet that they are none any more.
    func endsLeading(_ run: String, by person: String, in g: Int) {
        if Server.now.groups[g].leads(person) { ends.append(End(run: run, person: person, group: g)) }
    }
    /// The leader is back in stage mode before the end was sent, so the set goes on.
    func goesOnLeading(_ run: String) { ends.removeAll { $0.run == run } }

    /// The server lets only the sign-in that leads end a set, so the end of one that is over no longer counts.
    func signInEnded(of person: String) { ends.removeAll { $0.person == person } }

    // MARK: What the server took

    /// Somebody without the app was removed, so no part can go to them, or was linked to a member, who has their parts from then on.
    func readPeople() {
        for g in Server.now.groups.indices {
            for guest in Server.now.groups[g].guests where (guest.gone || guest.member != nil) && peopleRead.insert(guest.id).inserted {
                guard !guest.gone, let member = guest.member else {
                    left(guest.id, in: g)
                    continue
                }
                for i in changes.indices where changes[i].group == g && parts(of: changes[i]).contains(guest.id) {
                    changes[i].wanted["roles"] = (changes[i].wanted["roles"]?.base as? [String] ?? []).map {
                        $0.hasSuffix(guest.id) ? $0.dropLast(guest.id.count) + member : $0
                    }
                }
            }
        }
        // Nobody can block somebody they share no group with.
        for i in changes.indices where changes[i].kind == .mine && !changes[i].isAway {
            let who = String(changes[i].words.first!.dropFirst("block:".count))
            if !Server.now.groups.contains(where: { $0.member(changes[i].person) != nil && $0.member(who) != nil }) { changes[i].mustArrive = false }
        }
    }

    /// The phone read a list that already has the day as the person wants it, so it has nothing to send.
    func readAway() {
        let server = Server.now
        defer { awayAnswersRead = server.awayAnswers.count }
        // The third phone's read says nothing of what waits on the person's first.
        for (phone, person, days) in server.awayAnswers[awayAnswersRead...] where phone != "C" {
            for i in changes.indices where changes[i].person == person && changes[i].isAway {
                let isThere = changes[i].wanted.allSatisfy { AnyHashable(days.contains(String($0.key.dropFirst("away:".count)))) == $0.value }
                if isThere { changes[i].mustArrive = false }
            }
        }
    }

    /// Whether a save sets a word of a whole list once more, after the answer to the save that first did was lost. The phone cannot tell what
    /// became of it meanwhile; a save that names only what changed would not touch it.
    func isListSentAgain(_ save: Taken, _ word: String) -> Bool {
        guard save.kind == .mine, word.hasPrefix("away:") else { return false }
        let server = Server.now
        return server.unheard.contains { i in
            let earlier = server.taken[i]
            return earlier.person == save.person && earlier.kind == save.kind && earlier.row == save.row && earlier.changed.contains(word)
                && earlier.after?[word] == save.after?[word]
        }
    }

    /// The ends of a live set the server took since the last look.
    private func readEnds() -> Broken? {
        defer { endsRead = Server.now.endedRuns.count }
        for end in Server.now.endedRuns[endsRead...] {
            guard let ended = end.ended, end.asked != ended, !ends.contains(where: { $0.run == ended }) else { continue }
            // The server does not read the run an end names, so a late end ends the run after it.
            guard end.asked != nil else { return Broken(.undone, "\(end.person)'s phone ended a live set that they still lead") }
            known = "PL-399"
        }
        return nil
    }

    // MARK: The facts

    func brokenShared() -> Broken? {
        let server = Server.now
        for group in server.groups {
            let there = group.guests.filter { !$0.gone && $0.member == nil }.map(\.name)
            if let name = there.first(where: { name in there.count { $0 == name } > 1 }) {
                return Broken(.undone, "the server holds \(name), who serves without the app, more than once")
            }
        }
        return readEnds()
    }

    /// What the phone shows of what is in no group.
    func brokenOwn(on phone: Phone) -> Broken? {
        let server = Server.now
        guard phone.isSignedIn else { return nil }
        if server.isGroupListRead(on: phone.name, of: phone.person), let broken = brokenGroups(on: phone) { return broken }
        guard let open = phone.open, !phone.store.awayUnsent else { return nil }
        // While the open group is blocked the phone asks for the list of groups alone, so after a sign-in there it has never read the person's own
        // days, and shows only those marked on it since.
        let own = phone.store.state.myAway
        let isUnread = own.unread == true || own.userID != phone.store.myUserID
        if phone.showsBlocked(open), isUnread {
            if !Set(phone.store.myAway.map(\.startsOn)).isSuperset(of: server.mine[phone.person]?.away ?? []) { known = "PL-548" }
            return nil
        }
        guard server.isAwayRead(on: phone.name, of: phone.person) else { return nil }
        return differs(on: phone, "away days of \(phone.person)", phone.store.myAway.map(\.startsOn), Array(server.mine[phone.person]?.away ?? []))
    }

    /// Every full round asks for the list of groups, so once two are over the phone lists its person's, whatever else a round failed at.
    func brokenGroups(on phone: Phone) -> Broken? {
        let held = Server.now.groups.filter { $0.member(phone.person) != nil }.map(\.name)
        return phone.isSignedIn ? differs(on: phone, "groups of \(phone.person)", phone.store.groups.map(\.church.name), held) : nil
    }

    /// What the phone shows of a group in which nothing waits.
    func brokenShared(on phone: Phone, in g: Int) -> Broken? {
        let server = Server.now
        let (group, person, store) = (server.groups[g], phone.person, phone.store)
        guard let sync = phone.rows(of: g)?.sync else { return nil }
        func differs(_ what: String, _ shown: [String], _ held: [String]) -> Broken? { self.differs(on: phone, "\(what) in \(group.name)", shown, held) }
        if server.isReadShared("people", in: g, on: phone.name) {
            let shown = sync.people.filter { $0.deletedAt == nil && $0.userID == nil }.map(\.displayName)
            if let broken = differs("people without the app", shown, group.guests.filter { !$0.gone && $0.member == nil }.map(\.name)) { return broken }
        }
        guard g == phone.open else { return nil }
        if server.isFeedRead(in: g, on: phone.name, of: person) {
            let shown = store.team.blocked.map { name(of: $0) }
            if let broken = differs("people blocked", shown, Array(server.mine[person]?.blocked ?? [])) { return broken }
        }
        guard store.isLeader, group.leads(person) else { return nil }
        if server.isReadShared("reports", in: g, on: phone.name), server.isFeedRead(in: g, on: phone.name, of: person) {
            let held = Set(group.openReports.map(\.post.id)).map { id in group.rows.first { $0.id == id }?.words["body"]?.base as? String ?? "" }
            if let broken = differs("reported posts", store.reportedPosts.map(\.body), held) { return broken }
        }
        if server.isReadShared("away", in: g, on: phone.name) {
            func days(_ away: (String) -> [String]) -> [String] {
                group.members.filter { $0.name != person }.flatMap { member in away(member.name).map { "\(member.name) on \($0)" } }
            }
            let shown = days { sync.away[Server.people[$0]!]?.map(\.startsOn) ?? [] }
            if let broken = differs("away days", shown, days { Array(server.mine[$0]?.away ?? []) }) { return broken }
        }
        for date in store.state.services ?? [] where server.isReadShared("unavailable \(date.id)", in: g, on: phone.name) {
            guard let row = group.rows.first(where: { $0.id == date.id && !$0.gone }) else { continue }
            let shown = store.unavailable(date).map { name(of: $0) }
            if let broken = differs("people who cannot make \(date.place)", shown, Array(row.cantMake)) { return broken }
        }
        return nil
    }

    private func differs(on phone: Phone, _ what: String, _ shown: [String], _ held: [String]) -> Broken? {
        guard shown.sorted() != held.sorted() else { return nil }
        func list(_ all: [String]) -> String { all.isEmpty ? "none" : all.sorted().joined(separator: ", ") }
        return Broken(.shown, "phone \(phone.name) shows the \(what) as \(list(shown)), the server holds \(list(held))")
    }

    private func name(of person: PersonKey) -> String { person.account.flatMap { Server.name(of: $0.uuidString) } ?? "nobody" }

    /// At the end: an own change or the end of a live set that never arrived.
    func brokenAtTheEnd(shared phone: Phone) -> Broken? {
        let server = Server.now
        if phone.open != nil, phone.store.awayUnsent { return Broken(.lost, "phone \(phone.name) never sends the away days of \(phone.person)") }
        // These are written down by person, and the third phone makes none.
        guard phone.name != "C" else { return nil }
        for change in changes where change.person == phone.person && change.kind == .mine && change.mustArrive {
            let mine = server.mine[phone.person, default: Own()].register
            if phone.open != nil, let word = change.wanted.first(where: { mine[$0.key] != $0.value })?.key {
                return Broken(.lost, "\(phone.person)'s change of \(word) never reached the server, and phone \(phone.name) does not say so")
            }
        }
        for end in ends where end.person == phone.person {
            if server.groups[end.group].rows.contains(where: { !$0.gone && $0.live?.run == end.run }) {
                return Broken(.lost, "the end of the live set \(phone.person) left never reached the server, and phone \(phone.name) does not say so")
            }
        }
        return nil
    }
}

extension Kind {
    var noun: String {
        switch self {
        case .parts: "parts list"
        case .mine: "own list"
        default: rawValue
        }
    }
}
