import Foundation

/// One group as a sync round reaches it: the store itself while the group is open, and for a group that is not open its own rows, which
/// stand in the open group's place for the length of one synchronous call (`ChurchStore.inGroup`), never across an await. A round keeps the
/// group it started with, so what the server answers is written to that group's rows even when another group was opened meanwhile.
@MainActor
struct GroupScope {
    let store: ChurchStore
    let id: UUID

    var path: String { "churches/\(id.uuidString)" }

    /// Runs `body` against the group's rows. nil when the group is no longer on this phone.
    @discardableResult
    func on<T>(_ body: (ChurchStore) -> T) -> T? { store.inGroup(id, body) }
}
