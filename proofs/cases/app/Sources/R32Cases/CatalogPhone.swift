import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// Ruth's phone: the app's own store, sign-in, feature switches and sync. Each change is made with the call its screen makes.
@MainActor
final class CatalogPhone {
    let store: Store, account: AccountModel, engine: SyncEngine, appStatus: AppStatusModel

    init(host: String, in folder: URL) async {
        store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GroupsServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://\(host)")!, session: URLSession(configuration: config))
        appStatus = AppStatusModel(account: account, defaults: UserDefaults(suiteName: host)!)
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        // As `AppDependencies` wires it.
        engine.catalogSwitch = { [weak appStatus] in appStatus?.isEnabled(SongLicence.switchKey, in: $0) ?? false }
        await account.signInForTest(id: "ruth", name: "Ruth")
        precondition(store.groups.count == 3, "Ruth could not sign in: \(account.failure ?? "")")
    }

    private var date: String? {
        GroupsServer.groups.first { $0.id == store.account?.church?.id.uuidString }.map(\.date)
    }

    /// `RootView`, as the person comes back to the app.
    func refresh() async {
        await appStatus.refresh()
        await engine.syncNow()
    }

    func open(_ group: String) async {
        guard let id = store.groups.first(where: { $0.church.name.hasPrefix(group) })?.id else { return }
        await account.open(group: id)
    }

    func leave() async { if store.account?.church != nil { await account.leaveChurch() } }

    /// `LineupEditorScreen`: Add from library offers what the picker lists, and a tap puts it at the end of the setlist.
    func add(_ song: String) async {
        guard let date, offered.contains(song), let id = store.setlistSongID(for: GroupsServer.songs[song]!) else { return }
        var lineup = store.lineup(for: date)
        lineup.entries.append(LineupEntry(songID: id))
        store.saveLineup(lineup, for: date)
        await engine.syncLight()
    }

    func drop(_ song: String) async {
        guard let date, store.lineup(for: date).songIDs.contains(GroupsServer.songs[song]!) else { return }
        var lineup = store.lineup(for: date)
        lineup.entries.removeAll { $0.songID == GroupsServer.songs[song]! }
        store.saveLineup(lineup, for: date)
        await engine.syncLight()
    }

    private func letters(_ ids: some Sequence<String>) -> [String] { ids.compactMap(GroupsServer.letter(of:)).sorted() }

    /// What Library lists, in All, in its Catalog and in a search, which must agree.
    private var listed: [String] {
        let library = store.library
        let all = letters(library.songs(in: "All").map(\.song.id))
        precondition(all == letters(library.songs(in: "Catalog").map(\.song.id)), "All and Catalog list other songs")
        precondition(all == letters(library.rows(in: .library("All"), query: "Anthem").ids), "a search finds other songs than All lists")
        let hasCatalog = store.libraryEntries.contains { $0.kind == .catalog }
        // A licence that ended between the two reads makes them differ: the case is then late, and is played again.
        let ended = library.until.map { $0 <= .now } ?? false
        precondition(ended || all.isEmpty != hasCatalog, "Library has a Catalog with no song, or none with one")
        return all
    }

    /// What Add from library lists for the open group's date.
    private var offered: [String] {
        guard let date else { return [] }
        return letters(store.library.rows(in: .setlist(besides: Set(store.lineup(for: date).songIDs)), query: "").ids)
    }

    private var played: [String] { date.map { letters(store.lineupSongs(for: $0).map(\.id)) } ?? [] }

    var shows: String {
        func text(_ songs: [String]) -> String { songs.isEmpty ? "-" : songs.joined(separator: ",") }
        return "library \(text(listed)) | add \(text(offered)) | date \(text(played))"
    }
}
