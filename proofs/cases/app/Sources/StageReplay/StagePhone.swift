import Domain
import Foundation
import UserNotifications

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// Anna's phone: the app's own store, sign-in, sync, push and stage run, joined as `RootView` joins them.
@MainActor
final class StagePhone {
    private let folder: URL
    /// The sign-in the phone keeps while the app is closed.
    private let signIn = MemorySessionStorage()
    private var store: Store, account: AccountModel, engine: SyncEngine
    private var run = StageRun()
    private var push = PushModel()
    private var alert = QuestionAlert()
    /// Before the dates here, so Home lists them all.
    private static let today = Date(timeIntervalSince1970: 1_793_000_000)

    init(in folder: URL) async {
        self.folder = folder
        (store, account, engine) = Self.app(at: folder, signIn)
        await account.signInForTest(id: "anna", name: "anna")
        precondition(store.account?.church != nil, "Anna could not sign in: \(account.failure ?? "")")
        // The order starts with the choir open, whichever group the sign-in opened.
        if store.account!.church!.name != "choir" { store.open(group: id(of: "choir")) }
    }

    private static func app(at folder: URL, _ signIn: MemorySessionStorage) -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StageServerLink.self]
        let account = AccountModel(store: store, storage: signIn, baseURL: URL(string: "https://stage.invalid")!, session: URLSession(configuration: config))
        return (store, account, SyncEngine(store: store, account: account, clock: StoppedClock()))
    }

    private func id(of group: String) -> UUID { UUID(uuidString: StageServer.now.groups[StageServer.now.index(group)].id)! }
    private var openName: String { store.account!.church!.name }

    /// The dates Home lists for a group, soonest first.
    func listed(_ group: String) -> [LineupDate] { store.builtLineupDates(now: Self.today).filter { $0.group.church.name == group } }

    func round(full: Bool) async {
        if full { await engine.syncNow() } else { await engine.syncLight() }
        lineupMayHaveChanged()
    }
    func open(_ group: String) {
        store.open(group: id(of: group))
        drawQuestion()
    }
    func reopen() async {
        (store, account, engine) = Self.app(at: folder, signIn)
        (run, push, alert) = (StageRun(), PushModel(), QuestionAlert())
        await account.restore()
        drawQuestion()
    }

    /// Start stage mode on Home's card, or on the date's page (`LineupScreen.nextCard`, `RootView.startStage`).
    func start(_ date: LineupDate) -> StageRun.Answer {
        store.open(group: date.group.id)
        let id = date.date.id
        let songs = store.identity == nil ? [] : store.stageSongs(on: id).map(\.id)
        let answer = run.start(dateID: id, songIDs: songs, firstRun: store.identity == nil, practice: store.isPassedDate(id))
        push.holdsStage = run.isPlaying
        if run.isPlaying { alert.setOpens() }
        drawQuestion()
        return answer
    }
    func exit() {
        run.exit()
        push.holdsStage = run.isPlaying
        drawQuestion()
    }
    /// The run follows its date's songs (`StageRunHost`).
    private func lineupMayHaveChanged() {
        if let play = run.play { run.lineupChanged(store.stageSongs(on: play.dateID).map(\.id)) }
        drawQuestion()
    }
    /// What `SongConflictAlert` asks iOS for, and what iOS then does to a set.
    private func drawQuestion() {
        guard alert.isWanted(store.conflictToAsk(duringSet: run.isPlaying) != nil), run.isPlaying else { return }
        run.exit()
        push.holdsStage = run.isPlaying
    }

    var isPlaying: Bool { run.isPlaying }
    /// The titles stage mode draws, as `StageRunHost` hands them to `StageView`.
    var charts: [String] {
        guard let play = run.play else { return [] }
        return StageRun.songs(for: play.songIDs, lineup: store.stageSongs(on: play.dateID), library: store.song).filter { !$0.chordPro.isEmpty }.map(\.title)
    }

    /// Anna saves the open group's song in the editor.
    func saveSong() {
        let song = store.song(StageServer.now.groups[StageServer.now.index(openName)].song)!
        var draft = SongEditorDraft(song: song)
        draft.title = "Holy, Anna's words"
        store.saveFromEditor(draft.song(existing: song, id: song.id), openedOn: store.editorOpening(song))
    }
    /// The question the store holds, on the screen or not.
    var question: String? { store.conflicts.first.map { "the question about \($0.mine.title)" } }
    var asks: Bool { alert.isShown }
    func answer() {
        precondition(alert.isShown, "no question is on the screen")
        store.resolve(store.conflicts.first!, choosing: .theirs)
        drawQuestion()
    }

    /// What the app lets a notification of this kind show or sound while it is in front.
    func arrives(_ kind: String) -> Bool { !push.present(userInfo: ["kind": kind]).isEmpty }
}

/// Stands in for iOS, which shows the alert or the stage mode cover and never both, as an iPhone simulator with iOS 27.3 did (#1591): an alert
/// appears when it becomes wanted, a set that opens puts it away, and it stays away while it is wanted without a break. The last is the worst
/// that was seen: in most tries iOS brought the alert back after the set.
struct QuestionAlert {
    private var wanted = false
    private(set) var isShown = false

    /// True when the alert appears now.
    mutating func isWanted(_ now: Bool) -> Bool {
        let appears = now && !wanted
        if appears { isShown = true } else if !now { isShown = false }
        wanted = now
        return appears
    }
    mutating func setOpens() { isShown = false }
}
