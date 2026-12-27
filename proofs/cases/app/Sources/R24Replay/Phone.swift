import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the replay asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// The lyrics and tempo services as one phone reaches them: they answer when the replay says so.
@MainActor
final class Services {
    private var waiting: CheckedContinuation<Void, Never>?
    var asked: Bool { waiting != nil }

    func lyrics() async -> TimedLyrics {
        await withCheckedContinuation { waiting = $0 }
        return TimedLyrics(lrc: Hymn.lrc)!
    }

    func answer() {
        waiting?.resume()
        waiting = nil
    }
}

/// One leader's phone: the app's own store, sign-in, sync and chord timer. Each move is made with the call its screen makes.
@MainActor
final class Phone {
    let store: Store
    private let account: AccountModel, engine: SyncEngine, services = Services()
    private let timer: ChordTimer
    /// The Song order sheet while it is open: the order it shows, the chart it opened on and whether a recording sings the order.
    private var sheet: (draft: SongOrderDraft, chart: ChordProSong, fromRecording: Bool)?
    /// The last order this person saved.
    private(set) var savedOrder: [String]?

    /// `timings` is the file this phone keeps its timings in, one of its own by default.
    init(_ name: String, in folder: URL, timings: URL? = nil) async {
        store = Store(directory: folder.appendingPathComponent(name))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TeamServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://r24.invalid")!, session: URLSession(configuration: config))
        timer = ChordTimer(
            store: ChordTimingStore(file: timings ?? folder.appendingPathComponent("\(name)-timings.json")),
            lyrics: { [services] _ in await services.lyrics() },
            tempo: { _ in 117.8 })
        await account.signInForTest(id: name, name: name)
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        await engine.syncNow()
    }

    var song: Song { store.song(TeamServer.song)! }

    /// How the song page reads the song.
    private var page: SongContext {
        let settings = SongSettings(drums: false, chords: true, smallestTextSize: 12, showSongOrder: true, lastEditScope: .all, rememberEditScope: { _ in })
        return SongContext(store: store, settings: settings, timer: timer, setlist: nil, edit: nil, drawing: false, listenClosed: true)
    }

    /// Whether the page shows a timing the phone worked out, its beats and the recording's order written in, for the chart as it is now.
    var showsTiming: Bool {
        guard case .timed? = page.timingOutcome(song) else { return false }
        return page.timedChart(song).sections.contains { $0.lines.contains { $0.beats != nil } }
    }

    // MARK: The moves

    /// SongPageHooks.wantTiming, and RootView.timeLineupAhead for a song on the next date.
    func want() async {
        timer.want(song, pick: TimingPick(recording: .init(title: Hymn.title, artist: Hymn.artist, duration: 200), id: "apple:1"), priority: .shown)
        // The timer asks the services in a task of its own.
        for _ in 0..<1000 where !services.asked && timer.outcome(for: song) == nil { await Task.yield() }
    }

    func answer() async {
        services.answer()
        await timer.settled()
    }

    /// SongPageSheets, `.order`.
    func openOrder() {
        let song = song
        let timed = page.timedChart(song)
        let opening = SongOrder.opening(saved: song.chart, timed: timed)
        sheet = (SongOrderDraft(saved: opening.order, written: SongOrder.written(song.chart.sections)), song.chart, opening.fromRecording)
    }

    /// SongOrderSheet's Save, which needs a change: the person has the chorus played once more.
    func saveOrder() {
        guard var (draft, opened, fromRecording) = sheet else { fatalError("no sheet is open") }
        draft.add("Chorus")
        sheet = nil
        savedOrder = draft.order
        guard store.saveSongOrder(draft.order, for: song.id, openedOn: opened, overRecording: fromRecording) else { fatalError("the order was refused") }
    }

    /// Edit chart for everyone (SongClick.startEditing and Store.saveChart): the first chord becomes another.
    func editChart() {
        guard page.canEditTeam(song) else { fatalError("this person may not change the chart") }
        var edit = ChartEditSession(song: song, marks: [], scope: .all, base: store.state.sync?.songVersions[song.id])
        let chord = edit.song.chart.chords[0]
        edit.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: chord, offset: 0), to: "Bm")
        guard case .saved = store.saveChart(&edit) else { fatalError("the chart was not saved") }
    }

    /// Save for team, from the Library.
    func editTempo() { store.saveTeamTempo(119, for: song.id, from: .library) }

    func sync() async { await engine.syncNow() }

    /// "The song changed on the server": the person keeps their own version.
    func keepMine() {
        for conflict in store.conflicts { store.resolve(conflict, choosing: .mine) }
    }
}
