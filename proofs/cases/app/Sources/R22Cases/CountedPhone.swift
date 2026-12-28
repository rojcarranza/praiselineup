import Domain
import Foundation

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the case asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// The phone: the app's own store, sign-in, sync and analytics. Each count is made with the call its screen makes.
@MainActor
final class CountedPhone {
    private let server = WordsServer()
    private let store: Store, account: AccountModel, engine: SyncEngine
    private var screen = AnalyticsScreen.sunday
    private var wasSignedIn = false

    init(in folder: URL) {
        WordsServer.now = server
        store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [WordsServerLink.self]
        account = AccountModel(
            store: store, storage: MemorySessionStorage(), baseURL: URL(string: "https://words.invalid")!, session: URLSession(configuration: config))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        // As `AppDependencies` wires them, with the one line of `DeviceErase` about analytics. R23's cases run that erase whole.
        SessionMirror.shared.set(account.isSignedIn)
        store.onWiped = { Analytics.shared.forgetInstall() }
        Analytics.shared.forgetInstall()
        store.startJustMe()
        SignalService.startCase()
    }

    func make(_ step: [String]) async {
        let words = step.dropFirst().joined(separator: " ")
        let group = store.account?.church?.id.uuidString
        switch step[0] {
        case "in":
            guard !account.isSignedIn else { return }
            let name = step.dropFirst(2).joined(separator: " ")
            await account.signInForTest(id: step[1], name: name)
            precondition(account.isSignedIn && store.account?.user.displayName == name, "\(name) could not sign in: \(account.failure ?? "")")
            followSignIn()
            await engine.syncNow()
        case "out":
            guard account.isSignedIn else { return }
            await account.signOut(words == "keep" ? .keepSongs : .erase)
            followSignIn()
        case "end":
            guard account.isSignedIn else { return }
            server.endSignIns()
            await account.restore()
            precondition(!account.isSignedIn, "the server's refusal did not end the sign-in")
            followSignIn()
        case "startover":
            guard !account.isSignedIn else { return }
            store.wipe()
            goHome()
        case "open":
            guard account.isSignedIn, let id = store.groups.first(where: { $0.id.uuidString == WordsServer.groups[words]!.id })?.id else { return }
            await account.open(group: id)
            await engine.syncNow()
            precondition(store.account?.church?.id == id, "group \(words) did not open")
        case "group":
            guard group != nil else { return }
            await account.renameGroup(to: words)
            precondition(store.churchName == words, "the group is not named \(words)")
        case "song":
            if let group {
                server.songs[group, default: []].append(words)
                await engine.syncNow()
            } else {
                store.add(Song(id: "mine-\(UUID().uuidString)", title: words, artist: "", key: "C", time: "4/4", bpm: 70, chordPro: "[C]La", own: true), to: .mine)
            }
            precondition(store.songs.contains { $0.title == words }, "the phone has no song \(words)")
        case "post":
            guard let group else { return }
            server.posts[group, default: []].append(words)
            await engine.syncNow()
            precondition(store.feed().contains { $0.body == words }, "the phone has no post \(words)")
        case "note":
            let song = store.songs.last?.id ?? "all-hail"
            store.setLineNote(words, for: song, section: 0, line: 0)
            precondition(store.lineNotes(song).contains { $0.text == words }, "the phone has no note \(words)")
        case "date":
            guard let group else { return }
            server.dates[group, default: []].append(Int(words)!)
            let known = store.lineupDates().count + store.earlierDates().count
            await engine.syncNow()
            precondition(store.lineupDates().count + store.earlierDates().count == known + 1, "the phone has no date in \(words) days")
        case "tab":
            screen = AnalyticsScreen(rawValue: words)!
            Analytics.shared.screenOpened(screen)
        case "play": store.countPracticeStart(AnalyticsPractice(rawValue: words)!)
        case "stage": Analytics.shared.signal(.stageModeUsed)
        case "publish": Analytics.shared.signal(.setlistPublished)
        default: fatalError("no step is named \(step[0])")
        }
    }

    /// `RootView`, as `isSignedIn` changes: the mirror first, then the screen that is open, and Home once a person's sign-in is over.
    private func followSignIn() {
        guard account.isSignedIn != wasSignedIn else { return }
        wasSignedIn = account.isSignedIn
        SessionMirror.shared.set(wasSignedIn)
        Analytics.shared.screenOpened(screen)
        if !wasSignedIn { goHome() }
    }

    private func goHome() {
        screen = .sunday
        Analytics.shared.screenOpened(screen)
    }
}
