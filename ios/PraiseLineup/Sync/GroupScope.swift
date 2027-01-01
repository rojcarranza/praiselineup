import Foundation

/// One group as a sync round reaches it: the store itself while the group is open, and for a group that is not open its own rows, which
/// stand in the open group's place for the length of one synchronous call (`Store.inGroup`), never across an await. A round keeps the
/// group it started with, so what the server answers is written to that group's rows even when another group was opened meanwhile.
/// It keeps the sign-in too: once the phone holds another, or none, it reaches no rows, so a round writes nothing for the next person.
@MainActor
struct GroupScope {
    let store: Store
    let id: UUID
    let isSignInCurrent: () -> Bool

    var path: String { "churches/\(id.uuidString)" }

    /// Runs `body` against the group's rows. nil when the group is no longer on this phone, or the sign-in has changed.
    @discardableResult
    func on<T>(_ body: (Store) -> T) -> T? { isSignInCurrent() ? store.inGroup(id, body) : nil }
}

/// The person is out of the group a change is for, here or through another phone. Deliberately not an `APIError`: it refuses nothing, and what
/// reads the server's refusals must not see it.
struct OutOfGroup: Error {}
