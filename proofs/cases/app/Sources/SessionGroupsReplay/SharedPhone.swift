import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// The one phone: the app's own store, sign-in and sync, with the calls the screens make.
@MainActor
final class SharedPhone {
    let folder: URL
    let store: Store, account: AccountModel, engine: SyncEngine
    static let own = "Anna's own song"

    init(in folder: URL) {
        self.folder = folder
        store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SharedServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://sessions.invalid")!, session: URLSession(configuration: config))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
    }

    var person: String? { account.isSignedIn ? store.account?.user.displayName : nil }

    func signIn(_ name: String) async {
        await account.signInForTest(id: name, name: name)
        precondition(person == name, "\(name) could not sign in: \(account.failure ?? "")")
    }

    /// Anna uses her groups: she saves a song of the open one and has it sent, saves it again, writes in the feed and notes that she is away.
    func use() async {
        let group = SharedServer.groups.first { $0.id == store.account!.church!.id.uuidString }!
        store.add(Song(id: "mine-1", title: Self.own, artist: "", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: true), to: .mine)
        for title in ["Holy, Anna's words", "Holy, Anna's later words"] {
            let song = store.song(group.song)!
            var draft = SongEditorDraft(song: song)
            draft.title = "\(title) read-by-anna"
            store.saveFromEditor(draft.song(existing: song, id: song.id), openedOn: store.editorOpening(song))
            if title.hasSuffix("Anna's words") { await engine.syncNow() }
        }
        store.post(.post, body: "Who brings coffee? read-by-anna")
        store.addAway(AwayRange(startsOn: "2036-12-01", endsOn: "2036-12-02"))
    }

    /// What a screen or a round starts, by name.
    func start(_ what: String) async {
        switch what {
        case "sync": await engine.syncNow()
        case "reopen": await account.restore()
        case "refresh": await account.refresh()
        case "open": await account.open(group: store.groups.first { !$0.isOpen }!.id)
        case "join": await account.join(code: "CHOIR234")
        case "leave": await account.leaveChurch()
        default: fatalError("no work is named \(what)")
        }
    }

    /// Every word on the phone's disk of what a group's songs, dates and feed hold, as the file and the text around it.
    var kept: String? {
        for file in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)!.compactMap({ $0 as? URL }) {
            guard let text = try? String(contentsOf: file, encoding: .utf8), let found = text.firstRange(of: "read-by-") else { continue }
            let before = text[..<found.lowerBound].suffix(60), key = text[..<found.lowerBound].matches(of: /"([a-zA-Z]+)":/).map { String($0.1) }
            let top = Self.topKey(of: "read-by-", in: text) ?? key.last ?? ""
            return "\(file.lastPathComponent) holds under \(top): \(before)\(text[found])"
        }
        return nil
    }
    private static func topKey(of words: String, in text: String) -> String? {
        guard let all = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return nil }
        return all.filter { "\($0.value)".contains(words) }.keys.sorted().joined(separator: ", ")
    }

    /// What the screens show the person signed in now, one line each with the place it shows.
    var shown: [(place: String, words: String)] {
        let songs = store.builtLibrarySongs.map(\.song)
        let dates = store.builtLineupDates(now: Date(timeIntervalSince1970: 1_793_000_000))
        var all = store.groups.map { ("a group", "\($0.church.name) \($0.myPart ?? "")") }
        all += [("the open group", "\(store.churchName) \(store.teamName)")]
        all += songs.map { ("a song", "\($0.title) \($0.chordPro)") }
        all += dates.map { ("a date", "\($0.subtitle)") }
        all += store.services.map { ("a date's page", "\($0)") } + store.churchEvents.map { ("an event", $0.title) }
        all += store.feed().map { ("the feed", $0.body) }
        for song in songs {
            all += store.revisions(of: song.id).map { ("a song's Versions", "\($0.song.title) \($0.song.chordPro)") }
            all += store.shownLineNotes(song.id).map { ("a note on a song", $0.text) }
            if store.prefs(song.id).capo != 0 { all.append(("a song's capo", "read-by-\(SharedServer.capo.first { $1 == store.prefs(song.id).capo }?.key ?? "?")")) }
        }
        all += store.myAway.map { ("away dates", "read-by-anna \($0)") }
        return all
    }
}
