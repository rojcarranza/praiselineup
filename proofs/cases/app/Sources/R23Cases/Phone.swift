import AVFoundation
import Domain
import Foundation
import PracticeAudio

@testable import PraiseLineup

/// One phone in Just me: the app's own store, settings and lookups, joined to the erase as `AppDependencies` joins them. What a case's steps put
/// on it and what it still holds are read from its folders, its settings and the store the app would save next.
@MainActor
final class Phone {
    private let home: URL, group: URL, timings: URL
    private let appSuite = "r23-app-\(UUID().uuidString)", groupSuite = "r23-group-\(UUID().uuidString)"
    private let settings: UserDefaults, groupSettings: UserDefaults
    private let signIn = MemorySpotifyStorage()
    private let webAnswers = URLCache(memoryCapacity: 1 << 20, diskCapacity: 0)
    private let calendarAccess = PhoneCalendar()
    private var app: App
    /// Apps that were closed: what they wait for never arrives, and Swift does not let a wait go unanswered in silence.
    private static var closed: [Web] = []

    init(in home: URL) {
        self.home = home
        group = home.appendingPathComponent("group")
        timings = home.appendingPathComponent("ChordTimings.json")
        settings = UserDefaults(suiteName: appSuite)!
        groupSettings = UserDefaults(suiteName: groupSuite)!
        try! FileManager.default.createDirectory(at: group, withIntermediateDirectories: true)
        app = App(home, settings, groupSettings, group, timings, signIn, webAnswers, calendarAccess)
    }

    func putAway() {
        Self.closed.append(app.web)
        settings.removePersistentDomain(forName: appSuite)
        groupSettings.removePersistentDomain(forName: groupSuite)
    }

    /// One launch of the app.
    @MainActor
    private final class App: KeepsChoices {
        let web = Web()
        let store: Store, display: DisplaySettings, recent: RecentlyOpened, metronome: MetronomeEngine, focus: StageFocusState
        let calendar: CalendarSync, push: PushModel, spotify: SpotifyAccount, status: AppStatusModel, analytics: Analytics, practice: PracticeModel
        let timer: ChordTimer
        private let settings: UserDefaults
        private var timing = false, connecting = false

        init(
            _ home: URL, _ settings: UserDefaults, _ groupSettings: UserDefaults, _ group: URL, _ timings: URL, _ signIn: MemorySpotifyStorage,
            _ webAnswers: URLCache, _ calendarAccess: PhoneCalendar
        ) {
            self.settings = settings
            let folder = home.appendingPathComponent("store")
            PlayAlongLeftovers.removeOnce(base: folder, defaults: settings)
            store = Store(directory: folder, listenDefaults: settings)
            display = DisplaySettings(defaults: settings)
            recent = RecentlyOpened(defaults: settings)
            metronome = MetronomeEngine(defaults: settings, engine: AVAudioEngine(), managesSession: false)
            focus = StageFocusState(defaults: settings)
            calendar = CalendarSync(writer: calendarAccess, defaults: settings)
            push = PushModel(settings: NotificationSettings(defaults: settings))
            let web = web
            spotify = SpotifyAccount(clientID: "app", storage: signIn, transport: { (await web.data(for: $0), 200) })
            let account = AccountModel(
                store: store, storage: MemorySessionStorage(), photosDirectory: folder.appendingPathComponent("ProfilePhotos"))
            status = AppStatusModel(account: account, defaults: settings)
            analytics = Analytics(appID: "app", defaults: settings, signedIn: { true }, send: { _ in })
            practice = PracticeModel(defaults: settings)
            nonisolated(unsafe) let kept = settings
            timer = ChordTimer(
                store: ChordTimingStore(file: timings), lyrics: { try await LRCLib.lyrics(for: $0, send: Self.send(web)) },
                tempo: {
                    nonisolated(unsafe) let answers = RecordingTempo.Store(defaults: kept)
                    return try await RecordingTempo.lookup(for: $0, store: answers, send: Self.send(web))
                })
            let erase = DeviceErase(
                chordTimer: timer, recentlyOpened: recent, settings: display, metronome: metronome,
                stageFocus: focus, calendar: calendar, push: push, spotify: spotify, playback: SpotifyPlayback(), appStatus: status,
                analytics: analytics, photos: account.photos, practice: practice, defaults: settings, groupDefaults: groupSettings, groupFolder: group,
                webAnswers: webAnswers, forgetWebPages: {}, temporaryFolder: home.appendingPathComponent("tmp"), reloadWidgets: {}, appIcon: { _ in })
            erase.follow(store)
        }

        private nonisolated static func send(_ web: Web) -> @Sendable (URLRequest) async throws -> (Data, URLResponse) {
            { request in
                let data = await web.data(for: request)
                return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }

        /// As the song page times a song with no pick in Listen (`SongPageHooks.wantTiming`): find its recording, then time it.
        func time(_ song: String) {
            guard !timing, settings.object(forKey: RecordingFinder.Store.key) == nil else { return }
            timing = true
            web.start { [self] in
                let finder = RecordingFinder(store: .init(defaults: settings), send: Self.send(web), appleTracks: nil)
                let pick = await finder.find(songID: song, title: song, artist: Web.Song.artist, links: [])
                timer.want(Phone.song(song), pick: pick, priority: .shown)
                await timer.settled()
                timing = false
            }
        }

        func playlist(_ date: String) {
            web.start { [self] in
                let maker = SetlistPlaylistMaker(
                    library: MusicLibrary(web: web), recordings: RememberedRecordings(defaults: settings), playlists: RememberedPlaylists(defaults: settings))
                _ = try? await maker.make(
                    SetlistPlaylist(serviceID: date, name: date, description: "", entries: [.init(songID: "Grace", title: "Grace", links: nil)]))
            }
        }

        func connect() {
            guard !connecting else { return }
            connecting = true
            web.start { [self] in
                await spotify.connect { address in
                    let state = URLComponents(url: address, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
                    return URL(string: "\(SpotifyRequests.redirectURI)?code=c&state=\(state)")!
                }
                connecting = false
            }
        }

        func useSpotify() { web.start { [self] in _ = try? await spotify.validAccessToken() } }
    }

    static func song(_ id: String) -> Song {
        Song(id: id, title: id, artist: Web.Song.artist, key: "G", time: "4/4", bpm: 80, chordPro: "[G]la", own: true)
    }

    // MARK: The steps

    func make(_ step: [String]) async {
        let value = step.count > 1 ? step[1] : ""
        switch step[0] {
        case "save": save(value)
        case "plan":
            save(value)
            var setlist = app.store.setlist
            if !setlist.songIDs.contains(value) { setlist.songIDs.append(value) }
            app.store.saveSetlist(setlist)
        case "publish" where value == "full":
            FileManager.refuseNewFiles(true, in: group)
            for list in publish() where (try? list.get()) != nil { fatalError("a phone with no room took a list") }
            FileManager.refuseNewFiles(false, in: group)
        case "publish": for list in publish() { try! list.get() }
        case "note": app.store.setLineNote("softly", for: value, section: 0, line: 0)
        case "choose": await choose(value)
        case "open": app.recent.opened(value)
        case "pick": pick(value, for: step[2])
        case "share": try! ShareHandOff.write(SharedSongFile(song: Self.song(value), target: .mine, savedAt: Date()), in: group)
        case "read":
            let request = URLRequest(url: URL(string: "https://api.invalid/\(value)")!)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            webAnswers.storeCachedResponse(CachedURLResponse(response: response, data: Data("{}".utf8)), for: request)
        case "time": app.time(value)
        case "playlist": app.playlist(value)
        case "connect": app.connect()
        case "spotify": app.useSpotify()
        case "answer": app.web.answerOldest()
        case "front": app.store.pickUpSharedSongs(in: group)
        case "noaccess": calendarAccess.hasAccess = false
        case "relaunch": relaunch()
        case "unreadable":
            try! Data("no store".utf8).write(to: home.appendingPathComponent("store/church.json"))
            relaunch()
        case "erase" where value == "full":
            FileManager.refuseNewFiles(true, in: home.appendingPathComponent("store"))
            app.store.wipe()
            FileManager.refuseNewFiles(false, in: home.appendingPathComponent("store"))
        case "erase": app.store.wipe()
        default: fatalError("no step reads \(step)")
        }
        await app.web.rest()
    }

    private func save(_ song: String) {
        // First run asks first, on a new install and after Start over.
        if !app.store.isJustMe { app.store.startJustMe() }
        guard app.store.add(Self.song(song)) else { fatalError("the song was not saved") }
    }

    /// As `keepsWidgetCurrent` and `keepsShareTargetsCurrent` write the two lists, whose `publish` only logs a write the phone refused.
    private func publish() -> [Result<Void, Error>] {
        [
            Result { try WidgetSnapshot.make(from: app.store).write(in: group) },
            Result { try SharedSongsSnapshot.make(from: app.store).write(in: group) },
        ]
    }

    private func relaunch() {
        Self.closed.append(app.web)
        app = App(home, settings, groupSettings, group, timings, signIn, webAnswers, calendarAccess)
    }

    private func choose(_ choice: String) async {
        await Choices.make(choice, in: app, settings: settings, panel: groupSettings)
        guard choice == "calendar" else { return }
        let event = GroupEvent(id: "e1", title: "Rehearsal", startsAt: PLClock.now.addingTimeInterval(86_400))
        app.calendar.refresh(groups: [CalendarGroup(services: [], team: "Praise", events: [event], church: "Hope")], me: app.store.me.key)
    }

    private func pick(_ kind: String, for song: String) {
        let picks = RememberedRecordings(defaults: settings)
        let spotify = SpotifyTrack(uri: "spotify:track:1", title: song, artist: Web.Song.artist)
        let apple = AppleMusicTrack(id: "1", title: song, artist: Web.Song.artist, duration: 200)
        switch kind {
        case "link": picks.set(URL(string: "https://open.spotify.com/track/1"), for: song)
        case "spotify": picks.setTrack(spotify, for: song)
        case "apple": picks.setAppleTrack(apple, for: song)
        case "spotify-sing-along": picks.setSingAlongTrack(spotify, for: song)
        case "apple-sing-along": picks.setAppleSingAlongTrack(apple, for: song)
        case "sing-along": picks.setMode(.singAlong, for: song)
        default: fatalError("no pick is named \(kind)")
        }
    }

    // MARK: What is left

    /// Everything the phone keeps, by where it is kept, in order: in its folders and settings, and in the store the open app holds.
    var left: [String] {
        let folder = home.appendingPathComponent("store")
        // An erase saves nothing, so what it forgot to clear stands in no file until the next change is saved with it.
        var found = Self.held(app.store.state)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            if name.hasPrefix(StoreFile.keptPrefix) {
                found.insert("copy")
            } else if name == "church.json" {
                found.formUnion(Self.held(try! JSONDecoder().decode(SavedState.self, from: Data(contentsOf: folder.appendingPathComponent(name)))))
            } else if name != HeldMarks.folderName || !FileManager.default.subpaths(atPath: folder.appendingPathComponent(name).path)!.isEmpty {
                // The marks' folder is empty while nobody is signed in.
                found.insert("file/\(name)")
            }
        }
        for key in (settings.persistentDomain(forName: appSuite) ?? [:]).keys { found.insert("settings/\(key)") }
        for key in (groupSettings.persistentDomain(forName: groupSuite) ?? [:]).keys { found.insert("panel/\(key)") }
        for song in Self.listed(in: group).subtracting(Self.appsOwn) { found.insert(song) }
        for file in ShareHandOff.pending(in: group) { found.insert("shared/\(file.file.song.id)") }
        if let data = try? Data(contentsOf: timings) {
            for song in try! JSONDecoder().decode([String: ChordTimingStore.Entry].self, from: data).keys { found.insert("timing/\(song)") }
        }
        if signIn.tokens != nil { found.insert("sign-in/spotify") }
        for page in ["Grace", "Holy", "D1", "D2"]
        where webAnswers.cachedResponse(for: URLRequest(url: URL(string: "https://api.invalid/\(page)")!)) != nil { found.insert("web/\(page)") }
        return found.sorted()
    }

    private static func held(_ state: SavedState) -> Set<String> {
        var found = Set((state.ownSongs + state.looseRows.songs).map { "song/\($0.id)" })
        found.formUnion(state.lineNotes.filter { !$0.value.isEmpty }.keys.map { "note/\($0)" })
        found.formUnion((state.setlist?.songIDs ?? []).map { "setlist/\($0)" })
        return found.union(filled(state).map { "store/\($0)" })
    }

    /// The fields of the store that hold something, but for those read above and those that say how far the app has moved an earlier build's file.
    private static func filled(_ state: SavedState) -> [String] {
        let elsewhere = ["ownSongs", "setlist", "lineNotes", "membersByAccount", "heldSettingsCounted"]
        var state = state
        state.looseRows.songs = []
        // `Store.wipe` gives a new store the sample feed, with the time it was made.
        state.looseRows.team = SavedState().looseRows.team
        return zip(Mirror(reflecting: state).children, Mirror(reflecting: SavedState()).children)
            .filter { field, new in !elsewhere.contains(field.label!) && "\(field.value)" != "\(new.value)" }.map { $0.0.label! }
    }

    /// The songs the widget's and the share panel's lists name, whoever they are from.
    private static func listed(in group: URL) -> Set<String> {
        let panel = AddToSnapshot.read(in: group)?.held.flatMap(\.ids) ?? []
        return Set((NextDateSnapshot.read(in: group)?.songs ?? []).map { "widget/\($0.title)" } + panel.map { "add-to/\($0)" })
    }

    /// The songs the app itself puts in those lists on a new install, where nobody has added any.
    private static let appsOwn: Set<String> = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("new-install-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(directory: nil)
        try! WidgetSnapshot.make(from: store).write(in: folder)
        try! SharedSongsSnapshot.make(from: store).write(in: folder)
        return listed(in: folder)
    }()
}
