import Domain
import PracticeAudio
import SwiftUI

/// Everything the app is made of, built once at start-up in one place, from the launch arguments `LaunchState` and `LaunchRoute` read. A
/// launch with none builds the live app; a UI test or a picture launch (`-plDataRoot`, `-plRoute`, `-plState`, ...) builds the same
/// objects with the test's stand-ins and set-up. Each type is given what it needs here, so no file outside `App/` reads `LaunchState`,
/// `LaunchRoute` or `CommandLine`.
struct AppDependencies {
    let settings: DisplaySettings
    let store: Store
    let account: AccountModel
    let sync: SyncEngine
    let plus: PlusModel
    let appStatus: AppStatusModel
    let recentlyOpened: RecentlyOpened
    let libraryNav: LibraryNav
    /// Where leaving a screen that holds unsaved work is asked.
    let leaveGate: LeaveGate
    /// The unsaved work of every page.
    let drafts: Drafts
    let nav: AppNav
    let push: PushModel
    let calendar: CalendarSync
    let spotify: SpotifyAccount
    let playback: SpotifyPlayback
    let appleMusic: AppleMusicPlayback
    let recordings: RecordingSession
    let chordTimer: ChordTimer
    /// Crash, hang, launch and disk-write reports from MetricKit for our own server (PLS-125): anonymous, and only while signed in.
    let diagnostics: DiagnosticsCollector?
    /// What a launch does to the song its route opens, and the editor's demo fill: in the environment of every screen.
    let songLaunch: SongLaunch
    let songEditorDemo: String?
    /// First run's launch route and the invite link a launch opens, which `FirstRunFlow` reads.
    let firstRunRoute: FirstRunStep?
    let inviteCode: String?

    @MainActor static func make(_ launch: LaunchState = .current) -> AppDependencies {
        KeepKeysOnScreen.applyIfAsked()
        IdleAfterLastAnimation.applyIfTesting()
        PLNavigationAppearance.apply()
        StageActivity.shared.endLeftoversAtLaunch()
        installSwitches(launch)
        let settings = DisplaySettings()
        let store = Store()
        store.launchOptions = StoreLaunchOptions(
            forcedStarterSongs: LaunchState.forcedStarterSongs, teamSize: launch.int("team"), showsGuide: launch.flag("guide") == true,
            sampleAway: launch.sampleAway)
        importFiles(into: store)
        // After the import: `LaunchRoute.current` is built on first read, and `-plRoute import` needs the review `importFiles` just set.
        let route = LaunchRoute.current
        launch.applyChurch(to: store, settings: settings)
        if let songID = route.songID { launch.apply(to: store, settings: settings, songID: songID) }
        // A routed launch (tests and pictures) skips first run as the leader, or as the member with `-plIdentity member`.
        if store.identity == nil, LaunchRoute.isRouted, route.firstRun == nil, LaunchState.testSignIn == nil {
            switch UserDefaults.standard.string(forKey: "plIdentity") {
            case "justme": store.startJustMe()
            case "member": store.setIdentity(.member)
            default: store.setIdentity(.leader)
            }
        }
        #if DEBUG
            launch.seedPractice(.shared)
        #endif
        PlayAlongLeftovers.removeOnce()
        SharedPageWebView.forgetEarlierPages(in: DataRoot.defaults)
        let recordings = RecordingSession()
        let chordTimer = makeChordTimer()
        let recentlyOpened = RecentlyOpened(defaults: DataRoot.defaults)
        store.onSongRenamed = { old, new in recordings.handle(.songRenamed(from: old, to: new)) }
        let (spotify, playback) = makeSpotify(launch, route: route, recordings: recordings)
        let appleMusic = makeAppleMusic(launch, route: route, recordings: recordings)
        let account = AccountModel(store: store, practice: .shared, storage: sessionStorage(), session: .keepingNoAnswers)
        SessionMirror.shared.set(account.isSignedIn)
        let appStatus = AppStatusModel(account: account)
        appStatus.forcedOn = LaunchState.switchedOn
        let sync = SyncEngine(store: store, account: account)
        sync.hasNoServer = launch.hasNoServer
        // The licensed catalog follows its switch, the group's own setting first (TECH-SPEC section 13).
        sync.catalogSwitch = { [weak appStatus] group in appStatus?.isEnabled(SongLicence.switchKey, in: group) ?? false }
        let plus = makePlus(store: store, account: account)
        let push = PushModel(signedIn: account.isSignedIn)
        push.onPush = { [weak sync] in await sync?.syncNow() }
        // Push keeps track of whose phone this is by itself and has to hear how its request ended: its client keeps the sign-in it was taken with.
        push.client = {
            var client = account.api
            let signIn = client.token()
            client.token = { signIn }
            return client
        }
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
        let calendar = CalendarSync()
        let erase = DeviceErase(
            chordTimer: chordTimer, recentlyOpened: recentlyOpened, settings: settings,
            metronome: .shared, stageFocus: .shared, calendar: calendar,
            push: push, spotify: spotify, playback: playback, appStatus: appStatus, analytics: .shared,
            photos: account.photos)
        if !launch.hasNoServer { account.endLostSignIn() }
        erase.follow(store)
        AppGroupLists().follow(store)
        let leaveGate = LeaveGate()
        let drafts = Drafts()
        drafts.follow(account, store, gate: leaveGate)
        let facts = NavFacts(store: store, drafts: drafts)
        var place = AppPlace(route, facts: facts)
        if route.opensLineupEditor { place = place.after(.opened(.lineupEditor(FormGroup(store))), facts) }
        return AppDependencies(
            settings: settings, store: store, account: account, sync: sync, plus: plus, appStatus: appStatus, recentlyOpened: recentlyOpened,
            libraryNav: LibraryNav(), leaveGate: leaveGate, drafts: drafts, nav: AppNav(place, facts: facts), push: push, calendar: calendar,
            spotify: spotify, playback: playback, appleMusic: appleMusic, recordings: recordings, chordTimer: chordTimer, diagnostics: makeDiagnostics(),
            songLaunch: SongLaunch(
                songID: route.songID, playing: launch.flag("playing") == true, loopSection: launch.int("loop"), ladder: launch.flag("ladder") == true,
                focus: launch.flag("focus") == true, page: launch.int("page"), edit: launch["edit"], sheet: launch["sheet"]),
            songEditorDemo: launch["editor"], firstRunRoute: route.firstRun, inviteCode: LaunchState.openLink.flatMap(ServerConfig.inviteCode(in:)))
    }

    /// A launch with a data root keeps the session in that root, so it neither meets an earlier test's nor leaves one in the Keychain.
    private static func sessionStorage() -> SessionStorage {
        DataRoot.current.map { FileSessionStorage(folder: $0.folder) } ?? KeychainSessionStorage()
    }

    /// The types that keep one setting for the whole app are given it here, before anything reads it.
    @MainActor private static func installSwitches(_ launch: LaunchState) {
        PracticeDefaults.current = DataRoot.defaults
        AudioOutput.isSilent = LaunchState.silentAudio
        Tuner.demoState = launch["tuner"].flatMap { $0.hasPrefix("demo") ? $0 : nil }
        SongPartsSource.showsDemoLyrics = launch["parts"] == "demo"
        SignInRequest.testSignIn = LaunchState.testSignIn
        InkCanvas.startsOnPen = LaunchState.resetsStore
        #if DEBUG
            Payments.enabled = LaunchState.paymentsOn
            if LaunchState.resetsStore || LaunchRoute.isRouted, LaunchState.testSignIn == nil { PLClock.pinToTestDay() }
        #endif
    }

    /// `-plImport` reads those song files at launch: for the import review (`-plRoute import`), or saved straight away with `-plImportSave`.
    @MainActor private static func importFiles(into store: Store) {
        let imports = LaunchState.importURLs
        guard !imports.isEmpty else { return }
        // The review's route opens it for the person's own songs.
        let target = LaunchState.importSaves ? store.addTarget : .mine
        let review = SongImport.review(SongImport.read(imports), existing: store.songs(in: target))
        guard LaunchState.importSaves else {
            LaunchRoute.importReview = review
            return
        }
        for song in review.newSongs { store.add(song) }
        // The imported songs are this Sunday's lineup, for the UI test of timing the next lineup ahead.
        if LaunchState.importsIntoLineup {
            store.saveLineup(Lineup(entries: review.newSongs.map { LineupEntry(songID: $0.id) }), for: store.nextDate.id, publish: false)
        }
    }

    /// A launch that starts from an empty store keeps no timings either, so a test never meets one an earlier run kept; a debug launch can name the
    /// file (`-plTimingStore`) and make the services fail (`-plTimingServices`).
    @MainActor private static func makeChordTimer() -> ChordTimer {
        let store = LaunchState.timingStoreFile.map { ChordTimingStore(file: $0) } ?? .standard
        switch LaunchState.timingServices {
        case "offline":
            return ChordTimer(store: store, lyrics: { _ in throw URLError(.notConnectedToInternet) }, tempo: { _ in throw URLError(.notConnectedToInternet) })
        case "tempoFails": return ChordTimer(store: store, tempo: { _ in throw URLError(.notConnectedToInternet) })
        default: return ChordTimer(store: store)
        }
    }

    @MainActor private static func makeSpotify(
        _ launch: LaunchState, route: LaunchRoute, recordings: RecordingSession
    ) -> (SpotifyAccount, SpotifyPlayback) {
        #if DEBUG
            let demo = launch["spotify"]
            if demo == "demo" || demo == "lost" || demo == "moved" {
                // A connected account with a recording playing, for the pictures and UI tests; nothing reaches Spotify.
                let tokens = SpotifyTokens(accessToken: "demo", refreshToken: "demo", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
                let spotify = SpotifyAccount(clientID: "demo", storage: MemorySpotifyStorage(tokens: tokens), transport: DemoSpotifyWeb.answer)
                let playback = SpotifyPlayback(remote: DemoRemote(), installed: { true }, session: recordings)
                if let id = route.songID { playback.showDemo(songID: id, linkLost: demo == "lost", movedOn: demo == "moved") }
                return (spotify, playback)
            }
        #endif
        let storage: SpotifyTokenStorage = LaunchState.resetsStore ? MemorySpotifyStorage() : KeychainSpotifyStorage()
        return (SpotifyAccount(storage: storage), SpotifyPlayback(session: recordings))
    }

    @MainActor private static func makeAppleMusic(_ launch: LaunchState, route: LaunchRoute, recordings: RecordingSession) -> AppleMusicPlayback {
        #if DEBUG
            if launch["appleMusic"] == "demo" {
                let appleMusic = AppleMusicPlayback(
                    service: DemoAppleMusic(), library: DemoAppleMusicLibrary(), releases: DemoAppleMusicReleases(), session: recordings)
                if let id = route.songID { appleMusic.showDemo(songID: id) }
                return appleMusic
            }
        #endif
        return AppleMusicPlayback(session: recordings)
    }

    /// `-plStore ok|empty|offline` sells Plus from a fake store (no Apple ID, no server), for pictures and UI tests. Debug builds only.
    @MainActor private static func makePlus(store: Store, account: AccountModel) -> PlusModel {
        #if DEBUG
            if let mode = LaunchState.fakeStore {
                return PlusModel(store: store, account: account, storefront: FakeStorefront(mode: mode), reportsToServer: false)
            }
        #endif
        return PlusModel(store: store, account: account, storefront: StoreKitStorefront(), reportsToServer: true)
    }

    /// Not in tests or routed launches (pictures): they have no real session and must send nothing, except analytics to a
    /// `-plAnalyticsEcho` listener in a Debug build, which a UI test reads.
    @MainActor private static func makeDiagnostics() -> DiagnosticsCollector? {
        if LaunchState.resetsStore || LaunchRoute.isRouted || NSClassFromString("XCTestCase") != nil {
            if Analytics.echoEndpoint == nil { Analytics.shared.disable() }
            return nil
        }
        let collector = DiagnosticsCollector(baseURL: { ServerConfig.baseURL }, signedIn: { SessionMirror.shared.isSignedIn })
        collector.start()
        return collector
    }
}
