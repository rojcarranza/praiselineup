import Domain
import Foundation

// A save made after the server ended the sign-in: which of the hidden groups it belongs to. `Store.inEndedGroup` runs it there.

extension SavedState {
    /// The group a song belongs to among those hidden since the server ended the sign-in, with the person they are hidden for. Only a save may
    /// ask (`Store.inEndedGroup`): no screen shows anything of a hidden group. `opened` is the group the page began its edit in, when it says so.
    func endedGroup(ofSong id: String, openedIn opened: UUID?) -> (group: UUID, person: AccountSnapshot)? {
        guard case .ended(let owner) = session, person == nil, song(id) == nil else { return nil }
        // A song every group lists, such as a starter song, belongs to none of them: the first by id, so each of its saves goes to the same one.
        let theirs = groups.values.filter { $0.owner == owner }.sorted { $0.church.id.uuidString < $1.church.id.uuidString }
        let holds = { (group: ParkedGroup) in group.rows.songs.contains { $0.id == id } }
        let found = theirs.first { $0.church.id == opened } ?? theirs.first(where: holds) ?? theirs.first { $0.rows.knowsSong(id) }
        guard let group = found else { return nil }
        let name = group.members.first { $0.userID == owner }?.displayName ?? ""
        return (group.church.id, AccountSnapshot(user: UserDTO(id: owner, displayName: name, ageConfirmed16: true)))
    }
}

extension Store {
    /// Runs `body` where the page of `song` was opened: in the song's group, also while the ended sign-in hides that, else on the store as it
    /// is. A song of the person's own is in no group, even when one holds a song under the same id.
    func whereOpened<T>(_ song: Song, in group: UUID?, _ body: (Store) -> T) -> T {
        if song.own != true, let answer = inEndedGroup(ofSong: song.id, openedIn: group, body) { return answer }
        return body(self)
    }
}

extension GroupRows {
    /// Whether the song is one of this group's under an id the server has since replaced, or one the group reads but does not own.
    fileprivate func knowsSong(_ id: String) -> Bool {
        guard let sync else { return false }
        return sync.renamedSongs[id] != nil || sync.starters.contains { $0.id == id } || sync.catalog.contains { $0.id == id }
    }
}
