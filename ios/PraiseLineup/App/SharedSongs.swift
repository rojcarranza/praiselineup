import SwiftUI

// The app's half of the share import (PLS-649): it tells the share panel what to offer in Add to, and it adds the songs the panel saved.
// The panel runs in its own process and never touches the app's store, so the two meet in the app group's folder (`ShareHandOff`).

enum SharedSongsSnapshot {
    /// What the share panel offers: the library's name, the groups this person leads with their looks, and the songs already held.
    @MainActor
    static func make(from store: ChurchStore) -> AddToSnapshot {
        let songs = store.songs
        return AddToSnapshot(
            libraryName: store.libraryName,
            groups: groups(of: store),
            asksWhere: store.hasSeveralGroups,
            heldIDs: songs.map(\.id).sorted(),
            heldCCLI: Set(songs.compactMap(SongImport.ccliNumber(of:))).sorted())
    }

    @MainActor
    static func groups(of store: ChurchStore) -> [AddToSnapshot.Group] {
        store.groupsToAddTo.map { group in
            let look = store.look(of: group.church.id)
            return AddToSnapshot.Group(id: group.church.id, name: group.church.name, isBand: group.church.kind == .band, icon: look.icon.rawValue, color: look.color.rawValue)
        }
    }

    static func publish(_ snapshot: AddToSnapshot) {
        guard AddToSnapshot.read() != snapshot else { return }
        try? snapshot.write()
    }
}

extension ChurchStore {
    /// Adds the songs saved in the share panel, each to the library it picked, and deletes their files. It shows nothing: the song is in the Library.
    /// A group the person no longer leads takes the song into their own songs, as Add song does for a member. A song the library already holds
    /// is not added again, by the import review's rule, because saving it would write over its chart and its edits. A song that could not be
    /// added now (the free limit) stays for the next time. Returns how many songs were added.
    @discardableResult
    func pickUpSharedSongs(in folder: URL? = ShareHandOff.folder()) -> Int {
        var added = 0
        for (url, file) in ShareHandOff.pending(in: folder) {
            let review = SongImport.review([ImportCandidate(url: url, kind: .chordPro, song: file.song)], existing: songs)
            if review.alreadyCount == 0 {
                var target = AddTarget.mine
                if case .group(let id) = file.target, groupsToAddTo.contains(where: { $0.church.id == id }) { target = .group(id) }
                let previous = addTarget
                let saved = add(file.song, to: target)
                addTarget = previous
                guard saved else { continue }
                added += 1
            }
            try? FileManager.default.removeItem(at: url)
        }
        return added
    }
}

/// What changes the share panel's Add to list or its "already held" check; the full snapshot is built only when this changes, since it reads every song's credits.
private struct SharedSongsKey: Hashable {
    var libraryName: String
    var groups: [AddToSnapshot.Group]
    var asksWhere: Bool
    var songIDs: [String]
}

private struct KeepsShareTargetsCurrent: ViewModifier {
    @Environment(ChurchStore.self) private var store
    func body(content: Content) -> some View {
        let key = SharedSongsKey(libraryName: store.libraryName, groups: SharedSongsSnapshot.groups(of: store), asksWhere: store.hasSeveralGroups, songIDs: store.songs.map(\.id))
        content.task(id: key) { SharedSongsSnapshot.publish(SharedSongsSnapshot.make(from: store)) }
    }
}

extension View {
    func keepsShareTargetsCurrent() -> some View { modifier(KeepsShareTargetsCurrent()) }
}
