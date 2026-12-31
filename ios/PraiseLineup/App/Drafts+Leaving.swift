import Domain
import Foundation

extension Drafts {
    /// Follows who is on this phone: what a person typed goes with them when they leave it, and waits for them while only their sign-in ended.
    func follow(_ account: AccountModel, _ store: Store, gate: LeaveGate) {
        names = Names(song: { store.currentSongID($0) }, date: { store.currentServiceID($0) })
        store.onPersonLeft = { [weak self] in self?.clear() }
        account.onSignInEnds = { [weak self, weak gate] in
            guard let self else { return }
            gate?.signInEnds(left(in: store))
        }
    }

    /// The songs' unsaved work, to ask about once the server ended the sign-in. The rest waits for the person unasked: no Save can take it
    /// before they are back.
    private func left(in store: Store) -> [SaveQuestion.Work] {
        held.sorted { "\($0)" < "\($1)" }.compactMap { key in
            guard let draft = heldDraft(key) else { return nil }
            let done = { draft.done() }
            switch key.thing {
            case .text:
                let sitting: SongSitting? = draft.value(SongSitting.name)
                return sitting?.left(in: store, done: done)
            case .chart:
                let sitting: ChartSitting? = draft.value(ChartSitting.name)
                return sitting?.left(in: store, done: done)
            default: return nil
            }
        }
    }
}
