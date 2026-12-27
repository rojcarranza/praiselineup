// an erase leaving no copy of the person's store file when the phone refuses to write the emptied one (`FullPhoneEraseTests`)

import AVFoundation
import Foundation
import Testing

@testable import Domain
@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (VISION.md: "Start over leaves none of the person's songs, choices or marks on the device"; the bug: on a phone with no free space
/// the emptied store could not be written over the old file, so the next launch showed the person's songs again): an erase leaves no store
/// file behind when that write is refused.
@MainActor
@Suite(.serialized)
final class FullPhoneEraseTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-full-phone-\(UUID().uuidString)", isDirectory: true)
    private let suite = "pl-full-phone-\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    private var folder: [String] { get throws { try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() } }

    deinit {
        try? FileManager.default.removeItem(at: dir)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// Makes the folder answer as a full disk does: a new file is refused, so an atomic write is too, and a delete still works. File modes
    /// cannot say this, since a folder that is not writable refuses deletes as well, so it takes an access control list. On a folder its `write`
    /// means adding a file; `acl_from_text` does not read `add_file`, the name `chmod` has for it.
    private func refuseNewFiles() throws {
        let everyone = "group:ABCDEFAB-CDEF-ABCD-EFAB-CDEF0000000C:everyone:12"
        let list = try #require(acl_from_text("!#acl 1\n\(everyone):deny:write\n"))
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        try #require(acl_set_file(dir.path, ACL_TYPE_EXTENDED, list) == 0, "the folder took no access control list: errno \(errno)")
        #expect(throws: CocoaError.self, "the folder still takes a write") {
            try Data().write(to: dir.appendingPathComponent("church.json"), options: .atomic)
        }
    }

    /// The erase as `AppDependencies` joins it to the store.
    private func joinErase(to store: Store) {
        let timer = ChordTimer(store: ChordTimingStore(file: nil))
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        let erase = DeviceErase(
            storeFile: StoreFile.url(in: dir), chordTimer: timer, recentlyOpened: RecentlyOpened(defaults: defaults),
            settings: DisplaySettings(defaults: defaults),
            metronome: MetronomeEngine(defaults: defaults, engine: AVAudioEngine(), managesSession: false), stageFocus: StageFocusState(defaults: defaults),
            calendar: CalendarSync(defaults: defaults), push: PushModel(settings: NotificationSettings(defaults: defaults)),
            spotify: SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage()), playback: SpotifyPlayback(remote: DemoRemote(), installed: { true }),
            appStatus: AppStatusModel(account: account, defaults: defaults),
            analytics: Analytics(appID: "APP-1", defaults: defaults, signedIn: { false }, send: { _ in }), practice: PracticeModel(defaults: defaults),
            defaults: defaults, groupDefaults: nil, appIcon: { _ in })
        store.onWiped = { erase.run() }
    }

    @Test func startOverLeavesNoStoreFileWhenTheEmptiedOneCannotBeWritten() throws {
        let store = Store(directory: dir, listenDefaults: defaults)
        joinErase(to: store)
        store.startJustMe()
        #expect(
            store.add(
                Song(
                    id: "mine-1", title: "Amazing Grace", artist: "John Newton", key: "G", time: "3/4", bpm: 72,
                    chordPro: "{start_of_verse: Verse 1}\nA[G]mazing grace, how [C]sweet the [G]sound\n{end_of_verse}")))
        try #require(try folder == ["church.json"], "the person's songs are on the phone")
        try refuseNewFiles()

        store.wipe()

        #expect(try folder == [], "the old store file outlived Start over")
        let nextLaunch = Store(directory: dir, listenDefaults: defaults)
        #expect(nextLaunch.state.customSongs.map(\.title) == [], "the next launch shows the person's songs again")
        #expect(!nextLaunch.isJustMe, "the next launch opens past Welcome")
    }
}
