import Foundation

/// Where one group stands with the server, as a sync round sees it (PLS-418): `inStep` (nothing waits, the last read is in), `waiting`
/// (changes wait to be sent), `sending` (a change is on its way), `reading` (the group's changes are being asked for).
/// One value, one function: `after(_:)` makes every move, and `SyncEngine` moves it only through that, so a round that starts for one
/// group never touches another group's value.
struct GroupSync: Equatable {
    enum Phase: Equatable { case inStep, waiting, sending, reading }

    enum Event: Equatable {
        /// A change was queued for the group.
        case queued
        /// A round began sending this group's waiting changes (or reading, when none wait).
        case roundStarted(waiting: Bool)
        /// One change was taken by the server; `more` says whether others wait.
        case sent(more: Bool)
        /// The server refused one change for good; `more` says whether others wait.
        case refused(more: Bool)
        /// The send or the read stopped (offline, a server fault): what waits stays.
        case offline(waiting: Bool)
        /// The group's changes were read; `waiting` says whether changes wait now.
        case pulled(waiting: Bool)
    }

    private(set) var phase: Phase = .inStep

    init(phase: Phase = .inStep) { self.phase = phase }

    /// The phase a group's rows say before any round: waiting when its outbox holds changes.
    static func resting(waiting: Bool) -> GroupSync { GroupSync(phase: waiting ? .waiting : .inStep) }

    func after(_ event: Event) -> GroupSync {
        switch (phase, event) {
        case (.inStep, .queued): GroupSync(phase: .waiting)
        case (.sending, .queued), (.reading, .queued): self
        case (_, .queued): self
        case (_, .roundStarted(let waiting)): GroupSync(phase: waiting ? .sending : .reading)
        case (_, .sent(let more)), (_, .refused(let more)): GroupSync(phase: more ? .sending : .reading)
        case (_, .offline(let waiting)), (_, .pulled(let waiting)): GroupSync(phase: waiting ? .waiting : .inStep)
        }
    }
}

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
