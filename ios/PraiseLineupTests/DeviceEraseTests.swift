// Moved from ios/README.md, where this suite was described (README line 99):
//
// an erase leaving none of the person's choices kept on the device or showing on screen, in the app's settings or the
// app group's (`DeviceEraseTests`)

import AVFoundation
import XCTest
@testable import PraiseLineup

/// Intent (the Start over question: "This erases your songs, your setlist and your settings from this iPhone"; the privacy page: Start over
/// erases everything on this device): erasing this device leaves none of the person's choices behind, kept on it or on screen, so the app
/// reads as a new install. Start over and a sign-out or deletion that erases all run `ChurchStore.wipe`, which runs this erase.
@MainActor
final class DeviceEraseTests: XCTestCase {
    private let appSuite = "DeviceEraseTests-app-\(UUID().uuidString)"
    private let groupSuite = "DeviceEraseTests-group-\(UUID().uuidString)"
    private var timings: URL!

    override func setUp() async throws {
        timings = FileManager.default.temporaryDirectory.appendingPathComponent("DeviceEraseTests-\(UUID().uuidString).json")
    }
    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: appSuite)
        UserDefaults.standard.removePersistentDomain(forName: groupSuite)
        try? FileManager.default.removeItem(at: timings)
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
        let focus = StageFocusState(defaults: defaults)
        focus.turnOn(opensStage: false, hidesBadges: true)
        let calendar = CalendarSync(writer: NoCalendarAccess(), defaults: defaults)
        let notifications = NotificationSettings(defaults: defaults)
        notifications.setMuted(.rota, true)
        let push = PushModel(settings: notifications)
        let tokens = SpotifyTokens(accessToken: "access", refreshToken: "refresh", expiresAt: .distantFuture, signedInAt: Date(), displayName: "Roj")
        let spotifyStorage = MemorySpotifyStorage(tokens: tokens)
        let spotify = SpotifyAccount(clientID: "cid", storage: spotifyStorage)
        let playback = SpotifyPlayback(remote: DemoRemote(), installed: { true })
        playback.showDemo(songID: "amazing-grace")
        let store = ChurchStore(directory: nil, listenDefaults: defaults)
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        let appStatus = AppStatusModel(account: account, defaults: defaults)
        let analytics = Analytics(appID: "APP-1", defaults: defaults, signedIn: { true }, send: { _ in })
        _ = analytics.body(for: .stageModeUsed)
        ShareHandOff.remember(.group(UUID()), in: group)
        var icons: [String] = []

        // Each choice took, so the erase below has something to forget.
        XCTAssertEqual(settings.myPart, .drums)
        XCTAssertEqual(calendar.link, .blocked)
        XCTAssertTrue(spotify.isConnected)
        XCTAssertNotNil(playback.state, "a recording plays")
        XCTAssertEqual(push.device.muted, ["rota"])
        XCTAssertTrue(appStatus.isEnabled("backing-band"))
        XCTAssertNotNil(ShareHandOff.lastPick(in: group))

        let erase = DeviceErase(
            chordTimer: chordTimer, recentlyOpened: recent, settings: settings, metronome: metronome, stageFocus: focus, calendar: calendar, push: push,
            spotify: spotify, playback: playback, appStatus: appStatus, analytics: analytics, defaults: defaults, groupDefaults: group,
            appIcon: { icons.append($0.id) })
        await erase.run().value

        // Nothing is kept on the device, in the app's settings or the app group's, as on a new install.
        XCTAssertEqual((defaults.persistentDomain(forName: appSuite) ?? [:]).keys.sorted(), [], "kept in the app's settings")
        XCTAssertEqual((group.persistentDomain(forName: groupSuite) ?? [:]).keys.sorted(), [], "kept in the app group's settings")
        XCTAssertFalse(FileManager.default.fileExists(atPath: timings.path), "the chord timings outlived the erase")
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
