import AVFoundation
import Domain
import Foundation
import PracticeAudio
import UserNotifications

@testable import PraiseLineup

/// The clock of an engine that never sends a round by itself: every round is one the order asks for.
struct StoppedClock: AppClock {
    var now: Duration { .zero }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: .seconds(86_400)) }
}

/// What a phone keeps while the app is closed: its folders, its settings, the two sign-ins, the web answers and what the system shows for the app.
@MainActor
final class Phone {
    let home: URL
    let settings: UserDefaults, panel: UserDefaults
    private let settingsName = "left-app-\(UUID().uuidString)", panelName = "left-panel-\(UUID().uuidString)"
    let signIn: MemorySessionStorage, spotify: MemorySpotifyStorage
    let web = URLCache(memoryCapacity: 1 << 20, diskCapacity: 0)
    /// WebKit's store for the app, with what an earlier build let a shared page keep: this program stands in for WebKit.
    var pageCookies: String?
    let paper: PaperCalendar, lock: LockScreen
    /// The notifications the system holds for the app. They are the whole program's while an app is open, so a phone takes them back at `open`.
    private var planned: [String: UNNotificationRequest]
    private(set) var app: App!

    var store: URL { home.appendingPathComponent("store") }
    var shared: URL { home.appendingPathComponent("shared") }
    var caches: URL { home.appendingPathComponent("caches") }
    var temporary: URL { home.appendingPathComponent("tmp") }
    var folders: [URL] {
        let inStore = FileManager.default.enumerator(at: store, includingPropertiesForKeys: [.isDirectoryKey])?.compactMap { $0 as? URL } ?? []
        return [store, shared, caches, temporary] + inStore.filter(\.hasDirectoryPath)
    }

    /// A new phone, or with `other` one that holds what that one holds at this moment, as after the app was stopped there.
    init(in home: URL, like other: Phone? = nil) {
        self.home = home
        settings = UserDefaults(suiteName: settingsName)!
        panel = UserDefaults(suiteName: panelName)!
        signIn = MemorySessionStorage(token: other?.signIn.token)
        spotify = MemorySpotifyStorage(tokens: other?.spotify.tokens)
        pageCookies = other?.pageCookies
        paper = PaperCalendar(entries: other?.paper.entries ?? [:])
        lock = LockScreen(words: other?.lock.words)
        planned = other == nil ? [:] : UNUserNotificationCenter.current().planned
        let files = FileManager.default
        guard let other else {
            for folder in [store, shared, caches, temporary] { try! files.createDirectory(at: folder, withIntermediateDirectories: true) }
            return
        }
        try! files.copyItem(at: other.home, to: home)
        settings.setPersistentDomain(other.kept(settings: true), forName: settingsName)
        panel.setPersistentDomain(other.kept(settings: false), forName: panelName)
        for page in Phone.pages { if let answer = other.web.cachedResponse(for: page) { web.storeCachedResponse(answer, for: page) } }
    }

    func putAway() {
        for folder in folders where FileManager.default.fileExists(atPath: folder.path) { FileManager.refuseNewFiles(false, in: folder) }
        settings.removePersistentDomain(forName: settingsName)
        panel.removePersistentDomain(forName: panelName)
        try? FileManager.default.removeItem(at: home)
    }

    func kept(settings own: Bool) -> [String: Any] {
        (own ? settings : panel).persistentDomain(forName: own ? settingsName : panelName) ?? [:]
    }

    static let pages =
        GroupsServer.groups.map { URLRequest(url: URL(string: "https://api.invalid/churches/\($0.id)")!) }
        + [URLRequest(url: URL(string: "https://api.invalid/mine-1")!)]

    /// No free space: no folder takes a new file. Settings still do, which is a stand-in: iOS writes those in a program of its own.
    func fill(_ full: Bool) {
        if FullDisk.folder != nil {
            FullDisk.fill(full)
            return
        }
        for folder in folders where FileManager.default.fileExists(atPath: folder.path) { FileManager.refuseNewFiles(full, in: folder) }
    }

    /// A PDF pasted from the clipboard, as `PastedClipboard` copies it for an import that never ended.
    func paste(_ words: String) {
        let folder = temporary.appendingPathComponent("pl-pasted-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! Data(words.utf8).write(to: folder.appendingPathComponent("Pasted PDF.pdf"))
    }

    /// Opens the app, as `AppDependencies` builds it and `RootView` brings it to the front, and waits until all is quiet.
    func open() async {
        FileManager.sharedWithExtensions = shared
        UNUserNotificationCenter.current().planned = planned
        app = App(self)
        await app.front()
    }

    func close() {
        planned = UNUserNotificationCenter.current().planned
        app = nil
    }
}

/// One launch of the app, joined as `AppDependencies` joins it.
@MainActor
final class App: KeepsChoices {
    var calendar: CalendarSync { surfaces.calendar }
    let store: Store, account: AccountModel, engine: SyncEngine, surfaces: Surfaces
    let display: DisplaySettings, recent: RecentlyOpened, metronome: MetronomeEngine, focus: StageFocusState, push: PushModel
    let status: AppStatusModel, analytics: Analytics, practice: PracticeModel, timer: ChordTimer, spotify: SpotifyAccount
    private let lists: AppGroupLists

    init(_ phone: Phone) {
        let settings = phone.settings
        PlayAlongLeftovers.removeOnce(base: phone.store, defaults: settings)
        SharedPageWebView.forgetEarlierPages(in: settings) { phone.pageCookies = nil }
        store = Store(directory: phone.store, listenDefaults: settings)
        display = DisplaySettings(defaults: settings)
        recent = RecentlyOpened(defaults: settings)
        metronome = MetronomeEngine(defaults: settings, engine: AVAudioEngine(), managesSession: false)
        focus = StageFocusState(defaults: settings)
        practice = PracticeModel(defaults: settings)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GroupsServerLink.self]
        account = AccountModel(
            store: store, practice: practice, storage: phone.signIn, baseURL: URL(string: "https://groups.invalid")!,
            session: URLSession(configuration: config),
            photosDirectory: phone.store.appendingPathComponent("ProfilePhotos"))
        engine = SyncEngine(store: store, account: account, clock: StoppedClock())
        surfaces = Surfaces(store, settings: settings, practice: practice, paper: phone.paper, lock: phone.lock)
        push = PushModel(settings: NotificationSettings(defaults: settings), signedIn: account.isSignedIn)
        spotify = SpotifyAccount(clientID: "app", storage: phone.spotify, transport: { _ in throw URLError(.notConnectedToInternet) })
        status = AppStatusModel(account: account, defaults: settings)
        analytics = Analytics(appID: "app", defaults: settings, signedIn: { true }, send: { _ in })
        timer = ChordTimer(store: ChordTimingStore(file: phone.caches.appendingPathComponent("ChordTimings.json")))
        lists = AppGroupLists(folder: phone.shared, reloadWidgets: {})
        let erase = DeviceErase(
            chordTimer: timer, recentlyOpened: recent, settings: display, metronome: metronome, stageFocus: focus,
            calendar: surfaces.calendar, push: push, spotify: spotify, playback: SpotifyPlayback(), appStatus: status, analytics: analytics,
            photos: account.photos, practice: practice, defaults: settings, groupDefaults: phone.panel, groupFolder: phone.shared,
            webAnswers: phone.web, forgetWebPages: { phone.pageCookies = nil }, temporaryFolder: phone.temporary, reloadWidgets: {}, appIcon: { _ in })
        account.endLostSignIn()
        erase.follow(store)
        lists.follow(store)
    }

    func front() async {
        surfaces.endLeftoversAtLaunch()
        surfaces.redraw()
        store.pickUpSharedSongs(in: FileManager.sharedWithExtensions)
        await account.restore()
        await status.refresh()
        await engine.syncNow()
        await rest()
    }

    /// Returns once nothing is on its way, with everything drawn again.
    func rest() async {
        surfaces.redraw()
        await account.photos.downloaded()
        while lists.groups != Set(store.groups.map(\.id)) || surfaces.planning > 0 {
            try? await Task.sleep(for: .microseconds(200))
            surfaces.redraw()
        }
        await surfaces.finishLockScreen()
    }

    /// What the app's own pages show.
    var pages: String {
        var all = store.groups.map { "\($0.church.name) \($0.myPart ?? "")" }
        all += ["\(store.churchName) \(store.teamName)"]
        for song in store.builtLibrarySongs.map(\.song) {
            all.append("\(song.title) \(song.chordPro)")
            all += store.revisions(of: song.id).map { "\($0.song.title) \($0.song.chordPro)" } + store.shownLineNotes(song.id).map(\.text)
        }
        all += store.builtLineupDates(now: PLClock.now).map { "\($0.subtitle)" } + store.services.map { "\($0)" } + store.churchEvents.map(\.title)
        all += store.feed().map(\.body)
        return all.joined(separator: "\n")
    }
}
