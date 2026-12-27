import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

enum Kind: String, CaseIterable {
    case song, date, event
    /// Where the server keeps them.
    var collection: String { self == .song ? "songs" : self == .date ? "sundays" : "events" }
}

/// A leader's phone: the app's own store, sign-in and sync. Each change to the new thing is made with the call its screen makes.
@MainActor
final class LeaderPhone {
    let store: Store, account: AccountModel, engine: SyncEngine
    private let kind: Kind
    /// The id the thing was made under; the store knows what it became.
    private let first: String
    private static let evening = Date(timeIntervalSince1970: 2_113_329_600)

    /// Signs in on an empty folder, or opens the app again on the folder an earlier launch left.
    init(_ kind: Kind, in folder: URL, reopening closed: LeaderPhone? = nil) async {
        self.kind = kind
        store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OneServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(token: closed == nil ? nil : "token"), baseURL: URL(string: "https://r1.invalid")!,
            session: URLSession(configuration: config))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        if let closed {
            first = closed.first
            return
        }
        await account.signInForTest(id: "Anna", name: "Anna")
        await engine.syncNow()
        switch kind {
        case .song:
            first = "typed-holy"
            store.add(Song(id: first, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: ["Public domain"], chordPro: "[D]Holy"))
        case .date: first = store.planDate(kind: .service, date: Self.evening, place: "Main hall", sets: [], assignments: [:]).id
        case .event: first = store.addGroupEvent(title: "Carols", startsAt: Self.evening, endsAt: nil, place: "", note: "")!.id
        }
    }

    private var id: String {
        switch kind {
        case .song: store.currentSongID(first)
        case .date: store.state.currentServiceID(first)
        case .event: store.state.sync?.renamedEvents[first] ?? first
        }
    }

    func edit(_ number: Int) {
        switch kind {
        case .song:
            guard var song = store.song(id), song.archived != true else { return }
            song.chordPro = "[D]Holy \(number)"
            store.saveEdited(song)
        case .date: store.updateDate(id, kind: .service, date: Self.evening, place: "Hall \(number)", sets: [])
        case .event: _ = store.updateGroupEvent(id, title: "Carols \(number)", startsAt: Self.evening, endsAt: nil, place: "", note: "")
        }
    }

    /// What makes the app refuse to send the thing itself: a person who leads no more, for a song, or a church with no team, for a date.
    func mayNotSend() {
        store.mutate { [kind] state in
            if kind == .song { state.account?.church?.role = .member } else { state.account?.teamID = nil }
        }
    }

    func maySend() {
        store.mutate {
            $0.account?.church?.role = .leader
            $0.account?.teamID = UUID(uuidString: OneServer.team)
        }
    }

    func delete() {
        switch kind {
        case .song: _ = store.removeSong(id)
        case .date: store.removeService(id)
        case .event: store.deleteGroupEvent(id)
        }
    }
}
