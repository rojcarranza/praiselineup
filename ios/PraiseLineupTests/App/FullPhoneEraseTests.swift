// an erase leaving no copy of the person's store file, nor of the lists the widget, the share panel and the reminder read,
// when the phone refuses to write the emptied ones (`FullPhoneEraseTests`)

import AVFoundation
import Foundation
import Testing

@testable import Domain
@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (VISION.md: "Start over leaves none of the person's songs, choices or marks on the device"; the bug: on a phone with no free space
/// the emptied store could not be written over the old file, so the next launch showed the person's songs again, and neither could the app
/// group's three lists, so the widget did too): an erase leaves none of these files behind when those writes are refused.
@MainActor
@Suite(.serialized)
final class FullPhoneEraseTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-full-phone-\(UUID().uuidString)", isDirectory: true)
    /// Stands in for the app group's folder: the app's own is shared by every test on the simulator.
    private let group = FileManager.default.temporaryDirectory.appendingPathComponent("pl-full-phone-group-\(UUID().uuidString)", isDirectory: true)
    private let suite = "pl-full-phone-\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    /// What the widget would read each time the erase asked it to read again.
    private var widgetReads: [NextDateSnapshot?] = []

    init() throws {
        try FileManager.default.createDirectory(at: group, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.removeItem(at: group)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func files(in folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    /// Makes the folder answer as a full disk does: a new file is refused, so an atomic write is too, and a delete still works. File modes
    /// cannot say this, since a folder that is not writable refuses deletes as well, so it takes an access control list. On a folder its `write`
    /// means adding a file; `acl_from_text` does not read `add_file`, the name `chmod` has for it.
    private func refuseNewFiles(in folder: URL) throws {
        let everyone = "group:ABCDEFAB-CDEF-ABCD-EFAB-CDEF0000000C:everyone:12"
        let list = try #require(acl_from_text("!#acl 1\n\(everyone):deny:write\n"))
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        try #require(acl_set_file(folder.path, ACL_TYPE_EXTENDED, list) == 0, "the folder took no access control list: errno \(errno)")
        #expect(throws: CocoaError.self, "the folder still takes a write") {
            try Data().write(to: folder.appendingPathComponent("new.json"), options: .atomic)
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
            defaults: defaults, groupDefaults: nil, groupFolder: group,
            reloadWidgets: { [unowned self] in widgetReads.append(NextDateSnapshot.read(in: group)) }, appIcon: { _ in })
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
        try #require(try files(in: dir) == ["church.json"], "the person's songs are on the phone")
        try refuseNewFiles(in: dir)

        store.wipe()

        #expect(try files(in: dir) == [], "the old store file outlived Start over")
        let nextLaunch = Store(directory: dir, listenDefaults: defaults)
        #expect(nextLaunch.state.customSongs.map(\.title) == [], "the next launch shows the person's songs again")
        #expect(!nextLaunch.isJustMe, "the next launch opens past Welcome")
    }

    /// The widget, the share panel and the day-before reminder read a list each from the app group's folder, which the app writes again from
    /// the emptied store after the erase.
    @Test func startOverLeavesNoListInTheAppGroupWhenTheEmptiedOnesCannotBeWritten() throws {
        let store = Store(directory: dir, listenDefaults: defaults)
        joinErase(to: store)
        let band = GroupDTO(
            id: try #require(UUID(uuidString: "5B0F5B0E-2C55-4A0B-9A39-0B6D8E9C1F11")), name: "The Wanderers", country: "", ccliLicenceNumber: nil,
            role: .churchAdmin, kind: .band)
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: band))
        store.mutate { $0.sync = SyncState(churchID: band.id) }
        let song = Song(
            id: "22222222-2222-2222-2222-222222222222", title: "Rising Sun", artist: "", key: "E", time: "4/4", bpm: 120, chordPro: "[E]Rise")
        #expect(store.add(song, to: .group(band.id)))
        let gig = store.planDate(kind: .gig, date: .now.addingTimeInterval(86400 * 2), place: "The Pavilion", sets: [], assignments: [:])
        store.saveLineup(Lineup(entries: [LineupEntry(songID: song.id)]), for: gig.id, publish: true)
        func writeLists() -> [Result<Void, Error>] {
            [
                Result { try WidgetSnapshot.make(from: store).write(in: group) },
                Result { try SharedSongsSnapshot.make(from: store).write(in: group) },
                Result { try ReminderSongsFile.make(from: store).write(in: group) },
            ]
        }
        for list in writeLists() { try list.get() }
        try #require(NextDateSnapshot.read(in: group)?.songs.map(\.title) == ["Rising Sun"], "the widget shows the band's song")
        try #require(AddToSnapshot.read(in: group)?.groups.map(\.name) == ["The Wanderers"], "the share panel offers the band")
        try #require(ReminderSongs.read(in: group)?.titles[song.id] == "Rising Sun", "the reminder can name the band's song")
        try refuseNewFiles(in: group)

        store.wipe()
        let after = writeLists()

        #expect(after.allSatisfy { (try? $0.get()) == nil }, "the phone took a new file")
        #expect(try files(in: group) == [], "an old list outlived Start over")
        #expect(widgetReads == [nil], "the widget is asked once to read again, after the old list has gone")
    }
}
