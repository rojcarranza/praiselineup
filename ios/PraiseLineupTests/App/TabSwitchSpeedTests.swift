import Observation
import StarterSongs
import SwiftUI
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-567): switching tabs took 0.6 to 1.1 s in a church of 400 songs. Three parts of the fix change what the app answers, so they
/// are pinned here with the large church the speed test draws: a song found by id is the song the library holds, a chart's tags are read once
/// and read again after an edit, and the end of a sync round redraws no screen but the one that shows its time. The speeds themselves are
/// `PerformanceUITests.testTabSwitches`, in the full run.
/// Set from an observation's change handler, which is not on the main actor.
final class Flag: @unchecked Sendable { var value = false }

@MainActor
final class TabSwitchSpeedTests: XCTestCase {
    private func largeStore(songs: Int = 90) -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-speed-\(UUID().uuidString)")
        let store = Store(directory: dir, reset: true)
        store.seedTwoGroups()
        store.seedLargeChurch(songs: songs)
        return (store, dir)
    }

    func testFindingASongByIdAnswersWhatTheLibraryHolds() {
        let (store, dir) = largeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.mutate { state in
            // A starter whose tempo the team changed, and a bundled hymn a lineup adopted, as a signed-in church has.
            if let last = state.library.last(where: \.starter) { state.teamBpm[last.id] = 71 }
            state.sync?.adopted.insert(SampleGroup.bundled[0].id)
        }
        let state = store.state
        let library = state.library
        XCTAssertGreaterThan(library.count, 90)
        for song in library { XCTAssertEqual(state.song(song.id), song, "\(song.title)") }
        XCTAssertNil(state.song("no-such-song"))
        XCTAssertEqual(state.teamBpm.first.map { state.song($0.key)?.bpm }, 71, "the team's tempo shows on the song found by id")
    }

    func testASavedSongHidesTheStarterOfItsIdWhenFoundById() throws {
        let (store, dir) = largeStore(songs: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        var edited = try XCTUnwrap(SampleGroup.bundled.first)
        edited.title = "Edited here"
        store.mutate { $0.customSongs.append(edited) }
        XCTAssertEqual(store.state.song(edited.id)?.title, "Edited here")
        XCTAssertEqual(store.state.library.first { $0.id == edited.id }?.title, "Edited here")
    }

    func testTagsAreReadFromTheChartOnceAndAgainAfterAnEdit() {
        var song = SampleGroup.allStarters[0]
        song.chordPro = "{tag: Communion}\n{tag: Fast}\n" + song.chordPro
        XCTAssertEqual(song.tags, ChordPro.tags(in: song.chordPro))
        XCTAssertEqual(song.tags, ["Communion", "Fast"])
        XCTAssertEqual(song.tags, ["Communion", "Fast"], "a second read gives the same tags")
        song.chordPro = song.chordPro.replacingOccurrences(of: "{tag: Fast}\n", with: "{tag: Slow}\n")
        XCTAssertEqual(song.tags, ["Communion", "Slow"], "an edited chart is read again")
    }

    func testEndingASyncRoundRedrawsNoScreenThatReadsTheStore() {
        let (store, dir) = largeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let redrawn = Flag()
        withObservationTracking {
            _ = store.librarySongs.count
            _ = store.lineupDates().count
        } onChange: {
            redrawn.value = true
        }
        let ended = Date(timeIntervalSince1970: 1_800_000_000)
        let served = Date(timeIntervalSince1970: 1_799_999_000)
        store.recordSync(at: ended, since: served)
        XCTAssertFalse(redrawn.value, "the sync line's time is not what a list draws")
        XCTAssertEqual(store.lastSyncedAt, ended)
        XCTAssertEqual(store.since, served)
        XCTAssertEqual(Store(directory: dir).lastSyncedAt, ended, "the time is saved with the store")
    }

    func testThePageThatShowsWhenTheLastSyncEndedIsToldWhenAnotherRoundEnds() {
        let (store, dir) = largeStore(songs: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        let told = Flag()
        withObservationTracking {
            _ = store.lastSyncedAt
        } onChange: {
            told.value = true
        }
        store.recordSync(at: .now, since: nil)
        XCTAssertTrue(told.value)
    }

    /// Intent (issue #1492): a switch took two to four times as long once Home and Tools were drawn again with each one, hidden or not. The tabs are the
    /// iPhone's own, for each of the three pages Home opens on, drawn again on every switch as the root view draws them.
    func testATabSwitchDrawsNoTabAgainThatWasDrawnBefore() throws {
        let homes: [(LineupHome, (Store) -> Void)] = [(.thisSunday, { _ in }), (.severalGroups, { $0.seedTwoGroups() }), (.practice, { $0.startJustMe() })]
        for (home, seed) in homes {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-tabs-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            let store = Store(directory: dir)
            seed(store)
            XCTAssertEqual(LineupHome(store), home)
            let deps = try dependencies(store)
            let root = RootDraws()
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(
                rootView: TabsUnderTheRoot(root: root).environment(ImportRunHost()).modifier(AppObjects(deps: deps)))
            window.makeKeyAndVisible()
            defer { window.isHidden = true }

            let tour: [AppSection] = [.library, .tools, .lineup]
            let atStart = TabSwitchTiming.draws
            for tab in tour { show(tab, deps.nav) }
            for tab in tour { XCTAssertGreaterThan(TabSwitchTiming.draws[tab] ?? 0, atStart[tab] ?? 0, "\(tab) was never drawn") }
            // Just after the process starts SwiftUI drew a tab once more without the fault, so the tabs get a few tours to settle; with the
            // fault each tour draws them again.
            var drawnAgain: [AppSection: Int] = [:]
            for _ in 0..<5 {
                let (drawn, rootDrawn) = (TabSwitchTiming.draws, root.count)
                for tab in tour { show(tab, deps.nav) }
                XCTAssertGreaterThanOrEqual(root.count - rootDrawn, tour.count, "each switch draws what is above the tabs")
                drawnAgain = TabSwitchTiming.draws.merging(drawn) { $0 - $1 }.filter { $0.value > 0 }
                if drawnAgain.isEmpty { break }
            }
            XCTAssertEqual(drawnAgain, [:], "drawn again by three switches, with Home on \(home)")
        }
    }

    private func show(_ tab: AppSection, _ nav: AppNav) {
        nav.send(.tab(tab))
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
    }

    /// What the app is made of, around `store`: signed out, and with nothing kept outside a suite of this test.
    private func dependencies(_ store: Store) throws -> AppDependencies {
        let suite = "TabSwitchSpeedTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        let gate = LeaveGate()
        let recordings = RecordingSession()
        return AppDependencies(
            settings: DisplaySettings(defaults: defaults), store: store, account: account, sync: SyncEngine(store: store, account: account),
            plus: PlusModel(store: store, account: account, storefront: FakeStorefront(mode: "ok"), reportsToServer: false),
            appStatus: AppStatusModel(account: account, defaults: defaults), recentlyOpened: RecentlyOpened(defaults: defaults), libraryNav: LibraryNav(),
            leaveGate: gate, nav: AppNav(facts: NavFacts(store: store, gate: gate)), push: PushModel(settings: NotificationSettings(defaults: defaults)),
            calendar: CalendarSync(defaults: defaults), spotify: SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage()),
            playback: SpotifyPlayback(remote: DemoRemote(), installed: { false }, session: recordings),
            appleMusic: AppleMusicPlayback(
                service: DemoAppleMusic(), library: DemoAppleMusicLibrary(), releases: DemoAppleMusicReleases(), session: recordings),
            recordings: recordings, chordTimer: ChordTimer(), diagnostics: nil, songLaunch: SongLaunch(), songEditorDemo: nil, firstRunRoute: nil,
            inviteCode: nil)
    }
}

@MainActor private final class RootDraws {
    private(set) var count = 0
    func drew() -> Int {
        count += 1
        return count
    }
}

/// Stands where the root view does: drawn again on each switch, and handing the tabs closures that hold something else each time, since SwiftUI
/// drew no tab again for new closures that held the same.
private struct TabsUnderTheRoot: View {
    let root: RootDraws
    @Environment(AppNav.self) private var nav

    private func opened(_ draw: Int) { XCTFail("no switch opens stage mode or first run, handed over in draw \(draw)") }

    var body: some View {
        let _ = nav.tab
        let draw = root.drew()
        PhoneShell(onStage: { opened(draw) }, onGroups: { _ in opened(draw) })
    }
}

/// The objects the app puts in the environment of every screen.
private struct AppObjects: ViewModifier {
    let deps: AppDependencies

    func body(content: Content) -> some View {
        content
            .environment(deps.settings).environment(deps.store).environment(deps.account).environment(deps.account.photos).environment(deps.sync)
            .environment(deps.plus).environment(deps.appStatus).environment(PracticeModel.shared).environment(deps.recentlyOpened)
            .environment(deps.libraryNav).environment(deps.leaveGate).environment(deps.nav).environment(deps.push).environment(deps.calendar)
            .environment(deps.spotify).environment(deps.playback).environment(deps.appleMusic).environment(deps.recordings)
            .environment(deps.chordTimer)
    }
}
