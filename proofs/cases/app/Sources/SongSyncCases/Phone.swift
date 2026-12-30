import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// One leader's phone: the app's own store, sign-in and sync. Each change is made with the call its screen makes, and `last` and `Shown` keep
/// what the rules speak of apart from what the app keeps.
@MainActor
final class Phone {
    let name: String
    private let folder: URL
    /// The sign-in the phone keeps while the app is closed.
    private let signIn = MemorySessionStorage()
    private(set) var store: Store, account: AccountModel, engine: SyncEngine
    private var editor: (opening: SongEditorOpening, draft: SongEditorDraft, existing: Song)?
    private var chart: ChartEditSession?
    /// The song as the open Song order sheet read it.
    private var sheet: Song?
    /// The last words this leader saved that are not settled yet: not on the server, not let go and not refused.
    private(set) var last: Words?
    /// The library each new song was saved for, and its words.
    private var made: [(library: Library, words: Words)] = []
    /// The import review that is open: the song it read and the library it was opened for.
    private var review: (song: Song, library: Library)?

    init(_ name: String, in folder: URL) async {
        self.name = name
        self.folder = folder.appendingPathComponent(name)
        (store, account, engine) = Self.app(at: self.folder, signIn)
        await account.signInForTest(id: name, name: name)
        await engine.syncNow()
        precondition(song != nil, "\(name)'s phone read no song")
    }

    private static func app(at folder: URL, _ signIn: MemorySessionStorage) -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ChurchServerLink.self]
        let account = AccountModel(
            store: store, storage: signIn, baseURL: URL(string: "https://songsync.invalid")!, session: URLSession(configuration: config))
        return (store, account, SyncEngine(store: store, account: account, clock: StoppedClock()))
    }

    private let id = ChurchServer.song
    /// Church's rows while an ended sign-in hides them from every screen: the rules hold for what they keep, too.
    private var hidden: GroupRows? { store.account == nil ? store.state.groups[ChurchServer.church]?.rows : nil }
    /// The song as the library lists it; nil once it is gone or out of the library.
    var song: Song? { (hidden?.songs ?? store.songs).first { $0.id == id } }
    var question: SongConflict? { (hidden?.sync ?? store.state.sync)?.conflicts.first { $0.id == id } }
    var waits: Bool {
        let outbox = hidden?.sync?.outbox ?? store.outbox
        return outbox.contains(.song(id)) || outbox.contains(.removeSong(id))
    }

    private func saved(_ words: Words, builtOn base: Words) {
        last = words
        Shown.saved(words, by: name, on: base)
    }

    func make(_ change: String, _ value: String) async {
        switch change {
        case "sync": await engine.syncNow()
        // A finds out that they lead Hope too; Church stays open.
        case "joins":
            await account.refreshGroups()
            await engine.syncNow()
            precondition(store.groups.count == 2 && store.churchName == "Church", "\(name)'s phone does not hold both churches")
        // The server ends the sign-in, which hides the churches until the same person signs in again.
        case "signedout": account.signOut()
        case "signsin":
            await account.signInForTest(id: name, name: name)
            await account.refreshGroups()
        case "restart":
            (store, account, engine) = Self.app(at: folder, signIn)
            (editor, chart, sheet, review) = (nil, nil, nil, nil)
            await account.restore()
        default: edit(change, value)
        }
    }

    /// What a person does on their screen, with no wait: it can also happen while a request is on its way.
    func edit(_ change: String, _ value: String) {
        switch change {
        // The song editor (SongEditorScreen.seed, save and write). Its page goes when the server ends the sign-in, and Save is then the
        // question's (HeldDraft.left), which adds a removed song again as a new one.
        case "open": editor = song.map { (store.editorOpening($0), SongEditorDraft(song: $0), $0) }
        case "title": editor!.draft.title = value
        case "tempo": editor!.draft.bpm = Int(value)!
        case "words": editor!.draft.text = editor!.draft.text.replacingOccurrences(of: "[D]", with: "[\(value)]")
        case "save":
            let (opening, draft, existing) = editor!
            editor = nil
            let mine = draft.song(existing: song ?? existing, id: id)
            guard store.account == nil else {
                saved(Words(mine), builtOn: Words(opening.song))
                return store.saveFromEditor(mine, openedOn: opening)
            }
            if store.savesAsNew(opening) { made.append((.church, Words(mine))) } else { saved(Words(mine), builtOn: Words(opening.song)) }
            store.saveHeld(draft, openedOn: opening)
        // Edit chart, for everyone (SongClick.startEditing, SongPageSheets and SongPageModel.save).
        case "chart": chart = ChartEditSession(song: store.song(id)!, marks: [], scope: .all, base: store.songVersion(id))
        case "chord":
            precondition(chart!.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", offset: 0), to: value))
        case "savechart":
            saved(Words(chart!.song), builtOn: Words(chart!.saved.song))
            _ = store.saveChart(&chart!, openedIn: Library.church.group)
        // The song page's own saves, each made on the song as it shows.
        case "teamtempo": direct { store.saveTeamTempo(Int(value)!, for: id, from: .library) }
        case "order":
            direct { precondition(store.saveSongOrder(order(value), for: id, openedOn: song!.chart)) }
        // The Song order sheet, kept open (SongOrderSheet and SongPageSheets).
        case "ordersheet": sheet = song
        case "saveorder":
            let opened = sheet!
            let now = store.song(id)!
            sheet = nil
            // The save keeps the rest of the chart as it is now, so only an order it was not opened on is one this leader was not shown.
            let base = now.chart.order == opened.chart.order ? now : opened
            if store.saveSongOrder(order(value), for: id, openedOn: opened.chart) { saved(Words(store.song(id)!), builtOn: Words(base)) }
        case "remove":
            _ = store.removeSong(id)
            last = nil
        // "Your version or theirs".
        case "mine":
            let asked = question!
            Shown.picked(Words(asked.mine), over: Words(asked.theirs))
            if asked.state == .songGone { last = nil }
            store.resolve(asked, choosing: .mine)
        case "theirs":
            let asked = question!
            if last == Words(asked.mine) { last = nil }
            store.resolve(asked, choosing: .theirs)
        // A church opens (Store.open), and a sheet named Evening is imported for a library, shared or typed into it, as "D>hope": the import's review
        // is a page, so its Save is a step of its own (LibraryScreen.importFiles, ImportReviewScreen, SongEditorScreen.write).
        case "opens": store.open(group: Library(rawValue: value)!.group!)
        case "import":
            let (song, library) = evening(value)
            precondition(SongImport.review([song], existing: store.songs(in: library.target)).alreadyCount == 0, "the library already holds the sheet")
            review = (song.song!, library)
        case "saveimport":
            let (song, library) = review!
            review = nil
            made.append((library, Words(song)))
            precondition(store.add(song, to: library.target))
        // A page saved in the share panel for a library, added when the app is in front again (RootView), over a review that is open.
        case "share":
            let (page, library) = evening(value)
            made.append((library, Words(page.song!)))
            let shared = SharedSongFile(song: page.song!, target: library.group.map { .group($0) } ?? .mine, savedAt: Date(timeIntervalSince1970: 0))
            do { try ShareHandOff.write(shared, in: folder) } catch { fatalError("the shared page was not written: \(error)") }
            precondition(store.pickUpSharedSongs(in: folder) == 1, "the shared page was not added")
        case "type":
            let (typed, library) = evening(value)
            var song = typed.song!
            song.id = store.newSongID(ccli: nil, title: song.title)
            made.append((library, Words(song)))
            store.addTarget = library.target
            store.saveEdited(song)
        // Dates, setlists and events.
        case "place":
            let date = store.service(ChurchServer.date)!
            store.updateDate(date.id, kind: date.kind, date: date.date, place: value, sets: date.sets)
        case "time":
            let date = store.service(ChurchServer.date)!
            let time = ISO8601DateFormatter().date(from: "2036-11-08T\(value):00:00Z")!
            store.updateDate(date.id, kind: date.kind, date: time, place: date.place, sets: date.sets)
        case "role":
            let part = value.split(separator: ">").map(String.init)
            let date = store.service(ChurchServer.date)!
            store.assign(date.assignments.merging([part[0]: .account(UUID(uuidString: ChurchServer.people[part[1]]!)!)]) { $1 }, to: date.id)
        case "roles": store.setParts(value.split(separator: "+").map(String.init))
        case "setlist":
            var lineup = store.lineup(for: ChurchServer.date)
            lineup.entries = value.split(separator: "+").map { LineupEntry(songID: $0 == "Holy" ? ChurchServer.song : ChurchServer.other) }
            store.saveLineup(lineup, for: ChurchServer.date)
        case "event":
            let event = store.churchEvent(ChurchServer.event)!
            precondition(store.updateGroupEvent(event.id, title: value, startsAt: event.startsAt, endsAt: event.endsAt, place: event.place, note: event.note))
        default: fatalError("no change is named \(change)")
        }
    }

    private func evening(_ value: String) -> (ImportCandidate, Library) {
        let part = value.split(separator: ">").map(String.init)
        let text = "{title: Evening}\n{key: D}\n{tempo: 80}\n\n[\(part[0])]Evening [G]comes"
        return (SongImport.textCandidate(url: URL(fileURLWithPath: "/evening.cho"), kind: .chordPro, text: text, emptyProblem: ""), Library(rawValue: part[1])!)
    }

    private func order(_ value: String) -> [String] { value.replacingOccurrences(of: "_", with: " ").split(separator: "+").map(String.init) }

    /// The words are read back after the save, so a save that did nothing or the wrong thing is caught by the order's ending, not by R2 here.
    private func direct(_ save: () -> Void) {
        let base = Words(song!)
        save()
        saved(Words(song!), builtOn: base)
    }

    /// The server took these words.
    func settled(_ words: Words) { if last == words { last = nil } }
    /// The server refused these words for good, which settles them only once the app says so.
    func refused(_ words: Words) { if store.lastRefusal != nil { settled(words) } }

    var broken: String? {
        if let last {
            let stays = song.map(Words.init) == last && waits || question.map { Words($0.mine) } == last
            if !stays { return "R2: \(name)'s last words (\(last)) are neither on their phone waiting to go nor in the question" }
        }
        let server = ChurchServer.now
        for (library, words) in made {
            let rows = library.group.map { store.state.groups[$0.uuidString]?.rows.songs ?? [] } ?? store.state.ownSongs
            let waiting = library.group.flatMap { store.state.groups[$0.uuidString]?.rows.sync?.outbox }
            let here = rows.contains { Words($0) == words && (library == .mine || waiting?.contains(.song($0.id)) == true) }
            if !here, library.group.map({ server.added(to: $0.uuidString).contains(words) }) != true {
                return "R2: \(name)'s new song (\(words)) for \(library) is neither on their phone waiting to go nor on the server"
            }
        }
        // The song is Church's, so what the phone shows of it is read while Church is open.
        if store.churchName == "Church", !waits, question == nil, server.readUpTo[name] == server.changes, song.map(Words.init) != server.held {
            let shown = song.map { "\(Words($0))" } ?? "no song"
            return "R5: \(name) has nothing to send and shows \(shown), the server holds \(server.held.map { "\($0)" } ?? "none")"
        }
        return nil
    }

    var shows: String {
        // With two churches the phone's songs are named by library, since only the open one's are listed.
        if store.groups.count == 2 {
            return Library.allCases.map { library in
                let rows = library.group.map { store.state.groups[$0.uuidString]!.rows.songs } ?? store.state.ownSongs
                let new = rows.filter { $0.id != id && $0.id != ChurchServer.other }.map { "\(Words($0))" }.sorted()
                return "\(library) \(new.isEmpty ? "nothing new" : new.joined(separator: " + "))"
            }.joined(separator: ", ")
        }
        let page = store.service(ChurchServer.date)!
        let setlist = store.lineup(for: ChurchServer.date).entries.compactMap { store.song($0.songID)?.title }.joined(separator: "+")
        let added = store.songs.filter { $0.id != id && $0.id != ChurchServer.other && !$0.starter }.map { "new \(Words($0))" }
        let hour = String(APIClient.iso(page.date).dropFirst(11).prefix(2))
        let roles = page.assignments.map { role, who in
            "\(role)>\(ChurchServer.people.first { UUID(uuidString: $0.value) == who.account }?.key ?? "nobody")"
        }.sorted()
        let pages = Pages.shown(
            place: page.place, hour: hour, roles: roles, setlist: setlist, event: store.churchEvent(ChurchServer.event)!.title, list: store.parts)
        return
            ([song.map { "\(Words($0))" } ?? "no song"] + added + pages + (waits ? ["waits"] : [])
            + (question.map { ["asks \(Words($0.mine)) or \($0.state == .songGone ? "gone" : "\(Words($0.theirs))")"] } ?? [])).joined(separator: ", ")
    }
}

/// The date, its setlist, the event and the church's roles as an ending names them: only what a leader changed.
enum Pages {
    static func shown(place: String, hour: String, roles: [String], setlist: String, event: String, list: [String]) -> [String] {
        [place, hour == "09" ? "" : "at \(hour)", roles.joined(separator: "+"), setlist, event == "Picnic" ? "" : event]
            .filter { !$0.isEmpty } + (list == ["Keys", "Drums"] ? [] : ["roles \(list.joined(separator: "+"))"])
    }
}

/// Where A can put a new song.
@MainActor
enum Library: String, CaseIterable {
    case church, hope, mine
    var group: UUID? { self == .mine ? nil : UUID(uuidString: self == .church ? ChurchServer.church : ChurchServer.hope) }
    var target: AddTarget { group.map { .group($0) } ?? .mine }
}

/// Which words each saved version was made with in view, and who saved it: kept by the replay, never read from the app.
@MainActor
enum Shown {
    static var by: [Words: String] = [:]
    static var behind: [Words: Set<Words>] = [:]

    static func saved(_ words: Words, by name: String, on base: Words) {
        by[words] = name
        behind[words, default: []].formUnion(behind[base, default: []].union([base]))
    }
    static func picked(_ mine: Words, over theirs: Words) { behind[mine, default: []].formUnion(behind[theirs, default: []].union([theirs])) }

    static func broken(_ save: (who: String, before: Words, after: Words)) -> String? {
        guard let author = by[save.before], author != save.who, save.before != save.after, !behind[save.after, default: []].contains(save.before) else {
            return nil
        }
        return "R3: \(save.who)'s save (\(save.after)) replaced \(author)'s (\(save.before)), which \(save.who) was not shown"
    }
}
