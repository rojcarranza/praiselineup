import Domain
import Foundation

/// The group a form was opened for, kept from that moment: what the form calls its group, and the one group it may save to.
/// `Store` and `AccountModel` write to whichever group is open when they are called. That group can change under a form that is up: the
/// person is removed, leaves on another device, or taps a notification about another group. So a form saves only through `save` or `ask`.
/// What `Store` says about its group is then about another group, or about the sample church when none is open. So a form also says only
/// what is here, and never `store.churchName`, `store.words` or the open group's people.
struct FormGroup: Equatable {
    /// nil when no group was open: the sample church.
    let id: UUID?
    let name: String
    let teamName: String
    let words: GroupWords
    private let ledAtOpen: Bool

    @MainActor init(_ store: Store) {
        id = store.account?.church?.id
        name = store.churchName
        teamName = store.teamName
        words = store.words
        ledAtOpen = store.isLeader
    }

    @MainActor func isOpen(in store: Store) -> Bool { store.account?.church?.id == id }

    /// Whether the person leads this group: as the store has it while the group is open, since an admin can change that under the form.
    @MainActor func isLeader(in store: Store) -> Bool { isOpen(in: store) ? store.isLeader : ledAtOpen }

    /// Who is in this group. Nobody once another group is open, or none: the store then no longer holds this one's list.
    @MainActor func members(in store: Store) -> [MemberDTO] { isOpen(in: store) ? store.account?.members ?? [] : [] }

    /// The members without the person who uses this phone.
    @MainActor func others(in store: Store) -> [MemberDTO] { members(in: store).filter { $0.userID != store.account?.user.id } }

    /// Runs `write` while this group is the open one, and otherwise runs nothing and answers nil. There is no await between the check and
    /// the write, so no answer from the server can open another group in between.
    @MainActor @discardableResult
    func save<Saved>(in store: Store, _ write: @MainActor () -> Saved) -> Saved? {
        guard isOpen(in: store) else { return nil }
        return write()
    }

    /// `save` for a request the server answers. Call it inside the button's `Task`, which may start after the group has changed.
    /// `request` has to read the open group before its first await, as every `AccountModel` call does.
    @MainActor
    func ask(in store: Store, _ request: @MainActor () async -> Bool) async -> Bool {
        guard isOpen(in: store) else { return false }
        return await request()
    }

    /// Why no form can save once the server ended the sign-in.
    static var signedOut: String {
        String(localized: "You are signed out, so this can't be saved. What you wrote is kept for when you sign in again.")
    }

    /// Why no form can save to a group this person is not in any more.
    static func lost(_ name: String) -> String { String(localized: "You are no longer in \(name), so this can't be saved.") }

    /// Whether the form cannot save now and can later: the person is still in its group.
    @MainActor func waits(in store: Store) -> Bool {
        guard !isOpen(in: store) else { return false }
        if case .ended = store.session { return true }
        return store.groups.contains { $0.church.id == id }
    }

    /// Why the form cannot save now; nil while its group is open.
    @MainActor func lock(in store: Store) -> String? {
        if isOpen(in: store) { return nil }
        // The groups hide with the sign-in, but the person is still in them.
        if case .ended = store.session { return Self.signedOut }
        return store.groups.contains { $0.church.id == id }
            ? String(localized: "Another group is open now, so this can't be saved to \(name).")
            : Self.lost(name)
    }
}

/// A page's place in the navigation is a hashed value, and the setlist editor's holds its group.
extension FormGroup: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
