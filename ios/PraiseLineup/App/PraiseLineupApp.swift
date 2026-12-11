import SwiftUI
import UIKit

@main
struct PraiseLineupApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var appDelegate
    @State private var push: PushModel
    @State private var calendar: CalendarSync
    @State private var settings = DisplaySettings()
    @State private var store: ChurchStore
    @State private var account: AccountModel
    @State private var sync: SyncEngine
    @State private var plus: PlusModel
    @State private var appStatus: AppStatusModel
    /// The charts opened last, on this device only (PLS-765), and where Library was left.
    @State private var recentlyOpened: RecentlyOpened
    @State private var libraryNav: LibraryNav
    /// Connect Spotify and the recording playing from it (PLS-64): kept on this device only, never sent to the server.
    @State private var spotify: SpotifyAccount
    @State private var playback: SpotifyPlayback
    /// What each song's recording is doing, shared by both players (PLS-400).
    @State private var recordings: RecordingSession
    /// Times each song from its recording by itself, what it found kept on this phone only (PLS-767 part 3).
    @State private var chordTimer: ChordTimer
    /// Apple Music through MusicKit (PLS-64 piece three): the person's own Apple account, nothing of it stored or sent by this app.
    @State private var appleMusic: AppleMusicPlayback
    /// Crash, hang, launch and disk-write reports from MetricKit for our own server (PLS-125): anonymous, and only while signed in.
    private let diagnostics: DiagnosticsCollector?
    /// The objects above, in the environment of every screen and given again to every sheet and full-screen cover (`PLPresentationCarry`).
    private let shared: SharedObjects
    private let carry: PLPresentationCarry.Layer

    /// A launch that starts from an empty store keeps no timings either, so a test never meets one an earlier run kept; a debug launch can name the
    /// file (`-plTimingStore`) and make the services fail (`-plTimingServices`).
    private static func makeChordTimer() -> ChordTimer {
        let store = LaunchState.timingStoreFile.map { ChordTimingStore(file: $0) } ?? (LaunchState.resetsStore ? ChordTimingStore(file: nil) : .standard)
        switch LaunchState.timingServices {
        case "offline": return ChordTimer(store: store, lyrics: { _ in throw URLError(.notConnectedToInternet) }, tempo: { _ in throw URLError(.notConnectedToInternet) })
        case "tempoFails": return ChordTimer(store: store, tempo: { _ in throw URLError(.notConnectedToInternet) })
        default: return ChordTimer(store: store)
        }
    }

    init() {
        KeepKeysOnScreen.applyIfAsked()
        IdleAfterLastAnimation.applyIfTesting()
        PLNavigationAppearance.apply()
        StageActivity.shared.endLeftoversAtLaunch()
        // Before the settings read what is kept, and before `-plState` below picks a part for this launch.
        if LaunchState.resetsStore { DisplaySettings.forgetPlays() }
        let settings = DisplaySettings()
        let store = ChurchStore(reset: LaunchState.resetsStore)
        let imports = LaunchState.importURLs
        if !imports.isEmpty {
            let review = SongImport.review(SongImport.read(imports), existing: store.songs)
            if LaunchState.importSaves {
                review.newSongs.forEach { store.add($0) }
                // The imported songs are this Sunday's lineup, for the UI test of timing the next lineup ahead.
                if LaunchState.importsIntoLineup {
                    store.saveLineup(Lineup(entries: review.newSongs.map { LineupEntry(songID: $0.id) }), for: store.thisSunday.id, publish: false)
                }
            } else { LaunchRoute.importReview = review }
        }
        LaunchState.current.applyChurch(to: store, settings: settings)
        if let songID = LaunchRoute.current.songID { LaunchState.current.apply(to: store, settings: settings, songID: songID) }
        // A routed launch (tests and pictures) skips first run as the leader, or as the member with `-plIdentity member`.
        if store.identity == nil, LaunchRoute.isRouted, LaunchRoute.current.firstRun == nil, LaunchState.testSignIn == nil {
            switch UserDefaults.standard.string(forKey: "plIdentity") {
            case "justme": store.startJustMe(starterSongs: false)
            case "member": store.setIdentity(.member)
            default: store.setIdentity(.leader)
            }
        }
        if LaunchState.resetsStore { DeviceKeys.forgetAll(in: .standard); TunerChoice.forget(); TunerReference.forget(); PracticeModel.shared.forget() }
        LaunchState.current.seedPractice(.shared)
        PlayAlongLeftovers.removeOnce()
        let recordings = RecordingSession()
        _recordings = State(initialValue: recordings)
        let chordTimer = Self.makeChordTimer()
        _chordTimer = State(initialValue: chordTimer)
        let recentlyOpened = RecentlyOpened()
        _recentlyOpened = State(initialValue: recentlyOpened)
        store.onSongRenamed = { old, new in recordings.handle(.songRenamed(from: old, to: new)) }
        let spotify: SpotifyAccount
        let playback: SpotifyPlayback
        let spotifyDemo = LaunchState.current["spotify"]
        if spotifyDemo == "demo" || spotifyDemo == "lost" || spotifyDemo == "moved" {
            // A connected account with a recording playing, for the pictures and UI tests; nothing reaches Spotify.
            let tokens = SpotifyTokens(accessToken: "demo", refreshToken: "demo", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
            spotify = SpotifyAccount(clientID: "demo", storage: MemorySpotifyStorage(tokens: tokens), transport: DemoSpotifyWeb.answer)
            playback = SpotifyPlayback(remote: DemoRemote(), installed: { true }, session: recordings)
            if let id = LaunchRoute.current.songID { playback.showDemo(songID: id, linkLost: spotifyDemo == "lost", movedOn: spotifyDemo == "moved") }
        } else {
            spotify = SpotifyAccount(storage: LaunchState.resetsStore ? MemorySpotifyStorage() : KeychainSpotifyStorage())
            playback = SpotifyPlayback(session: recordings)
        }
        _spotify = State(initialValue: spotify)
        _playback = State(initialValue: playback)
        let appleMusic: AppleMusicPlayback
        if LaunchState.current["appleMusic"] == "demo" {
            appleMusic = AppleMusicPlayback(service: DemoAppleMusic(), library: DemoAppleMusicLibrary(), releases: DemoAppleMusicReleases(), session: recordings)
            if let id = LaunchRoute.current.songID { appleMusic.showDemo(songID: id) }
        } else {
            appleMusic = AppleMusicPlayback(session: recordings)
        }
        _appleMusic = State(initialValue: appleMusic)
        _settings = State(initialValue: settings)
        _store = State(initialValue: store)
        let account = AccountModel(store: store, storage: LaunchState.resetsStore ? MemorySessionStorage() : KeychainSessionStorage())
        _account = State(initialValue: account)
        SessionMirror.shared.set(account.isSignedIn)
        let appStatus = AppStatusModel(account: account)
        _appStatus = State(initialValue: appStatus)
        // A new player's first songs follow their switch, the open group's own setting first (TECH-SPEC section 13).
        store.firstSongsSwitch = { [weak appStatus, weak account, weak store] in
            FirstSongs.isOn(signedIn: account?.isSignedIn ?? false) { appStatus?.isEnabled(FirstSongs.switchKey, in: store?.account?.church?.id) ?? false }
        }
        // The song order guide follows its switch the same way (TECH-SPEC section 13).
        store.songOrderSwitch = { [weak appStatus, weak account, weak store] in
            SongOrder.isOn(signedIn: account?.isSignedIn ?? false) { appStatus?.isEnabled(SongOrder.switchKey, in: store?.account?.church?.id) ?? false }
        }
        // Song progress marks follow their switch the same way (TECH-SPEC section 13).
        store.songProgressSwitch = { [weak appStatus, weak account, weak store] in
            SongProgress.isOn(signedIn: account?.isSignedIn ?? false) { appStatus?.isEnabled(SongProgress.switchKey, in: store?.account?.church?.id) ?? false }
        }
        // The practice loop follows its switch the same way (TECH-SPEC section 13).
        store.practiceLoopSwitch = { [weak appStatus, weak account, weak store] in
            PracticeLoop.isOn(signedIn: account?.isSignedIn ?? false) { appStatus?.isEnabled(PracticeLoop.switchKey, in: store?.account?.church?.id) ?? false }
        }
        // Today's practice follows its switch the same way (TECH-SPEC section 13).
        store.practiceTodaySwitch = { [weak appStatus, weak account, weak store] in
            TodaysPractice.isOn(signedIn: account?.isSignedIn ?? false) { appStatus?.isEnabled(TodaysPractice.switchKey, in: store?.account?.church?.id) ?? false }
        }
        let sync = SyncEngine(store: store, account: account)
        // The licensed catalog follows its switch, the group's own setting first (TECH-SPEC section 13).
        sync.catalogSwitch = { [weak appStatus] group in appStatus?.isEnabled(SongLicence.switchKey, in: group) ?? false }
        _sync = State(initialValue: sync)
        let fake = LaunchState.fakeStore
        let plus = PlusModel(store: store, account: account, storefront: fake.map { FakeStorefront(mode: $0) } ?? StoreKitStorefront(), reportsToServer: fake == nil)
        _plus = State(initialValue: plus)
        let push = PushModel()
        push.onPush = { [weak sync] in await sync?.syncNow() }
        push.client = { account.api }
        account.onSessionEnd = { [weak push] end in
            Task {
                switch end {
                case .signedOut(let session): await push?.handle(.signedOut(session: session))
                case .gone: await push?.handle(.sessionGone)
                }
            }
        }
        PushAppDelegate.push = push
        if let payload = LaunchState.openPush { push.open(userInfo: payload) }
        _push = State(initialValue: push)
        let calendar = CalendarSync()
        _calendar = State(initialValue: calendar)
        let erase = DeviceErase(
            chordTimer: chordTimer, recentlyOpened: recentlyOpened, settings: settings, metronome: .shared, stageFocus: .shared, calendar: calendar,
            push: push, spotify: spotify, playback: playback, appStatus: appStatus, analytics: .shared)
        store.onWiped = { erase.run() }
        // Not in tests or routed launches (pictures): they have no real session and must send nothing, except analytics to a
        // -plAnalyticsEcho listener in a Debug build, which a UI test reads.
        if LaunchState.resetsStore || LaunchRoute.isRouted || NSClassFromString("XCTestCase") != nil {
            diagnostics = nil
            if Analytics.echoEndpoint == nil { Analytics.shared.disable() }
        } else {
            diagnostics = DiagnosticsCollector(baseURL: { ServerConfig.baseURL }, signedIn: { SessionMirror.shared.isSignedIn })
            diagnostics?.start()
        }
        let libraryNav = LibraryNav()
        _libraryNav = State(initialValue: libraryNav)
        let shared = SharedObjects(
            settings: settings, store: store, account: account, sync: sync, plus: plus, appStatus: appStatus, recentlyOpened: recentlyOpened,
            libraryNav: libraryNav, push: push, calendar: calendar, spotify: spotify, playback: playback, appleMusic: appleMusic,
            recordings: recordings, chordTimer: chordTimer)
        self.shared = shared
        carry = PLPresentationCarry.Layer { AnyView($0.modifier(shared)) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                firstRun: FirstRunFlow(
                    route: LaunchRoute.current.firstRun, identity: store.identity != nil, signedIn: store.account != nil,
                    inviteCode: LaunchState.openLink.flatMap(ServerConfig.inviteCode(in:)))
            )
            // Inside the shared objects: it reads the store, the practice model and push.
            .schedulesPracticeReminder()
            .modifier(shared)
            .environment(\.plPresentationCarry, PLPresentationCarry().adding(carry))
            .preferredColorScheme(settings.appearance.colorScheme)
            .tint(PLColor.accent)
            .onChange(of: account.isSignedIn) { _, signedIn in if signedIn { diagnostics?.flush() } }
            #if PL_HOT_RELOAD
                .modifier(HotReloadRedraw())
            #endif
        }
    }
}

/// The objects every screen reads from the environment, put there in one place so the app's root and every sheet and full-screen cover
/// (`PLPresentationCarry`) get the same list.
private struct SharedObjects: ViewModifier {
    let settings: DisplaySettings
    let store: ChurchStore
    let account: AccountModel
    let sync: SyncEngine
    let plus: PlusModel
    let appStatus: AppStatusModel
    let recentlyOpened: RecentlyOpened
    let libraryNav: LibraryNav
    let push: PushModel
    let calendar: CalendarSync
    let spotify: SpotifyAccount
    let playback: SpotifyPlayback
    let appleMusic: AppleMusicPlayback
    let recordings: RecordingSession
    let chordTimer: ChordTimer

    func body(content: Content) -> some View {
        content
            .environment(settings)
            .environment(store)
            .environment(account)
            .environment(account.photos)
            .environment(sync)
            .environment(plus)
            .environment(appStatus)
            .environment(PracticeModel.shared)
            .environment(recentlyOpened)
            .environment(libraryNav)
            .environment(push)
            .environment(calendar)
            .environment(spotify)
            .environment(playback)
            .environment(appleMusic)
            .environment(recordings)
            .environment(chordTimer)
    }
}

/// Large titles in Newsreader Medium, inline titles in Figtree, on the linen background.
enum PLNavigationAppearance {
    @MainActor static func apply() {
        let large = UIFont(name: "Newsreader-Medium", size: PLText.displayL.token.size)
        let inline = UIFont(name: "Figtree-SemiBold", size: PLText.headline.token.size)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        if let large { appearance.largeTitleTextAttributes = [.font: large, .foregroundColor: PLColor.uiColor("text-primary")] }
        if let inline { appearance.titleTextAttributes = [.font: inline, .foregroundColor: PLColor.uiColor("text-primary")] }
        if let subtitle = UIFont(name: "Figtree-SemiBold", size: PLText.footnote.token.size) {
            appearance.largeSubtitleTextAttributes = [.font: subtitle, .foregroundColor: PLColor.uiColor("text-secondary")]
            appearance.subtitleTextAttributes = [.font: subtitle, .foregroundColor: PLColor.uiColor("text-secondary")]
        }
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}
