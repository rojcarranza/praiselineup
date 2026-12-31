// an erase leaving none of the person's choices kept on the device or showing on screen, in the app's settings or the
// app group's, no song waiting from the share panel and no web answer (`DeviceEraseTests`); answers still on their way are
// in the cases of R23 (`proofs/cases/R23_cases.py`)

import AVFoundation
import WebKit
import XCTest

@testable import Domain
@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (the Start over question: "This erases your songs, your setlist and your settings from this iPhone"; the privacy page: Start over
/// erases everything on this device): erasing this device leaves none of the person's choices behind, kept on it or on screen, so the app
/// reads as a new install. Start over and a sign-out or deletion that erases all run `Store.wipe`, which runs this erase.
@MainActor
final class DeviceEraseTests: XCTestCase {
    private let appSuite = "DeviceEraseTests-app-\(UUID().uuidString)"
    private let groupSuite = "DeviceEraseTests-group-\(UUID().uuidString)"
    private var timings: URL!
    private var groupFolder: URL!

    override func setUp() async throws {
        timings = FileManager.default.temporaryDirectory.appendingPathComponent("DeviceEraseTests-\(UUID().uuidString).json")
        groupFolder = FileManager.default.temporaryDirectory.appendingPathComponent("DeviceEraseTests-group-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: appSuite)
        UserDefaults.standard.removePersistentDomain(forName: groupSuite)
        try? FileManager.default.removeItem(at: timings)
        try? FileManager.default.removeItem(at: groupFolder)
    }

    /// The calendar this device cannot reach: Calendar access was never given.
    private final class NoCalendarAccess: CalendarWriting {
        var hasAccess: Bool { false }
        func requestAccess() async -> Bool { false }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String { "" }
        func remove(_ id: String) {}
    }

    func testErasingThisDeviceLeavesNoneOfThePersonsChoicesBehind() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: appSuite))
        let group = try XCTUnwrap(UserDefaults(suiteName: groupSuite))
        // Choices kept from before this launch: the calendar switch, the app owner and an announcement closed.
        defaults.set(true, forKey: "calendarOn")
        defaults.set("3FB299AB-4019-42AF-B2B2-5CA463ED2D9A", forKey: "plAppOwnerAccount")
        defaults.set(["0F6D5C0A-6A59-4D0C-9E0D-1D6F2C9B7A11"], forKey: "plDismissedAnnouncements")
        defaults.set(Data(#"{"flags":[{"key":"backing-band","enabled":true}],"groupFlags":[]}"#.utf8), forKey: "plLastKnownSwitches")

        try Data("{}".utf8).write(to: timings)
        let chordTimer = ChordTimer(store: ChordTimingStore(file: timings))
        let recent = RecentlyOpened(defaults: defaults)
        recent.opened("amazing-grace")
        let settings = DisplaySettings(defaults: defaults)
        settings.choose(.drums)
        settings.appearance = .dark
        settings.stageAppearance = .light
        settings.lightTheme = "sunrise"
        settings.smallestTextSize = 17
        settings.lastEditScope = .all
        settings.diagramInstrument = .ukulele
        defaults.set("Dark", forKey: "stageAppearance")
        let metronome = MetronomeEngine(defaults: defaults, engine: AVAudioEngine(), managesSession: false)
        metronome.sound = .drums
        metronome.volume = 0.3
        TunerChoice(kind: .ukulele, tuning: TunerKind.ukulele.standardTuning).store(in: defaults)
        TunerReference.store(432, in: defaults)
        TunerSound.store(false, in: defaults)
        let focus = StageFocusState(defaults: defaults)
        focus.turnOn(opensStage: false, hidesBadges: true)
        let calendar = CalendarSync(writer: NoCalendarAccess(), defaults: defaults)
        let notifications = NotificationSettings(defaults: defaults)
        notifications.setMuted(.rota, true)
        let push = PushModel(settings: notifications)
        await push.handle(.token("ab12"))
        await push.handle(.signedIn)
        let tokens = SpotifyTokens(accessToken: "access", refreshToken: "refresh", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
        let spotifyStorage = MemorySpotifyStorage(tokens: tokens)
        let spotify = SpotifyAccount(clientID: "cid", storage: spotifyStorage)
        let playback = SpotifyPlayback(remote: DemoRemote(), installed: { true })
        playback.showDemo(songID: "amazing-grace")
        let store = Store(directory: nil, listenDefaults: defaults)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        let appStatus = AppStatusModel(account: account, defaults: defaults)
        let analytics = Analytics(appID: "APP-1", defaults: defaults, signedIn: { true }, send: { _ in })
        _ = analytics.body(for: .stageModeUsed)
        ShareHandOff.remember(.group(UUID()), in: group)
        let waiting = Song(
            id: "cho-amazinggrace", title: "Amazing Grace", artist: "John Newton", key: "G", time: "4/4", bpm: 80,
            chordPro: "{title: Amazing Grace}\n[G]Amazing grace")
        try ShareHandOff.write(SharedSongFile(song: waiting, target: .mine, savedAt: Date()), in: groupFolder)
        // The answer an earlier build's shared session kept, with the song's title in its address.
        let webAnswers = URLCache(memoryCapacity: 1 << 20, diskCapacity: 0)
        let lyrics = LRCLib.request(for: .init(title: "Amazing Grace", artist: "John Newton"))
        let response = try XCTUnwrap(HTTPURLResponse(url: XCTUnwrap(lyrics.url), statusCode: 200, httpVersion: nil, headerFields: nil))
        webAnswers.storeCachedResponse(CachedURLResponse(response: response, data: Data("[]".utf8)), for: lyrics)
        // What an earlier build let a shared web page keep. In a store of the test's own, since a launch in another test clears the app's.
        let pages = WKWebsiteDataStore.nonPersistent()
        let cookies = pages.httpCookieStore
        let cookie = HTTPCookie(properties: [.domain: "chords.example", .path: "/", .name: "visitor", .value: "7", .expires: Date.distantFuture])
        await cookies.setCookie(try XCTUnwrap(cookie))
        var icons: [String] = []

        // Each choice took, so the erase below has something to forget.
        XCTAssertEqual(settings.myPart, .drums)
        XCTAssertEqual(calendar.link, .blocked)
        XCTAssertTrue(spotify.isConnected)
        XCTAssertNotNil(playback.state, "a recording plays")
        XCTAssertEqual(push.device.muted, ["rota"])
        XCTAssertEqual(notifications.pushToken, "ab12")
        XCTAssertTrue(appStatus.isEnabled("backing-band"))
        XCTAssertNotNil(ShareHandOff.lastPick(in: group))
        XCTAssertEqual(ShareHandOff.pending(in: groupFolder).count, 1)
        XCTAssertNotNil(webAnswers.cachedResponse(for: lyrics))
        let kept = await cookies.allCookies()
        XCTAssertEqual(kept.map(\.name), ["visitor"])

        let erase = DeviceErase(
            chordTimer: chordTimer, recentlyOpened: recent, settings: settings, metronome: metronome, stageFocus: focus, calendar: calendar,
            push: push,
            spotify: spotify, playback: playback, appStatus: appStatus, analytics: analytics, photos: account.photos,
            defaults: defaults, groupDefaults: group, groupFolder: groupFolder, webAnswers: webAnswers,
            forgetWebPages: { await SharedPageWebView.clearKeptPages(of: pages) }, temporaryFolder: groupFolder, reloadWidgets: {},
            appIcon: { icons.append($0.id) })
        await erase.run().value

        // Nothing is kept on the device, in the app's settings or the app group's, as on a new install.
        XCTAssertEqual((defaults.persistentDomain(forName: appSuite) ?? [:]).keys.sorted(), [], "kept in the app's settings")
        XCTAssertEqual((group.persistentDomain(forName: groupSuite) ?? [:]).keys.sorted(), [], "kept in the app group's settings")
        XCTAssertFalse(FileManager.default.fileExists(atPath: timings.path), "the chord timings outlived the erase")
        XCTAssertEqual(ShareHandOff.pending(in: groupFolder).count, 0, "a song waiting from the share panel would be added to the emptied library")
        XCTAssertNil(webAnswers.cachedResponse(for: lyrics), "iOS still keeps the lyrics answer")
        let left = await cookies.allCookies()
        XCTAssertEqual(left.map(\.name), [], "a shared page's cookies outlived the erase")
        // On screen at once, each owner shows what a new install shows.
        XCTAssertEqual(recent.ids, [])
        XCTAssertEqual(settings.myPart, .chords)
        XCTAssertEqual(settings.plays, .guitar)
        XCTAssertEqual(settings.appearance, .automatic)
        XCTAssertEqual(settings.stageAppearance, .sameAsApp)
        XCTAssertEqual(settings.smallestTextSize, 14)
        XCTAssertEqual(settings.lightTheme, PLLightTheme.defaultID)
        XCTAssertEqual(settings.lastEditScope, .me)
        XCTAssertEqual(settings.diagramInstrument, .guitar)
        XCTAssertEqual(icons, [PLLightTheme.defaultID], "the app icon goes back to the default theme's")
        XCTAssertEqual(metronome.sound, .click)
        XCTAssertEqual(metronome.volume, 0.8)
        XCTAssertNil(TunerChoice.stored(in: defaults))
        XCTAssertEqual(TunerReference.stored(in: defaults), 440)
        XCTAssertTrue(TunerSound.stored(in: defaults))
        XCTAssertFalse(focus.isOn)
        XCTAssertEqual(focus.badge(3), 3, "feed badges show")
        XCTAssertEqual(calendar.link, .off)
        XCTAssertNil(calendar.problem)
        XCTAssertEqual(notifications.muted, [])
        XCTAssertEqual(push.device.muted, [], "the next sign-in would register the phone with the old muted kinds")
        XCTAssertNil(playback.state, "the recording plays on after the erase")
        XCTAssertFalse(spotify.isConnected)
        XCTAssertNil(spotifyStorage.tokens, "the Spotify sign-in outlived the erase")
        XCTAssertNil(appStatus.ownerID)
        XCTAssertFalse(appStatus.isEnabled("backing-band"))
        XCTAssertNil(ShareHandOff.lastPick(in: group))
    }
}
