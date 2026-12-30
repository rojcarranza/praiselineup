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
    /// She has a song of her own too, with a capo and a saved version. Her settings on the group's song and on a starter song, a drawing and a note came with the read.
    /// She turns the Songbook on while her account cannot hear of it.
    func use() async {
        SharedServer.now.takesNoAccountChange = true
        await account.setStarterSongs(true)
        SharedServer.now.takesNoAccountChange = false
        let group = SharedServer.groups.first { $0.id == store.account!.church!.id.uuidString }!
        store.add(Song(id: "mine-1", title: Self.own, artist: "", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: true), to: .mine)
        store.update("mine-1") { $0.capo = SharedServer.capo["anna"]! }
        var mine = SongEditorDraft(song: store.song("mine-1")!)
        mine.title = "\(Self.own), again"
        store.saveFromEditor(mine.song(existing: store.song("mine-1"), id: "mine-1"), openedOn: store.editorOpening(store.song("mine-1")!))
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

    /// What the phone's disk holds with one of these words in it, as the file, the part of it and the text around the word.
    func kept(_ words: [String]) -> String? {
        for file in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)!.compactMap({ $0 as? URL }) {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for word in words {
                guard let found = text.firstRange(of: word) else { continue }
                let parts = (try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) ?? [:]
                let holding = parts.filter { "\($0.value)".contains(word) }.keys.sorted().joined(separator: ", ")
                return "\(file.lastPathComponent) holds under \(holding): \(text[..<found.lowerBound].suffix(60))\(text[found])"
            }
        }
        return nil
    }

    /// Whether what Anna made of songs that are no group's is here: the capo on her own song and on the starter song, and her song's versions.
    var hasOwnThings: Bool {
        ["mine-1", SharedServer.starter].allSatisfy { store.prefs($0).capo == SharedServer.capo["anna"] } && !store.revisions(of: "mine-1").isEmpty
    }

    /// How many versions Anna saved of a group's song the screens show.
    var groupVersions: Int { shown.filter { $0.place == "a song's Versions" && $0.words.contains("read-by-anna") }.count }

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
            all += store.inkLayers(song.id).map { _ in ("a drawing on a song", "read-by-anna") }
        }
        for id in SharedServer.groups.map(\.song) + [SharedServer.starter] where store.prefs(id).capo != 0 {
            all.append(("a song's capo", "read-by-\(SharedServer.capo.first { $1 == store.prefs(id).capo }?.key ?? "?")"))
        }
        all += store.myAway.map { ("away dates", "read-by-anna \($0)") }
        return all
    }
}
