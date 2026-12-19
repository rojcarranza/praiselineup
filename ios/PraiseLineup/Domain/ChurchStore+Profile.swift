import Foundation

/// A person's own name (PLS-569, piece 1). Dates' parts, blocked teammates, waiting blocks and feed authors name a member by account
/// (PLS-587), so a rename moves none of them: every screen reads the name from the member list, which takes the new one.
extension ChurchState {
    /// This person's own name now: the account, and their entry on every group's member list.
    mutating func rename(me user: UserDTO) {
        account?.user = user
        // The account is the newest word on this person's own name and picture: their entry on every list follows it.
        if let members = account?.members { account?.members = members.naming(user) }
        for (key, var group) in parked ?? [:] {
            group.members = group.members.naming(user)
            parked?[key] = group
        }
    }
}

extension [MemberDTO] {
    /// The list with this person's own entry under their own name: the account's name is the newest, so a list the server sent before a
    /// rename landed cannot move them back.
    func naming(_ user: UserDTO) -> [MemberDTO] {
        map {
            var m = $0
            if m.userID == user.id {
                m.displayName = user.displayName
                m.photoVersion = user.photoVersion
            }
            return m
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
