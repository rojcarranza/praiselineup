// an erase leaving no copy of the person's store file, nor of the lists the widget, the share panel and the reminder read, and a group that
// leaves the phone leaving none of those lists either, when the phone refuses to write the emptied ones (`FullPhoneEraseTests`)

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
    private let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("pl-full-phone-tmp-\(UUID().uuidString)", isDirectory: true)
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
            chordTimer: timer, recentlyOpened: RecentlyOpened(defaults: defaults),
            settings: DisplaySettings(defaults: defaults),
            metronome: MetronomeEngine(defaults: defaults, engine: AVAudioEngine(), managesSession: false), stageFocus: StageFocusState(defaults: defaults),
            calendar: CalendarSync(defaults: defaults), push: PushModel(settings: NotificationSettings(defaults: defaults)),
            spotify: SpotifyAccount(clientID: "cid", storage: MemorySpotifyStorage()), playback: SpotifyPlayback(remote: DemoRemote(), installed: { true }),
            appStatus: AppStatusModel(account: account, defaults: defaults),
            analytics: Analytics(appID: "APP-1", defaults: defaults, signedIn: { false }, send: { _ in }), photos: account.photos,
            practice: PracticeModel(defaults: defaults), defaults: defaults, groupDefaults: nil, groupFolder: group, forgetWebPages: {},
            temporaryFolder: temporary, reloadWidgets: { [unowned self] in widgetReads.append(NextDateSnapshot.read(in: group)) }, appIcon: { _ in })
        erase.follow(store)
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
        try #require(try files(in: dir).contains("church.json"), "the person's songs are on the phone")
        try refuseNewFiles(in: dir)

        store.wipe()

        #expect(try files(in: dir) == [], "the old store file outlived Start over")
        let nextLaunch = Store(directory: dir, listenDefaults: defaults)
        #expect(nextLaunch.state.customSongs.map(\.title) == [], "the next launch shows the person's songs again")
        #expect(!nextLaunch.isJustMe, "the next launch opens past Welcome")
    }

    private static let band = GroupDTO(
        id: UUID(uuidString: "5B0F5B0E-2C55-4A0B-9A39-0B6D8E9C1F11")!, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .churchAdmin,
        kind: .band)
    private static let otherBand = GroupDTO(
        id: UUID(uuidString: "0C9E2C6B-7A41-4B52-8D0E-3F5A1B7C2D22")!, name: "Hope Street", country: "", ccliLicenceNumber: nil, role: .churchAdmin,
        kind: .band)

    private static let bandSong = "22222222-2222-2222-2222-222222222222"

    /// Ruth's phone: she leads The Wanderers, whose next gig plays Rising Sun, and the three lists in the app group's folder say so.
    private func ruthsStore() throws -> Store {
        let store = Store(directory: dir, listenDefaults: defaults)
        joinErase(to: store)
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true), church: Self.band))
        store.mutate { $0.sync = SyncState(churchID: Self.band.id) }
        let song = Song(
            id: Self.bandSong, title: "Rising Sun", artist: "", key: "E", time: "4/4", bpm: 120, chordPro: "[E]Rise")
        #expect(store.add(song, to: .group(Self.band.id)))
        let gig = store.planDate(kind: .gig, date: .now.addingTimeInterval(86400 * 2), place: "The Pavilion", sets: [], assignments: [:])
        store.saveLineup(Lineup(entries: [LineupEntry(songID: song.id)]), for: gig.id, publish: true)
        for list in writeLists(from: store) { try list.get() }
        try #require(NextDateSnapshot.read(in: group)?.songs.map(\.title) == ["Rising Sun"], "the widget shows the band's song")
        try #require(AddToSnapshot.read(in: group)?.groups.map(\.name) == ["The Wanderers"], "the share panel offers the band")
        try #require(ReminderSongs.read(in: group)?.titles[song.id] == "Rising Sun", "the reminder can name the band's song")
        return store
    }

    /// The writes the app's views make when what a list shows changes.
    private func writeLists(from store: Store) -> [Result<Void, Error>] {
        [
            Result { try WidgetSnapshot.make(from: store).write(in: group) },
            Result { try SharedSongsSnapshot.make(from: store).write(in: group) },
            Result { try ReminderSongsFile.make(from: store).write(in: group) },
        ]
    }

    /// The widget, the share panel and the day-before reminder read a list each from the app group's folder, which the app writes again from
    /// the emptied store after the erase.
    @Test func startOverLeavesNoListInTheAppGroupWhenTheEmptiedOnesCannotBeWritten() throws {
        let store = try ruthsStore()
        try refuseNewFiles(in: group)

        store.wipe()
        let after = writeLists(from: store)

        #expect(after.allSatisfy { (try? $0.get()) == nil }, "the phone took a new file")
        #expect(try files(in: group) == [], "an old list outlived Start over")
        #expect(widgetReads == [nil], "the widget is asked once to read again, after the old list has gone")
    }

    enum Leaving: CaseIterable { case signOutKeepingSongs, signInEnded, left, takenOut }

    /// The lists as `AppDependencies` joins them to the store.
    private func followLists(of store: Store) -> AppGroupLists {
        let lists = AppGroupLists(folder: group, reloadWidgets: { [unowned self] in widgetReads.append(NextDateSnapshot.read(in: group)) })
        lists.follow(store)
        return lists
    }

    /// The lists catch up in a task of their own, which the change to the store queues.
    private func waitUntil(_ lists: AppGroupLists, haveCaughtUpWith store: Store) async throws {
        let start = ContinuousClock.now
        while lists.groups != Set(store.groups.map(\.id)) {
            try #require(ContinuousClock.now - start < .seconds(20), "the lists never caught up with the group that left")
            await Task.yield()
        }
    }

    /// Intent (docs/PRD.md 6.6, rule 1: "A group's songs, dates and feed are shown to nobody outside the group"; the bug: signing out with Keep
    /// my songs erases nothing outside the store, so on a phone with no free space the widget, the share panel and the reminder kept the group's
    /// old lists): however the group leaves the phone, no list that names it stays.
    @Test(arguments: Leaving.allCases)
    func aGroupThatLeavesAFullPhoneLeavesNoListInTheAppGroup(_ leaving: Leaving) async throws {
        let store = try ruthsStore()
        let account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), photosDirectory: nil)
        let lists = followLists(of: store)
        try refuseNewFiles(in: group)

        switch leaving {
        case .signOutKeepingSongs: await account.signOut(.keepSongs)
        case .signInEnded: account.signOut()
        case .left: store.removeGroup(Self.band.id)
        case .takenOut: store.reconcileGroups([])
        }
        try await waitUntil(lists, haveCaughtUpWith: store)
        let after = writeLists(from: store)

        #expect(after.allSatisfy { (try? $0.get()) == nil }, "the phone took a new file")
        #expect(try files(in: group) == [], "a list outlived the group")
        #expect(widgetReads == [nil], "the widget is asked once to read again, after the old list has gone")
    }

    /// Intent (docs/TECH-SPEC.md section 7: `AppGroupLists` deletes the lists "before it writes them again without the group"; the views write a
    /// list only when what it shows changes, so one that never named the group that left would stay deleted): the group that stays is still in
    /// every list.
    @Test func aGroupThatLeavesTakesNothingOfTheGroupThatStays() async throws {
        let store = try ruthsStore()
        store.reconcileGroups([Self.band, Self.otherBand])
        for list in writeLists(from: store) { try list.get() }
        try #require(AddToSnapshot.read(in: group)?.groups.map(\.name) == ["Hope Street", "The Wanderers"], "the share panel offers both bands")
        let lists = followLists(of: store)

        store.removeGroup(Self.otherBand.id)
        try await waitUntil(lists, haveCaughtUpWith: store)

        #expect(AddToSnapshot.read(in: group)?.groups.map(\.name) == ["The Wanderers"])
        #expect(NextDateSnapshot.read(in: group)?.songs.map(\.title) == ["Rising Sun"])
        #expect(ReminderSongs.read(in: group)?.titles[Self.bandSong] == "Rising Sun")
        #expect(widgetReads.map { $0?.songs.map(\.title) } == [["Rising Sun"]], "the widget reads again once the list is back")
    }
}
