import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// Anna's phone: the app's own store, sign-in and sync, and everything that shows her groups.
@MainActor
final class GroupsPhone {
    let store: Store, account: AccountModel, engine: SyncEngine, surfaces: Surfaces
    private let lists: AppGroupLists
    /// What the app has started and not finished.
    private var running = 0
    private var addsToHold = 0
    private var heldAdd: CheckedContinuation<Void, Never>?
    var isHoldingAdd: Bool { heldAdd != nil }

    init(in folder: URL) async {
        let shared = folder.appendingPathComponent("shared")
        try! FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        FileManager.sharedWithExtensions = shared
        store = Store(directory: folder)
        // As `AppDependencies` joins them.
        lists = AppGroupLists(reloadWidgets: {})
        lists.follow(store)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GroupsServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://groups.invalid")!, session: URLSession(configuration: config))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        surfaces = Surfaces(store, settings: UserDefaults(suiteName: "groups-\(UUID().uuidString)")!)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: await center.pendingNotificationRequests().map(\.identifier))
        center.beforeAdding = { [weak self] in await self?.hearAdd() }
        await account.signInForTest(id: "anna", name: "Anna")
        await engine.syncNow()
        store.add(Song(id: "mine-1", title: "Anna's own song", artist: "", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: true), to: .mine)
        await surfaces.calendar.turnOn()
        await rest()
    }

    private func hearAdd() async {
        guard addsToHold > 0 else { return }
        addsToHold -= 1
        if addsToHold == 0 { await withCheckedContinuation { heldAdd = $0 } }
    }

    private func start(_ work: @escaping @MainActor () async -> Void) {
        running += 1
        Task {
            await work()
            running -= 1
        }
    }

    /// Returns once only what an order holds is still on its way, with everything drawn again. A plan behind a held reminder may be waiting
    /// for it or may overtake it, and nothing says which, so it gets a second to overtake.
    func rest() async {
        surfaces.redraw()
        let start = ContinuousClock.now
        while running > (GroupsServer.now.isHolding ? 1 : 0) || lists.groups != Set(store.groups.map(\.id))
            || surfaces.planning > (isHoldingAdd ? 1 : 0) && !(isHoldingAdd && ContinuousClock.now - start > .seconds(1))
        {
            try? await Task.sleep(for: .microseconds(200))
            surfaces.redraw()
        }
        await surfaces.finishLockScreen()
    }

    func make(_ step: String, _ value: String) async {
        switch step {
        case "remind": surfaces.remind(value == "on")
        case "slow": addsToHold = Int(value)!
        case "added":
            precondition(isHoldingAdd, "no reminder waits")
            heldAdd?.resume()
            heldAdd = nil
        case "stage": surfaces.startStage()
        case "exit": surfaces.run.exit()
        case "full": FileManager.refuseNewFiles(true, in: FileManager.sharedWithExtensions!)
        case "sync": start { await self.engine.syncNow() }
        case "reopen": start { await self.account.restore() }
        case "refresh": start { await self.account.refresh() }
        case "open":
            let other = store.groups.first { !$0.isOpen }!.id
            start { await self.account.open(group: other) }
        case "leave": start { await self.account.leaveChurch(UUID(uuidString: GroupsServer.groups.first { $0.name == value }!.id)!) }
        case "out": start { await self.account.signOut(value == "erase" ? .erase : .keepSongs) }
        default: fatalError("no step is named \(step)")
        }
        await rest()
    }

    /// What the app's own pages show, one line each with the place.
    var pages: [(place: String, words: String)] {
        let songs = store.builtLibrarySongs.map(\.song)
        var all = store.groups.map { ("a group", "\($0.church.name) \($0.myPart ?? "")") }
        all += [("the open group", "\(store.churchName) \(store.teamName)")]
        all += songs.map { ("Library", "\($0.title) \($0.chordPro)") }
        all += store.builtLineupDates(now: PLClock.now).map { ("Home", "\($0.subtitle)") }
        all += store.services.map { ("a date's page", "\($0)") } + store.churchEvents.map { ("an event", $0.title) }
        all += store.feed().map { ("the feed", $0.body) }
        return all
    }
    var shown: [(place: String, words: String)] { pages + surfaces.shown }
}
