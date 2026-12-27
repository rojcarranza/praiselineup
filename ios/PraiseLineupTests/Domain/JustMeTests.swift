import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.2 I): "A 31st song of your own saves like any other, and no purchase is shown", "A Just me player keeps their songs
/// when they later start or join a group", and Just me's songs stay on the device. The 30-song limit belongs to Plus, which is built and
/// switched off (PRD 9); the tests of the limit turn `Payments.enabled` on.
@MainActor
final class JustMeTests: XCTestCase {
    private func makeStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-justme-\(UUID().uuidString)"))
    }

    private func song(_ n: Int) -> Song {
        Song(
            id: "mine-\(n)", title: "Song \(n)", artist: "Me", key: "G", time: "4/4", bpm: 90,
            chordPro: "{start_of_verse: Verse 1}\n[G]La la [C]la\n{end_of_verse}")
    }

    /// Intent (PLS-320, the captain: "let's remove for payment for the app or purchase option"): PraiseLineup is free for now, so
    /// with the payment switch off nobody is stopped at 30 songs, in Just me or in a group.
    func testWithPaymentOffThereIsNoSongLimit() {
        Payments.enabled = false
        defer { Payments.enabled = false }
        let store = makeStore()
        store.startJustMe()
        for n in 1...31 { XCTAssertTrue(store.add(song(n))) }
        XCTAssertEqual(store.ownSongCount, 31)
        XCTAssertTrue(store.canAddOwnSong && store.canAddMine, "no limit, no Plus needed")
    }

    func testTheThirtyFirstOwnSongIsRefusedAndEditingStillSaves() {
        Payments.enabled = true
        defer { Payments.enabled = false }
        let store = makeStore()
        store.startJustMe()
        XCTAssertEqual(store.ownSongCount, 0, "the starter songs never count")
        for n in 1...30 { XCTAssertTrue(store.add(song(n))) }
        XCTAssertEqual(store.ownSongCount, 30)
        XCTAssertFalse(store.canAddOwnSong, "all 30 free songs are used")
        XCTAssertFalse(store.add(song(31)), "a 31st song of your own does not save")
        XCTAssertNil(store.song("mine-31"))
        var edited = song(7)
        edited.title = "Song 7, new words"
        XCTAssertTrue(store.add(edited), "editing a song you already have saves at 30 of 30")
        XCTAssertEqual(store.song("mine-7")?.title, "Song 7, new words")
        XCTAssertEqual(store.song("mine-7")?.own, true, "an edit keeps the song counted as your own")
        store.grantPlus()
        XCTAssertTrue(store.add(song(31)), "Plus lifts the limit")
    }

    func testSongsAddedForAChurchNeverCountAndNeverStopSaving() {
        let store = makeStore()  // no Just me choice: the sample church, where songs go to the church
        for n in 1...31 { XCTAssertTrue(store.add(song(n))) }
        XCTAssertEqual(store.ownSongCount, 0)
        XCTAssertTrue(store.canAddOwnSong)
    }

    func testJustMeSongsStayOnTheDeviceAndSurviveStartingAChurch() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-justme-\(UUID().uuidString)")
        let store = Store(directory: dir)
        store.startJustMe()
        XCTAssertEqual(store.identity?.name, "You", "Just me has an identity with no sign-in")
        store.add(song(1))
        XCTAssertTrue(store.outbox.isEmpty, "nothing is queued for a server")
        XCTAssertEqual(Store(directory: dir).ownSongCount, 1, "the song survives a relaunch")

        let user = UserDTO(id: UUID(), displayName: "Daniel Bakker", ageConfirmed16: true)
        let church = GroupDTO(id: UUID(), name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .churchAdmin)
        store.setAccount(AccountSnapshot(user: user, church: church))
        XCTAssertFalse(store.isJustMe, "a church replaces Just me")
        XCTAssertNotNil(store.song("mine-1"), "the player keeps their song")
        XCTAssertFalse(store.outbox.contains(.song("mine-1")), "and it is not sent to the church")
        XCTAssertTrue(store.add(song(2)), "songs added now go to the church")
        XCTAssertEqual(store.ownSongCount, 1)
        XCTAssertTrue(store.outbox.contains(.song("mine-2")))
    }

    func testTheSetlistPlaysInStageModeAndKeepsItsOrder() {
        let store = makeStore()
        store.startJustMe()
        store.saveSetlist(PersonalSetlist(name: "  Open mic, Friday ", songIDs: ["river-pray", "wayfaring", "scarborough"]))
        XCTAssertEqual(store.setlist.name, "Open mic, Friday")
        XCTAssertEqual(store.stageSongs(on: nil).map(\.id), ["river-pray", "wayfaring", "scarborough"])
        XCTAssertEqual(Store.setlistSummary(count: 5), "5 songs · about 20 minutes")
    }

    func testTheThreeCopyrightCheckedTraditionalSongsAreStarterSongsInTheirOwnKeys() {
        let store = makeStore()
        let keys = ["wayfaring": "Em", "scarborough": "Am", "river-pray": "D"]
        for (id, key) in keys {
            let s = store.song(id)
            XCTAssertEqual(s?.key, key, id)
            XCTAssertEqual(s?.starter, true)
            XCTAssertFalse(s?.chart.sections.isEmpty ?? true, "\(id) has a chart")
        }
    }
}
