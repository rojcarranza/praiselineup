import Domain
import Foundation

extension SavedState {
    /// The name a person reads for a key: a member's current name from the group's list (this person's own from their account), or the
    /// name a name key holds. nil for an account the list does not hold, such as someone who left the group.
    func name(of key: PersonKey) -> String? {
        switch key {
        case .name(let name): name
        case .account(let id): name(of: id) ?? (id == account?.user.id ? account?.user.displayName : nil)
        }
    }

    /// Moves what a store saved before PLS-587 names by a member's name to that member's account, once: in the open group and in every parked
    /// one, against the member list the phone held for it. A name exactly one member had is that member. A name two or more members shared
    /// cannot say which of them it meant: a date's part goes to the first of them, the one earlier builds sent to the server, and a block or a
    /// waiting block goes, since the server's list of blocks names the right one; then the group's dates are read again from the server,
    /// which names everyone by account. A name no member has is a person without the app and stays.
    mutating func keyMembersByAccount() {
        guard membersByAccount != true else { return }
        defer { membersByAccount = true }
        if let account, account.church != nil {
            var group = KeyedGroup(services: services, team: team, sync: sync)
            group.keyByAccount(members: account.members, me: account.user.id)
            (services, team, sync) = (group.services, group.team, group.sync)
        }
        for (key, var parked) in parked {
            var group = KeyedGroup(services: parked.services, team: parked.team, sync: parked.sync)
            group.keyByAccount(members: parked.members, me: parked.owner ?? account?.user.id)
            (parked.services, parked.team, parked.sync) = (group.services, group.team, group.sync)
            self.parked[key] = parked
        }
    }
}

/// One group's rows that name people, as `keyMembersByAccount` moves them.
private struct KeyedGroup {
    var services: [GroupDate]?
    var team: TeamState?
    var sync: SyncState?

    mutating func keyByAccount(members: [MemberDTO], me: UUID?) {
        let byName = Dictionary(grouping: members, by: \.displayName)
        var shared = false
        /// The members a saved key names, in the list's order: none for a person without the app or a key already by account.
        func holders(_ old: PersonKey) -> [MemberDTO] {
            guard case .name(let name) = old, let holders = byName[name] else { return [] }
            if holders.count > 1 { shared = true }
            return holders
        }
        func part(_ old: PersonKey) -> PersonKey { holders(old).first.map { .account($0.userID) } ?? old }
        /// A block's key: the member's account, nil when members share the name, or the key itself.
        func block(_ old: PersonKey) -> PersonKey? {
            let named = holders(old)
            return named.isEmpty ? old : named.count == 1 ? .account(named[0].userID) : nil
        }
        func moved(_ service: GroupDate) -> GroupDate {
            var s = service
            s.assignments = s.assignments.mapValues(part)
            return s
        }
        services = services?.map(moved)
        sync?.mapLeavingSundays(moved)
        if var t = team {
            t.blocked = Set(t.blocked.compactMap(block))
            for i in t.posts.indices where t.posts[i].authorKey == nil {
                // A post not yet sent is this person's own; a sent one is its author's when the name says who, and the next read of the
                // feed, which names every author by account, settles the rest.
                if !SavedState.isServerID(t.posts[i].id) {
                    t.posts[i].authorKey = me.map(PersonKey.account)
                } else if let named = byName[t.posts[i].author], named.count == 1 {
                    t.posts[i].authorKey = .account(named[0].userID)
                }
            }
            team = t
        }
        sync?.move(.discard { op in if case .block(let old) = op { block(old) == nil } else { false } })
        sync?.move(.rename { op in if case .block(let old) = op, let new = block(old) { .block(new) } else { op } })
        if shared { sync?.since = nil }
    }
}
