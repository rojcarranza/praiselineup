import Domain
import SwiftUI

// The app's half of the share import (PLS-649): it tells the share panel what to offer in Add to, and it adds the songs the panel saved.
// The panel runs in its own process and never touches the app's store, so the two meet in the app group's folder (`ShareHandOff`).

enum SharedSongsSnapshot {
    /// What the share panel offers: the library's name, the groups this person leads with their looks, and the songs already held.
    @MainActor
    static func make(from store: Store) -> AddToSnapshot {
        let led = groups(of: store)
        let held = ([ShareTarget.mine] + led.map { ShareTarget.group($0.id) }).map { target -> AddToSnapshot.Held in
            let songs = store.songs(in: AddTarget(target))
            return AddToSnapshot.Held(
                target: target, ids: songs.map { SongImport.sheetID($0.id) }.sorted(), ccli: Set(songs.compactMap(SongImport.ccliNumber(of:))).sorted())
        }
        return AddToSnapshot(
            libraryName: store.libraryName, libraryLook: look(of: store), groups: led, asksWhere: store.hasSeveralGroups, held: held)
    }

    /// The look this person gave their own songs; nil while they wear the original one.
    @MainActor
    static func look(of store: Store) -> LibraryLookKeys? {
        store.pickedLook(of: .mine).map { LibraryLookKeys(library: LookLibrary.mine.rawValue, icon: $0.icon.rawValue, color: $0.color.key) }
    }

    @MainActor
    static func groups(of store: Store) -> [AddToSnapshot.Group] {
        store.groupsToAddTo.map { group in
            let look = store.look(of: group.church.id)
            return AddToSnapshot.Group(
                id: group.church.id, name: group.church.name, isBand: group.church.kind == .band, icon: look.icon.rawValue, color: look.color.key)
        }
    }

    static func publish(_ snapshot: AddToSnapshot) {
        guard AddToSnapshot.read() != snapshot else { return }
        PLLog.attempt("Writing the share panel's list", in: PLLog.share) { try snapshot.write() }
    }
}

extension AddTarget {
    init(_ target: ShareTarget) {
        switch target {
        case .mine: self = .mine
        case .group(let id): self = .group(id)
        }
    }
}

extension Store {
    /// Adds the songs saved in the share panel, each to the library it picked, and deletes their files. It shows nothing: the song is in the Library.
    /// A group the person no longer leads takes the song into their own songs, as Add song does for a member. A song the library already holds
    /// is not added again, by the import review's rule, because the library would list it twice. A song that could not be
    /// added now (the free limit) stays for the next time. Returns how many songs were added.
    @discardableResult
    func pickUpSharedSongs(in folder: URL? = ShareHandOff.folder()) -> Int {
        var added = 0
        for (url, file) in ShareHandOff.pending(in: folder) {
            var target = AddTarget(file.target)
            if case .group(let id) = target, !groupsToAddTo.contains(where: { $0.church.id == id }) { target = .mine }
            let review = SongImport.review([ImportCandidate(url: url, kind: .chordPro, song: file.song)], existing: songs(in: target))
            if review.alreadyCount == 0 {
                let previous = addPick
                // A group that is not open takes the song through its own rows, so `add` finds out whether the song is new in the library it
                // goes to, and the group the person has open stays open: the pickup shows nothing.
                let saved: Bool
                if case .group(let id) = target, state.account?.church?.id != id {
                    saved = inGroup(id) { $0.add(file.song, to: target) } ?? false
                } else {
                    saved = add(file.song, to: target)
                }
                addPick = previous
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
    var libraryLook: LibraryLookKeys?
    var groups: [AddToSnapshot.Group]
    var asksWhere: Bool
    var heldIDs: [[String]]
    /// The credits of those songs, since a CCLI number in them changes what the review counts as the same song.
    var heldCredits: Int
}

private struct KeepsShareTargetsCurrent: ViewModifier {
    @Environment(Store.self) private var store
    func body(content: Content) -> some View {
        let groups = SharedSongsSnapshot.groups(of: store)
        let held = ([AddTarget.mine] + groups.map { AddTarget.group($0.id) }).map(store.songs(in:))
        let key = SharedSongsKey(
            libraryName: store.libraryName, libraryLook: SharedSongsSnapshot.look(of: store), groups: groups, asksWhere: store.hasSeveralGroups,
            heldIDs: held.map { $0.map(\.id) },
            heldCredits: held.joined().reduce(into: Hasher()) { hasher, song in hasher.combine(song.credits) }.finalize())
        content.task(id: key) { SharedSongsSnapshot.publish(SharedSongsSnapshot.make(from: store)) }
    }
}

extension View {
    func keepsShareTargetsCurrent() -> some View { modifier(KeepsShareTargetsCurrent()) }
}
