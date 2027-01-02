import Domain
import PracticeAudio
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case lineup = "sunday"
    case library, tools, team, settings
    var id: String { rawValue }
    /// One name for everyone, whatever groups a person is in (PRD 7.2); the page under a tab keeps its own title.
    var title: String {
        switch self {
        case .lineup: String(localized: "Home")
        case .library: String(localized: "Library")
        case .tools: String(localized: "Tools")
        case .team: String(localized: "Groups")
        case .settings: String(localized: "Settings")
        }
    }
    var icon: String {
        switch self {
        case .lineup: "house"
        case .library: "library-big"
        case .tools: "audio-lines"
        case .team: "users"
        case .settings: "settings"
        }
    }
    /// The four tabs of the design; Settings sits behind the avatar on iPhone and in the sidebar on iPad.
    static let tabs: [AppSection] = [.lineup, .library, .tools, .team]
}

/// iPhone: four tabs. iPad: sidebar with the same sections plus Settings. Both start where `-plRoute` says (used for screenshots and tests).
/// Stage mode covers either shell full screen.
struct RootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(SpotifyAccount.self) private var spotify
    @Environment(AppleMusicPlayback.self) private var appleMusic
    @Environment(SyncEngine.self) private var sync
    @Environment(PlusModel.self) private var plus
    @Environment(AppStatusModel.self) private var appStatus
    @Environment(PushModel.self) private var push
    @Environment(CalendarSync.self) private var calendar
    @Environment(ChordTimer.self) private var chordTimer
    @Environment(RecordingSession.self) private var recording
    @Environment(\.scenePhase) private var scenePhase

    /// Whether a streamed recording sounds or is about to (a paused one does not: its phase stays playing).
    private var recordingSounds: Bool {
        recording.sounds { $0 == .spotify ? playback.state?.isPaused : appleMusic.state?.isPaused }
    }
    /// Where the person is, on either layout. First run opened from inside the app leaves it as it is, so closing first run returns to the
    /// page it was opened from, such as Settings (`JustMeUITests`).
    @Environment(AppNav.self) private var nav
    @Environment(LeaveGate.self) private var leaveGate
    /// Stage mode's one run: what it plays, where it is, and whether it is open (`StageRun`).
    @State private var run: StageRun
    /// The full-screen page the run plays on, and whether it is really on the screen.
    @State private var cover = StageCover()
    @State private var launchedStage = false
    /// Set when a request for stage mode found nothing to play; the alert tells the person why nothing opened.
    @State private var nothingToPlay = false
    /// The look of the messages that outlive their page, which can come over Welcome.
    @State private var messageLook = MessageLook()
    /// First run: which page is up and the way out of it. A Just me player who starts or joins a group opens it again from inside the app.
    @State private var firstRun: FirstRunFlow
    /// What the screens below call to start stage mode, open first run or show a tab. They are the same values on every redraw of this view:
    /// a new closure in the environment each time redrew every screen that reads one, hidden tabs included (PLS-567).
    @State private var actions = ShellActions()
    /// The one import run: its overlay, its held review and its open review outlive the Library screen (`ImportRun`).
    @State private var imports: ImportRunHost
    /// Shows the forms every page opens, so a form outlives its page (`plForm`).
    @State private var forms = FormHost()
    @Environment(Drafts.self) private var drafts
    /// `imports`, given again to every sheet and full-screen cover below (`PLPresentationCarry`). State, as it is: a view is made again on
    /// each redraw of the app, and a new layer would carry the new, unused object of that init.
    @State private var carry: PLPresentationCarry.Layer
    @Environment(\.plPresentationCarry) private var outerCarry

    init(firstRun: FirstRunFlow = FirstRunFlow(), run: StageRun = StageRun()) {
        _firstRun = State(initialValue: firstRun)
        _run = State(initialValue: run)
        let imports = ImportRunHost()
        _imports = State(initialValue: imports)
        _carry = State(initialValue: PLPresentationCarry.Layer { AnyView($0.environment(imports).environment(\.formHost, nil)) })
    }

    private var showsFirstRun: Bool { store.identity == nil || firstRun.isOpen }
    /// A set plays or a form is up, which a message never comes over.
    private var isCovered: Bool { run.isPlaying || forms.form != nil }
    private var layout: Shell { sizeClass == .compact ? .phone : .pad }
    private var section: AppSection { nav.section(on: layout) }
    private func show(_ section: AppSection) { nav.send(layout == .phone ? .tab(section) : .section(section)) }

    /// Every first-run change goes through here: the flow moves, and what it asks the app to do is done.
    private func send(_ event: FirstRunFlow.Event) {
        for effect in firstRun.handle(event) {
            switch effect {
            case .startJustMe: store.startJustMe()
            }
        }
    }

    /// First run takes the place of every screen. What was typed on one out of sight shows again when the person comes back to it.
    private func openFirstRun(_ step: FirstRunStep) { leaveGate.request { send(.opened(step)) } }
    private func openInvite(_ code: String) { leaveGate.request { send(.inviteLink(code)) } }

    private var shell: some View {
        let startStage = { self.startStage(on: nil) }
        return Group {
            if showsFirstRun {
                // First run: Welcome, then Just me, or sign in to join or create a church.
                WelcomeScreen(page: firstRun.page, send: send)
            } else if layout == .phone {
                PhoneShell(onStage: startStage, onGroups: openFirstRun).id(nav.signOuts)
            } else {
                // An iPad has no tab bar, so a held import review waits under the whole shell, which stops above it: a safe area inset would not
                // reach the split view's columns, and Edit chart's bar would sit under it (`PhoneShell` uses the tab bar's accessory).
                VStack(spacing: 0) {
                    PadShell(onStage: startStage, onGroups: openFirstRun).id(nav.signOuts)
                    ImportReviewBar()
                }
            }
        }
        .background(PLColor.bgApp)
        .overlay { ImportRunOverlay() }
        #if DEBUG || PL_SPEED
            .overlay(alignment: .topLeading) { IdleReadout() }
        #endif
        .overlay(alignment: .topLeading) {
            if LaunchState.timingReadout {
                Color.clear.frame(width: 2, height: 2).accessibilityElement()
                    .accessibilityIdentifier("chord-timing-readout").accessibilityLabel(
                        "settled:" + chordTimer.settledAnswers.joined(separator: ",") + "|charts:" + chordTimer.settledCharts.joined(separator: ","))
            }
        }
        .onChange(of: section, initial: true) { _, section in reportScreen(section) }
        // The review arrives on the Library stack only when nothing holds the person back; otherwise Review waits on the overlay.
        .onChange(of: sizeClass, initial: true) { _, _ in
            imports.opensNow = { !leaveGate.holdsWork && section == .library }
            imports.show = { review, target in
                // A page of the Library that was discarded goes with the question's answer, so the review replaces the stack then, as on iPad. The
                // question can be about another tab's page: then the Library's keeps its place under the review.
                let replaces = leaveGate.isDiscarding && section == .library
                show(.library)
                nav.send(.libraryOpened(.importReview(review, target), onTop: layout == .phone && !replaces))
            }
        }
        // A review that left the stack, saved, backed out of or replaced, ends the run. One whose songs are still unsaved went with every other
        // page, as the server ended the sign-in, and waits for the person again.
        .onChange(of: nav.library.routes) { _, path in
            guard case .reviewing = imports.run.state else { return }
            if !path.contains(where: { if case .importReview = $0 { true } else { false } }) {
                imports.send(drafts.heldDraft(DraftKey(.importReview)) == nil ? .reviewClosed : .reviewPutAway)
            }
        }
        .onChange(of: drafts.clears) { imports.send(.personLeft) }
        .onChange(of: account.isSignedIn, initial: true) { _, signedIn in SessionMirror.shared.set(signedIn) }
        .onChange(of: account.isSignedIn) { _, _ in reportScreen(section) }
        .modifier(NavFollowsStore())
        .stageRun(run, on: cover, launch: { launchStage() }, openPush: openPush)
    }

    var body: some View {
        let _ = actions.bind(
            startStage: { startStage(on: $0) }, openFirstRun: openFirstRun,
            openSection: { next, arrive in
                leave(to: next) {
                    arrive()
                    show(next)
                }
            }, askBeforeLosingGroup: { leaveGate.request($0) })
        shell
            .environment(imports).environment(\.plPresentationCarry, outerCarry.adding(carry))
            .alert("Discard your changes?", isPresented: Binding(get: { leaveGate.isAsking }, set: { if !$0 { leaveGate.keepEditing() } })) {
                Button("Discard changes", role: .destructive) { leaveGate.discard() }
                Button("Keep editing", role: .cancel) { leaveGate.keepEditing() }
            } message: {
                Text("What you changed on this screen is not saved.")
            }
            // Never over a running set or a form that is up: it waits until that closes.
            .saveQuestionAlerts(
                leaveGate.saveQuestion,
                waits: { isCovered || account.hasFailure || (leaveGate.saveQuestion.leftMessage != nil && !messageLook.isReady) }
            )
            .accountFailures(account, waits: { isCovered || !messageLook.isReady })
            .modifier(
                AppLook(
                    look: messageLook, isAsked: { !isCovered && (account.hasFailure || leaveGate.saveQuestion.leftMessage != nil) },
                    onWelcome: { showsFirstRun && (firstRun.page == .welcome || firstRun.page == .closed) })
            )
            .plForms(from: forms)
            .environment(\.startStage, actions.startStage)
            .environment(\.openFirstRun, actions.openFirstRun)
            .environment(\.openSection, actions.openSection)
            .environment(\.askBeforeLosingGroup, actions.askBeforeLosingGroup)
            .alert("No songs to play yet", isPresented: $nothingToPlay) {
                Button("OK") {}
            } message: {
                if store.isJustMe {
                    Text("Your setlist has no songs yet. Add songs to it from the library.")
                } else {
                    Text("This date has no songs on this device. Add songs to its lineup, or wait a moment if they are still arriving.")
                }
            }
            // An invite link opens Join (Apple opens `https://<server>/join/<code>` in the app once the team's App ID exists), on first run or
            // from inside the app, as a Just me player or in a group already. A group that opens ends the trip a Just me player made from Practice
            // (not while its invite is on screen), and a phone that no longer knows who the person is, or a first run whose sign-in ended, starts first run over.
            // A group switch is a full refresh, so the newly open group's members, feed and blocks are current.
            .onChange(of: store.session) { old, new in
                if !new.isSignedIn, old.isSignedIn { nav.send(.signedOut) }
                for event in new.firstRunEvents(since: old, identity: store.identity != nil) { send(event) }
                if new.openGroup != nil, new.openGroup != old.openGroup, store.isSynced { Task { await sync.syncNow() } }
            }
            // A phone that no longer knows who the person is (Start over, or their last group gone) starts again on Sunday with no page open,
            // as sign-out does, so Just me or a new group does not open on the page that was left, such as Settings.
            .onChange(of: store.identity == nil) { _, gone in
                guard gone else { return }
                nav.send(.signedOut)
                send(.signedOut(signedIn: store.session.isSignedIn))
            }
            .onOpenURL {
                if StageRequest.matches($0) {
                    StageRequest.shared.request()
                } else if let code = ServerConfig.inviteCode(in: $0) {
                    openInvite(code)
                } else {
                    playback.handle(url: $0)
                }
            }
            // A Shortcut, Siri or a tapped widget asks for stage mode. A person still on first run has no songs to play, so the request ends there.
            .onChange(of: StageRequest.shared.pending, initial: true) { _, pending in
                guard pending else { return }
                StageRequest.shared.pending = false
                startStage(on: nil)
            }
            .keepsWidgetCurrent()
            .keepsReminderSongsCurrent()
            .keepsShareTargetsCurrent()
            // Songs saved in the share panel are added on launch and each time the app comes back, with nothing shown.
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard phase == .active else { return }
                store.pickUpSharedSongs()
                if let payload = LaunchState.openPush(on: nav.tab) { push.open(userInfo: payload) }
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) {
                if let code = $0.webpageURL.flatMap(ServerConfig.inviteCode(in:)) { openInvite(code) }
            }
            // Sign-in is restored and the church synced on launch and each time the app comes back; while it is open, every half minute (a light round; a full refresh every 5 minutes).
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                guard !LaunchState.current.hasNoServer else { return }
                await account.restore()
                await appStatus.refresh()
                await sync.run()
            }
            // Each phone times the next lineup's songs ahead of time, so a song is already timed when it is opened, even with no connection.
            .task(id: lineupTimingWanted) { await timeLineupAhead() }
            // Signing in or out changes what the server says about the app and whether this account is the owner.
            .onChange(of: account.isSignedIn) { _, _ in Task { await appStatus.refresh() } }
            // Plus: what the App Store holds, a refund that arrived while away, and the own songs in step with the server.
            .task(id: PlusKey(phase: scenePhase, signedIn: account.isSignedIn)) {
                // Unit tests run inside this app and drive their own PlusModel; two listeners would split StoreKit's updates between them.
                guard scenePhase == .active, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
                await plus.start()
            }
            // A recording that dropped its link to the Spotify app while this app was away connects again on return.
            .onChange(of: scenePhase, initial: true) { _, phase in Task { await playback.appActive(phase == .active, account: spotify) } }
            // The click and a streamed recording never sound together, whichever starts second (this includes the click of Tools and of stage mode).
            .onChange(of: MetronomeEngine.shared.isPlaying && recordingSounds, initial: true) { _, both in if both { recording.handle(.clickSounds) } }
            // No auto-lock while the app is on screen; it comes back in the background.
            .onChange(of: scenePhase, initial: true) { _, phase in ScreenAwake.follow(phase) }
            // Push: ask the system where it stands each time the app comes back, and give the server this phone's token and muted kinds.
            .task(id: scenePhase) {
                if scenePhase == .active {
                    await push.refreshAccess()
                    await push.handle(.appActive)
                }
            }
            .onChange(of: account.isSignedIn, initial: true) { _, signedIn in if signedIn { Task { await push.handle(.signedIn) } } }
            .onChange(of: push.settings.muted, initial: true) { _, _ in Task { await push.mutesChanged() } }
            // A tapped push opens the part of the app it is about. A report or a moved date first opens the group it is in, as a tap on
            // Home or Groups does, then its page. Initial, for a tap that launched the app.
            .onChange(of: push.opened, initial: true) { _, _ in openPush() }
            // Add my services to Calendar: written again whenever the schedule or this person's parts change.
            .task(
                id: CalendarKey(
                    groups: store.calendarGroups, synced: store.isSynced, me: store.me.key, team: store.teamName, link: calendar.link, phase: scenePhase)
            ) {
                calendar.refresh(from: store)
            }
            .songConflictAlert(duringSet: { run.isPlaying }, answer: { nav.answer($0, with: $1, in: store) })
    }

    /// Asks for stage mode, from a Start button, a link, a widget, Siri or the Stage Focus. A person on first run, or a date with no songs, has
    /// nothing to play, so the request ends there. Any of them can come while an alert or a sheet is opening or open, and a set started then
    /// could play with nothing on the screen, so the start waits until none is on its way, a set first closes a sheet of a page's own, and once it
    /// began the app looks whether it is there.
    private func startStage(on dateID: String?, index: Int = 0) {
        let asked = Date()
        Task {
            await Panels.atRest()
            let date = store.isJustMe ? nil : (dateID ?? store.nextDate.id)
            let ids = store.identity == nil ? [] : store.stageSongs(on: date).map(\.id)
            if !run.isPlaying, !ids.isEmpty, forms.form == nil { await Panels.closeAPagesOwn() }
            let answer = run.start(dateID: date, songIDs: ids, firstRun: store.identity == nil, index: index, practice: store.isPassedDate(date))
            if answer == .refused(.noSongs) { nothingToPlay = true }
            guard answer == .none else { return }
            if !run.isPractice { run.joinLeader(leaderFollow(for: date)) }
            store.noteStageStarted()
            StageSession.requestedAt = asked
            Analytics.shared.signal(.stageModeUsed)
            await cover.show(run) { if forms.form == nil { await Panels.closeAPagesOwn() } }
        }
    }

    /// Follow-the-leader for a published date of a group: a leader sends their page turns, anyone else follows them. Just me, a draft,
    /// a date the server has not heard of and a phone with no sign-in play from the phone alone.
    private func leaderFollow(for dateID: String?) -> LeaderFollow? {
        guard let dateID, !store.isJustMe, store.isSynced, let church = store.account?.church else { return nil }
        let id = store.currentServiceID(dateID)
        guard SavedState.isServerID(id), store.teamSees(date: id) else { return nil }
        let link = ServerLiveLink(api: account.api, path: "churches/\(church.id.uuidString)/sundays/\(id)/live")
        return LeaderFollow(
            role: church.role.isLeader ? .leader : .follower, link: link,
            queueEnd: { [store] in store.enqueue(.liveEnd(id, run: $0.name)) },
            cancelEnd: { [store] in store.takeBackLiveEnd(on: id) }
        )
    }

    /// A tapped push opens the part of the app it is about, once no set is running: a set in progress is never moved to another group.
    private func openPush() {
        guard !run.isPlaying, let opened = push.opened else { return }
        push.opened = nil
        let current = store.account?.church?.id
        let group = store.group(holdingDate: opened.date, team: opened.team).flatMap { $0 == current ? nil : $0 }
        let church = opened.church.flatMap { c in c != (group ?? current) && store.groups.contains(where: { $0.id == c }) ? c : nil }
        leave(to: opened.section, changesGroup: group != nil || church != nil, opensPage: opened.page != nil) {
            for id in [group, church].compactMap({ $0 }) {
                store.open(group: id)
                Task { await account.refresh() }
            }
            show(opened.section)
            // The chart's column beside This Sunday keeps its song; a stack opens the page alone.
            let keepsSong = layout == .pad && LineupHome(store) == .thisSunday
            switch store.identity == nil || store.isJustMe ? nil : opened.page {
            case .date(let id): nav.send(.pushed(.date(id), keepsSong: keepsSong))
            case .event(let id): nav.send(.pushed(.event(id), keepsSong: keepsSong))
            // The group's page takes it to its review list (`GroupsTab`, `TeamScreen`).
            case .reports: push.page = .reports
            case nil: push.page = nil
            }
        }
    }

    /// On iPad a change of section or group takes down the screen that holds work, so it asks first; iPhone tabs keep theirs. A page a push
    /// opens replaces its section's stack on either, so that asks too.
    private func leave(to next: AppSection, changesGroup: Bool = false, opensPage: Bool = false, _ proceed: @escaping () -> Void) {
        guard opensPage || (sizeClass != .compact && (next != section || changesGroup)) else {
            proceed()
            return
        }
        leaveGate.request(proceed)
    }

    /// The songs of the next lineup, the charts they have and what names their recording (a pick, else their links), while the app is open.
    private var lineupTimingWanted: [String]? {
        guard scenePhase == .active else { return nil }
        return store.stageSongs(on: store.nextDate.id).compactMap { store.song($0.id) }.compactMap { song in
            ChordTimer.chartHash(of: song) + song.id
                + (TimingPick.current(for: song.id)?.id ?? TimingPick.lineupLinks(of: song.id, in: store).map(\.id).joined(separator: ","))
        }
    }

    private func timeLineupAhead() async {
        guard lineupTimingWanted != nil else { return }
        for song in store.stageSongs(on: store.nextDate.id).compactMap({ store.song($0.id) }) {
            let pick = await TimingPick.resolved(for: song, in: store, apple: appleMusic)
            guard !Task.isCancelled else { return }
            chordTimer.want(song, pick: pick, priority: .ahead)
        }
    }

    /// The launch route `stage` opens stage mode on the song `-plState stageSong=` names.
    private func launchStage() {
        guard !launchedStage, LaunchRoute.current.stage else { return }
        launchedStage = true
        let index = LaunchState.current.int("stageSong").map { $0 - 1 } ?? 0
        let ids = store.identity == nil ? [] : store.stageSongs(on: store.nextDate.id).map(\.id)
        // `columns=` sets the staged song's column choice, as it does the routed song of a song page (pictures and tests of stage following 1 or 2).
        if let columns = LaunchState.current.int("columns"), ids.indices.contains(index) { store.update(ids[index]) { $0.columns = columns } }
        // `spotify=demo` plays the demo recording for the staged song, as it does for the routed song of a song page.
        #if DEBUG
            if LaunchState.current["spotify"] == "demo", ids.indices.contains(index) { playback.showDemo(songID: ids[index]) }
        #endif
        startStage(on: nil, index: index)
    }

    private func reportScreen(_ section: AppSection) {
        if let screen = AnalyticsScreen(rawValue: section.rawValue) { Analytics.shared.screenOpened(screen) }
    }
}

/// The four actions the screens reach through the environment. The closures handed to the environment never change; `bind` points them at the
/// current view each time it redraws. Nothing observes the properties, so binding redraws nothing.
@MainActor final class ShellActions {
    private var startStageNow: (String?) -> Void = { _ in }
    private var openFirstRunNow: (FirstRunStep) -> Void = { _ in }
    private var openSectionNow: (AppSection, @escaping @MainActor () -> Void) -> Void = { _, _ in }
    private var askBeforeLosingGroupNow: (@escaping () -> Void) -> Void = { _ in }

    func bind(
        startStage: @escaping (String?) -> Void, openFirstRun: @escaping (FirstRunStep) -> Void,
        openSection: @escaping (AppSection, @escaping @MainActor () -> Void) -> Void, askBeforeLosingGroup: @escaping (@escaping () -> Void) -> Void
    ) {
        startStageNow = startStage
        openFirstRunNow = openFirstRun
        openSectionNow = openSection
        askBeforeLosingGroupNow = askBeforeLosingGroup
    }

    private(set) lazy var startStage = StartStageAction { [unowned self] id in self.startStageNow(id) }
    private(set) lazy var openFirstRun: @MainActor (FirstRunStep) -> Void = { [unowned self] step in self.openFirstRunNow(step) }
    private(set) lazy var openSection: @MainActor (AppSection, @escaping @MainActor () -> Void) -> Void = { [unowned self] section, arrive in
        self.openSectionNow(section, arrive)
    }
    private(set) lazy var askBeforeLosingGroup: @MainActor (@escaping () -> Void) -> Void = { [unowned self] proceed in self.askBeforeLosingGroupNow(proceed) }
}

/// Tells the place that a page under it is gone. A modifier of its own: it alone is drawn again as setlists and songs change.
private struct NavFollowsStore: ViewModifier {
    @Environment(AppNav.self) private var nav

    func body(content: Content) -> some View {
        content.onChange(of: nav.hasPagesThatLeft, initial: true) { _, left in if left { nav.send(.pagesLeft) } }
    }
}

private struct PlusKey: Equatable {
    var phase: ScenePhase
    var signedIn: Bool
}
private struct CalendarKey: Equatable {
    var groups: [CalendarGroup]
    var synced: Bool
    var me: PersonKey
    var team: String
    var link: CalendarLink
    var phase: ScenePhase
}

/// Launch argument `-plRoute sunday|schedule|lineup-editor|stage|library|tools|tools-<metronome|tuner>|team|team-<feed|schedule|members>|
/// settings|profile|notifications|gallery|gallery-<group>|song-<id>|lineup-song-<id>|date-<id>|event-<id>|song-editor|song-editor-<id>|combine|import|welcome|join`.
/// `lineup-song-<id>` opens the song from This Sunday, as the lineup plays it, with Mark ready and the leader's Share drawing switch.
struct LaunchRoute {
    /// The review of the files `-plImport` named, read by the app at launch before the route is built.
    nonisolated(unsafe) static var importReview: ImportReview?

    var section: AppSection = .lineup
    var settingsPath: [SettingsRoute] = []
    var libraryPath: [LibraryRoute] = []
    var sundayPath: [DateRoute] = []
    /// Not in `sundayPath`: the editor's page names the open group, which only the store knows.
    var opensLineupEditor = false
    var stage = false
    var toolSegment: ToolSegment?
    var teamSegment: TeamSegment?
    /// `welcome` or `join` opens first run even when the store already knows who this person is.
    var firstRun: FirstRunStep?

    var songID: String? {
        if case .song(let id)? = libraryPath.first { return id }
        if case .song(let id, _)? = sundayPath.first { return id }
        return nil
    }
    static var isRouted: Bool { UserDefaults.standard.string(forKey: "plRoute") != nil }

    static let current: LaunchRoute = {
        guard let raw = UserDefaults.standard.string(forKey: "plRoute") else { return LaunchRoute() }
        if raw == "schedule" { return LaunchRoute(section: .lineup, sundayPath: [.schedule]) }
        if raw == "stage" { return LaunchRoute(section: .lineup, stage: true) }
        if raw == "welcome" { return LaunchRoute(firstRun: .welcome) }
        if raw == "join" { return LaunchRoute(firstRun: .join) }
        if raw.hasPrefix("tools-") { return LaunchRoute(section: .tools, toolSegment: ToolSegment.allCases.first { $0.route == String(raw.dropFirst(6)) }) }
        if raw.hasPrefix("team-") { return LaunchRoute(section: .team, teamSegment: TeamSegment(rawValue: String(raw.dropFirst(5)).capitalized)) }
        if raw == "profile" { return LaunchRoute(section: .settings, settingsPath: [.profile]) }
        if raw == "notifications" { return LaunchRoute(section: .settings, settingsPath: [.notifications]) }
        if raw == "library-looks" { return LaunchRoute(section: .settings, settingsPath: [.libraryLooks]) }
        if raw == "stageFocus" { return LaunchRoute(section: .settings, settingsPath: [.stageFocus]) }
        if raw == "gallery" { return LaunchRoute(section: .settings, settingsPath: [.gallery]) }
        if raw.hasPrefix("gallery-"), let g = GalleryGroup(rawValue: String(raw.dropFirst(8))) {
            return LaunchRoute(section: .settings, settingsPath: [.gallery, .group(g)])
        }
        if raw == "lineup-editor" { return LaunchRoute(section: .lineup, opensLineupEditor: true) }
        if raw == "song-editor" { return LaunchRoute(section: .library, libraryPath: [.newSong(.mine)]) }
        if raw.hasPrefix("song-editor-") { return LaunchRoute(section: .library, libraryPath: [.songEditor(String(raw.dropFirst(12)))]) }
        if raw.hasPrefix("date-") { return LaunchRoute(section: .lineup, sundayPath: [.date(String(raw.dropFirst(5)))]) }
        if raw.hasPrefix("event-") { return LaunchRoute(section: .lineup, sundayPath: [.event(String(raw.dropFirst(6)))]) }
        if raw.hasPrefix("lineup-song-") { return LaunchRoute(section: .lineup, sundayPath: [.song(String(raw.dropFirst(12)))]) }
        if raw.hasPrefix("song-") { return LaunchRoute(section: .library, libraryPath: [.song(String(raw.dropFirst(5)))]) }
        if raw == "combine" { return LaunchRoute(section: .library, libraryPath: [.combine(.mine)]) }
        if raw == "import", let review = importReview { return LaunchRoute(section: .library, libraryPath: [.importReview(review, .mine)]) }
        return LaunchRoute(section: AppSection(rawValue: raw) ?? .lineup)
    }()
}

/// Stage mode's cover and what keeps it in step with the app: the set follows the lineup, nothing of ours shows over it, and a tapped
/// push waits for its end.
private struct StageRunHost: ViewModifier {
    let run: StageRun
    let cover: StageCover
    let launch: () -> Void
    let openPush: () -> Void
    @Environment(Store.self) private var store
    @Environment(PushModel.self) private var push
    @Environment(\.plPresentationCarry) private var carry

    private var playingSongIDs: [String]? { run.play.map { store.stageSongs(on: $0.dateID).map(\.id) } }

    func body(content: Content) -> some View {
        content
            .plFullScreenCover(
                isPresented: Binding(get: { run.isPlaying && cover.step != .ownPage }, set: { if !$0, cover.step == .settled { run.exit() } })
            ) { StageRunPage(run: run, cover: cover) }
            // The same page for when SwiftUI's does not come, given what every cover is given.
            .onChange(of: carry, initial: true) { _, carry in
                cover.makePage = { [run, cover] in
                    let page = UIHostingController(rootView: carry.apply(to: StageRunPage(run: run, cover: cover)))
                    // As SwiftUI's own, it leaves the app in the window: a root view taken out of it would no longer follow the run.
                    page.modalPresentationStyle = .overFullScreen
                    page.modalPresentationCapturesStatusBarAppearance = true
                    return page
                }
            }
            // The lineup changes under a running set (a sync, a leader's edit): the run follows at once and keeps the song on screen.
            .onChange(of: playingSongIDs) { _, ids in if let ids { run.lineupChanged(ids) } }
            .onChange(of: run.isPlaying, initial: true) { _, playing in
                push.holdsStage = playing
                if !playing {
                    cover.close()
                    openPush()
                }
            }
            .onAppear(perform: launch)
    }
}

private struct StageRunPage: View {
    let run: StageRun
    let cover: StageCover
    @Environment(Store.self) private var store
    /// The last set that played, kept so the page still draws it while it slides away.
    @State private var shown: StageRun.Play?

    /// The run's own songs are what the page draws, so they change in the same step as its position. Set labels come from the lineup, and
    /// only while it still matches (between a lineup change and the run following it, there are none).
    private func places(for play: StageRun.Play) -> [StagePlace] {
        store.stageSongs(on: play.dateID).map(\.id) == play.songIDs ? store.stageSets(on: play.dateID) : []
    }

    var body: some View {
        ZStack {
            if let play = run.play ?? shown {
                StageView(
                    songs: StageRun.songs(for: play.songIDs, lineup: store.stageSongs(on: play.dateID), library: store.song), places: places(for: play),
                    session: run.session, follow: run.follow, practice: run.isPractice
                ) { run.exit() }
            }
        }
        .background { StageCover.Mark(cover: cover) }
        .onChange(of: run.play, initial: true) { _, play in if let play { shown = play } }
    }
}

extension View {
    fileprivate func stageRun(_ run: StageRun, on cover: StageCover, launch: @escaping () -> Void, openPush: @escaping () -> Void) -> some View {
        modifier(StageRunHost(run: run, cover: cover, launch: launch, openPush: openPush))
    }
}
