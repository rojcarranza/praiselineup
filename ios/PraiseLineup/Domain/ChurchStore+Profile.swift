import Foundation

/// A person's own name (PLS-569, piece 1). The phone keys people by name (dates' parts, feed authors, blocked teammates, a waiting block),
/// and names never changed before; a rename now moves every saved place that holds the old name to the new one.
extension TeamState {
    /// Posts and blocks that name a person, moved to their new names. All the names move at once, so two people who swap names stay apart.
    func rekeyed(_ renames: [String: String]) -> TeamState {
        var t = self
        for i in t.posts.indices { if let new = renames[t.posts[i].author] { t.posts[i].author = new } }
        t.blocked = Set(t.blocked.map { renames[$0] ?? $0 })
        return t
    }
}

extension SyncState {
    /// A waiting change that names a teammate by name (a block or unblock) names them by the new name.
    func rekeyed(_ renames: [String: String]) -> SyncState {
        var s = self
        s.outbox = outbox.map { op in
            if case .block(let name) = op, let new = renames[name] { return .block(new) }
            return op
        }
        return s
    }
}

extension ParkedGroup {
    /// The member list the server sent for a group that is not open: whoever it names under a new name is re-keyed in this group's rows.
    mutating func rekey(_ renames: [String: String]) {
        guard !renames.isEmpty else { return }
        for i in (services ?? []).indices {
            for (part, name) in services![i].assignments { if let new = renames[name] { services![i].assignments[part] = new } }
        }
        team = team?.rekeyed(renames)
        sync = sync?.rekeyed(renames)
    }
}

extension ChurchState {
    /// The open group's rows, moved from old names to new ones: the date's parts, the feed, blocked teammates and waiting blocks.
    mutating func rekey(_ renames: [String: String]) {
        guard !renames.isEmpty else { return }
        for i in (services ?? []).indices {
            for (part, name) in services![i].assignments { if let new = renames[name] { services![i].assignments[part] = new } }
        }
        team = team?.rekeyed(renames)
        sync = sync?.rekeyed(renames)
    }

    /// Who the new list calls something else: members the old list already held, by account, under a different name.
    static func renames(from old: [MemberDTO], to new: [MemberDTO]) -> [String: String] {
        let was = Dictionary(old.map { ($0.userID, $0.displayName) }, uniquingKeysWith: { first, _ in first })
        var renames: [String: String] = [:]
        for member in new {
            // Two members under one name (two "Member"s, PLS-587) cannot be told apart by it, so the old name moves nobody's parts.
            if let before = was[member.userID], before != member.displayName, old.filter({ $0.displayName == before }).count == 1 { renames[before] = member.displayName }
        }
        return renames
    }

    /// This person's own name now: the account, their entry on every group's member list, and every saved place that held the old name.
    mutating func rename(me user: UserDTO) {
        let old = account?.user.displayName
        account?.user = user
        if let old, old != user.displayName {
            // Under a name another member holds too, nobody's saved name can be moved (PLS-587).
            let held = (account?.members ?? []).filter { $0.displayName == old }.count
            let renames = held > 1 ? [:] : [old: user.displayName]
            for i in (account?.members ?? []).indices where account!.members[i].userID == user.id { account!.members[i].displayName = user.displayName }
            rekey(renames)
            for (key, var group) in parked ?? [:] {
                for i in group.members.indices where group.members[i].userID == user.id { group.members[i].displayName = user.displayName }
                group.rekey(renames)
                parked?[key] = group
            }
        }
    }
}

extension ChurchStore {
    /// The name the server gives a person who signed in without one. A person with it has not told the app their name yet.
    static let defaultName = "Member"

    /// Signed in with the server's default name: Settings asks for a name, and so does joining or starting a group.
    var needsName: Bool { account?.user.displayName == Self.defaultName }

    /// The server took this person's new name.
    func renameMe(_ user: UserDTO) { mutate { $0.rename(me: user) } }
}
