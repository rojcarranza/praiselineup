import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// Anna's phone: the app's own store, sign-in and sync, with the calls its screens make.
@MainActor
final class Phone {
    private let folder: URL
    /// The sign-in the phone keeps while the app is closed.
    private let signIn = MemorySessionStorage()
    private(set) var store: Store, account: AccountModel, engine: SyncEngine
    /// Before the dates here, so Home lists them all.
    private static let today = Date(timeIntervalSince1970: 1_793_000_000)

    init(in folder: URL) async {
        self.folder = folder
        (store, account, engine) = Self.app(at: folder, signIn)
        GroupServerLink.openGroup = { [weak self] in self?.store.account?.church?.id.uuidString }
        await account.signInForTest(id: "anna", name: "anna")
        await round(full: true)
        precondition(broken(.date) == nil && GroupServer.now.isRead(.post, in: 0), "Anna's phone did not read her groups")
    }

    private static func app(at folder: URL, _ signIn: MemorySessionStorage) -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GroupServerLink.self]
        let account = AccountModel(
            store: store, storage: signIn, baseURL: URL(string: "https://dates.invalid")!, session: URLSession(configuration: config))
        return (store, account, SyncEngine(store: store, account: account, clock: StoppedClock()))
    }

    private var open: Int { GroupServer.now.groups.firstIndex { $0.id == store.account?.church?.id.uuidString }! }

    private func round(full: Bool) async {
        if full { await engine.syncNow() } else { await engine.syncLight() }
        GroupServer.now.roundEnded(well: engine.status.outcome == .idle)
    }

    func make(_ step: String, _ kind: GroupServer.Kind?) async -> Bool {
        switch step {
        case "light": await round(full: false)
        case "full": await round(full: true)
        // The app is closed and opened again (PraiseLineupApp and RootView).
        case "reopen":
            (store, account, engine) = Self.app(at: folder, signIn)
            await account.restore()
            await round(full: true)
        // Groups, then the other group (RootView syncs once it is open).
        case "switch":
            await account.open(group: store.groups.first { !$0.isOpen }!.id)
            await round(full: true)
        default: return edit(step, kind!)
        }
        return true
    }

    /// What Anna does on a screen, with no wait: it can also happen while a request is on its way. A change is made to the last row of its
    /// kind. False when her screen has no such row or no such button.
    @discardableResult
    func edit(_ verb: String, _ kind: GroupServer.Kind) -> Bool {
        let at = ISO8601DateFormatter().date(from: GroupServer.time(15))!
        let date = store.state.services?.last
        let event = store.churchEvents.last
        let post = store.feed().last
        if ["resend", "discard"].contains(verb) {
            // The two buttons of a date marked Not sent: Save in Edit, for a leader, and Delete.
            guard let marked = store.state.services?.first(where: { store.refusal(ofDate: $0.id) != nil }), verb == "discard" || store.isLeader else {
                return false
            }
            if verb == "discard" {
                store.removeService(marked.id)
            } else {
                store.updateDate(marked.id, kind: marked.kind, date: marked.date, place: marked.place, sets: marked.sets)
            }
            return true
        }
        guard verb == "add" || [.date: date != nil, .event: event != nil, .post: post != nil][kind]!, kind == .post || verb == "miss" || store.isLeader else {
            return false
        }
        switch (verb, kind) {
        case ("add", .date): store.planDate(kind: .service, date: at, place: "Mine", sets: [], assignments: [:])
        case ("edit", .date): store.updateDate(date!.id, kind: date!.kind, date: date!.date, place: "Mine now", sets: date!.sets)
        case ("assign", .date): store.assign(["Keys": .account(UUID(uuidString: GroupServer.people["ben"]!)!)], to: date!.id)
        case ("miss", .date): store.setCantMake(true, for: date!)
        case ("remove", .date): store.removeService(date!.id)
        case ("add", .event): return store.addGroupEvent(title: "Mine", startsAt: at, endsAt: nil, place: "", note: "") != nil
        case ("edit", .event): return store.updateGroupEvent(event!.id, title: "Mine now", startsAt: event!.startsAt, endsAt: nil, place: "", note: "")
        case ("remove", .event): store.deleteGroupEvent(event!.id)
        case ("add", .post): store.post(.post, body: "Mine")
        case ("remove", .post): store.remove(post!.id)
        default: fatalError("no change is named \(verb) \(kind)")
        }
        return true
    }

    // MARK: The rules

    /// Whether a change of this group waits to be sent.
    private func waits(in g: Int) -> Bool {
        let id = GroupServer.now.groups[g].id
        return (g == open ? store.state.sync : store.state.parked[id]?.sync)?.outbox.isEmpty == false
    }

    private func hour(_ date: Date) -> Int { Int(APIClient.iso(date).dropFirst(11).prefix(2))! }

    /// The rows of a kind the phone shows for a group, as "words hour part"; Home shows a date of the group that is not open with its time only.
    /// A row its screen marks Not sent is left out: the screen says the team has not seen it, so it does not claim to show what the server holds.
    /// The server may hold it all the same, when the answer to its first save was lost.
    private func shown(_ kind: GroupServer.Kind, in g: Int) -> [String] {
        let id = GroupServer.now.groups[g].id
        switch kind {
        case .date where g == open:
            return (store.state.services ?? []).filter { store.refusal(ofDate: $0.id) == nil }.map { date in
                let part = date.assignments["Keys"]?.account.flatMap { user in GroupServer.people.first { $0.value == user.uuidString }?.key }
                return row(date.place, hour(date.date), part, songs: store.lineup(for: date.id).entries.count)
            }
        case .date:
            return store.builtLineupDates(now: Self.today).filter { $0.group.id.uuidString == id && !$0.refused }.map { "\(hour($0.date.date))" }
        case .event:
            let events = store.lineupEvents(now: Self.today).map { ($0.group.id.uuidString, $0.event) }
            return events.filter { $0.0 == id && $0.1.deliveryState.refusal == nil }.map { "\($0.1.title) \(hour($0.1.startsAt))" }
        case .post: return store.feed().filter { $0.deliveryState.refusal == nil }.map(\.body)
        }
    }

    private func row(_ words: String, _ hour: Int, _ part: String?, songs: Int) -> String {
        "\(words) \(hour) \(part ?? "nobody")\(songs == 0 ? "" : " with \(songs) songs")"
    }

    private func held(_ kind: GroupServer.Kind, in g: Int) -> [String] {
        GroupServer.now.held(kind, in: g).map { row in
            switch kind {
            case .date: g == open ? self.row(row.words, row.hour, row.part, songs: row.songs) : "\(row.hour)"
            case .event: "\(row.words) \(row.hour)"
            case .post: row.words
            }
        }
    }

    func broken(_ kind: GroupServer.Kind) -> String? {
        for g in GroupServer.now.groups.indices where !waits(in: g) && GroupServer.now.isRead(kind, in: g) {
            // Only the open group has a feed on a screen.
            if kind == .post, g != open { continue }
            let (shows, holds) = (shown(kind, in: g).sorted(), held(kind, in: g).sorted())
            if shows != holds {
                func list(_ rows: [String]) -> String { rows.isEmpty ? "none" : rows.joined(separator: ", ") }
                return "\(GroupServer.now.groups[g].name) shows the \(kind)s \(list(shows)), the server holds \(list(holds))"
            }
        }
        return nil
    }
}
