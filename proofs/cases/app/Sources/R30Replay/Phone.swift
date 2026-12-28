import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the replay asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One person's phone: the app's own store, sign-in and sync. Each move is made with the call its screen makes.
@MainActor
final class Phone {
    private let folder: URL, storage = MemorySessionStorage()
    private(set) var store: Store
    private var account: AccountModel, engine: SyncEngine
    /// The page a new song is being made on, with where Add to stood when it opened (SongEditorScreen.startedFor, ImportRun's target,
    /// CombineScreen.target).
    private var page: (Page, AddTarget)?
    private enum Page {
        case editor
        case review(ImportReview)
        case combine(Song, Song)
    }
    /// The app's import run (Shell).
    private var imports = ImportRunHost()
    /// The person's own songs, by id, as they were saved.
    private(set) var mine: [String: Song] = [:]
    private(set) var edited: Set<String> = []
    /// The titles of the person's own songs they deleted.
    private(set) var deleted: Set<String> = []
    /// The title of the song saved with the church picked, while they were in it.
    private(set) var churchSong: String?

    init(in folder: URL) async {
        self.folder = folder
        (store, account, engine) = Self.launch(folder, storage)
        await account.signInForTest(id: "ruth", name: "Ruth")
        await account.refreshGroups()
        await engine.syncNow()
        // Two songs of their own from before, which Combine songs is opened on.
        for title in ["First Song", "Second Song"] { keep(Self.song(title, id: store.newSongID(ccli: "", title: title)), for: .mine) }
    }

    private static func song(_ title: String, id: String) -> Song {
        Song(
            id: id, title: title, artist: "Ruth", key: "D", time: "4/4", bpm: 80,
            chordPro: "{start_of_verse: Verse 1}\n[D]A song of my [G]own\n{end_of_verse}")
    }

    private static func launch(_ folder: URL, _ storage: MemorySessionStorage) -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GroupServerLink.self]
        let account = AccountModel(store: store, storage: storage, baseURL: URL(string: "https://r30.invalid")!, session: URLSession(configuration: config))
        return (store, account, SyncEngine(store: store, account: account, clock: StoppedClock()))
    }

    var openGroup: UUID? { store.state.account?.church?.id }
    var groupCount: Int { store.groups.count }

    /// Whether the phone shows the group: nobody signed in sees none.
    func isIn(_ group: GroupServer.Group) -> Bool { store.groups.contains { $0.id.uuidString == GroupServer.id(group) } }

    /// LibraryScreen.addSong on a library, then the page opens: the song editor, an import of one file up to its review, or Combine songs.
    func open(_ move: Move) async {
        store.addTarget = [.openForChurch, .importForChurch, .combineForChurch].contains(move) ? .group(UUID(uuidString: GroupServer.id(.church))!) : .mine
        let target = store.addTarget
        switch move {
        case .startImport, .importForChurch: page = (.review(await readFile(for: target)), target)
        case .openCombine, .combineForChurch:
            let sources = ["First Song", "Second Song"].map { title in store.state.ownSongs.first { $0.title == title }! }
            page = (.combine(sources[0], sources[1]), target)
        default: page = (.editor, target)
        }
    }

    /// LibraryScreen.importFiles, until the review shows.
    private func readFile(for target: AddTarget) async -> ImportReview {
        let file = folder.appendingPathComponent("evening.cho")
        let store = store
        do {
            try "{title: \(Self.newTitle)}\n{artist: Ruth}\n{key: D}\n{start_of_verse: Verse 1}\n[D]A song from a [G]file\n{end_of_verse}".write(
                to: file, atomically: true, encoding: .utf8)
        } catch { fatalError("the file was not written: \(error)") }
        let review = await withCheckedContinuation { shown in
            imports.show = { review, picked in
                precondition(picked == target, "the import forgot its library")
                shown.resume(returning: review)
            }
            let started = imports.start(
                ImportProgress(), target: target, existing: store.songs(in:),
                work: { stop, progress in SongImport.read([file], progress: progress, isStopped: { stop.isStopped }) })
            precondition(started, "the import did not start")
        }
        precondition(review.newSongs.count == 1, "the file held no song")
        return review
    }

    private static let newTitle = "Evening Song"

    /// The page's Save: SongEditorScreen.write for a new song, ImportReviewScreen's button or CombineScreen.save.
    func save() {
        let (open, target) = page!
        page = nil
        switch open {
        case .editor: keep(Self.song(Self.newTitle, id: store.newSongID(ccli: "", title: Self.newTitle)), for: target)
        case .review(let review):
            for song in review.newSongs { keep(song, for: target) }
            imports.send(.reviewClosed)
        case .combine(let first, let second):
            let picks = [first, second].map { Store.CombinePick(songID: $0.id, sectionIndex: 0) }
            keep(Store.combined(name: Self.newTitle, first: first, second: second, picks: picks, key: first.key), for: target)
        }
    }

    private func keep(_ song: Song, for target: AddTarget) {
        guard store.add(song, to: target) else { fatalError("the song was refused") }
        // A group they are no longer in cannot take the song, so it is theirs.
        if target != .mine, isIn(.church) { churchSong = song.title } else { mine[song.id] = song }
    }

    /// A song of the church's goes with the church, whether or not the server had it yet. An ended sign-in only hides the group.
    func forgetLeftGroups() { if store.state.groups[GroupServer.id(.church)] == nil { churchSong = nil } }

    private var newSong: String? { mine.first { $0.value.title == Self.newTitle }?.key }

    /// The share panel saves a page to Mine, and the app picks the song up as it comes to the front (RootView).
    func share() {
        let song = Song(
            id: store.newSongID(ccli: "", title: "Shared Song"), title: "Shared Song", artist: "Ruth", key: "G", time: "4/4", bpm: 72,
            chordPro: "[G]A song from a [C]page")
        do { try ShareHandOff.write(SharedSongFile(song: song, target: .mine, savedAt: Date(timeIntervalSince1970: 1)), in: folder) } catch {
            fatalError("the shared song was not written: \(error)")
        }
        guard store.pickUpSharedSongs(in: folder) == 1 else { fatalError("the shared song was not picked up") }
        mine[song.id] = song
    }

    /// RemoveSongDialog on the new song.
    func delete() {
        guard let id = newSong, store.removeSong(id) == false else { fatalError("the song was not deleted") }
        mine[id] = nil
        deleted.insert(Self.newTitle)
    }

    /// The person changes the chart in the song editor, and sets their own capo, a note, a drawing and a place in their setlist on it.
    func edit() {
        guard let id = newSong, var song = store.state.customSong(id) else { return }
        song.chordPro += "\n[A]And one more line"
        store.saveEdited(song)
        store.update(id) { $0.capo = 2 }
        store.setLineNote("Breathe here", for: id, section: 0, line: 0)
        store.setInk([Self.drawing], for: id, key: "D", capo: 2, lyricsOnly: false)
        store.saveSetlist(PersonalSetlist(name: "Practice", songIDs: [id]))
        mine[id] = song
        edited.insert(id)
    }

    private static let drawing = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data([1, 2, 3]))

    /// What the person put on an edited song that the phone no longer holds.
    func missing(on id: String) -> String? {
        if store.prefs(id).capo != 2 { return "capo" }
        if store.state.lineNotes[id]?.first?.text != "Breathe here" { return "note" }
        if store.state.ink[id]?.first?.groups != [Self.drawing] { return "drawing" }
        return store.setlist.songIDs.contains(id) ? nil : "place in the setlist"
    }

    func copyToOpenGroup() {
        guard let id = newSong, let group = openGroup else { return }
        _ = store.copyToGroup(id, group: group)
    }

    func switchGroup() async {
        guard let other = store.groups.first(where: { !$0.isOpen }) else { return }
        await account.open(group: other.id)
    }

    func leave(_ group: GroupServer.Group) async { _ = await account.leaveChurch(UUID(uuidString: GroupServer.id(group))!) }

    func joinChurch() async {
        guard await account.join(code: "K7Q-4MD") else { fatalError("the church was not joined: \(account.failure ?? "")") }
    }

    /// The server ended the sign-in, and the phone hears it at its next request.
    func endSignIn() async {
        GroupServer.now.endSessions()
        await sync()
        guard store.account == nil else { fatalError("the phone still holds the sign-in") }
    }

    func sync() async {
        await account.restore()
        await engine.syncNow()
    }

    func relaunch() async {
        (store, account, engine) = Self.launch(folder, storage)
        imports = ImportRunHost()
        await sync()
    }

    func signIn() async {
        await account.signInForTest(id: "ruth", name: "Ruth")
        await account.refreshGroups()
        await engine.syncNow()
    }
}
