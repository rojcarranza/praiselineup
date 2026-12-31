import ChordKit
import XCTest

@testable import Domain
@testable import PraiseLineup

extension SyncLiveTests {
    /// Intent (issue #1649): "Changing one song setting on a phone that has not read the person's newer key, capo, view, text size, columns, notes,
    /// diagrams or practice tempo leaves those as they are". That rests on the real server writing only the settings a save names, on both routes
    /// that save them. (`NewerSettingsStayTests` owns every setting and order, against a stand-in for the server.)
    func testAStalePhoneLeavesThePersonsNewerSettingsOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "stale-settings-\(run)", name: "Sam Singer")
        let created = await phone.account.createGroup(name: "Stale settings check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, phone.account.failure ?? "")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        await phone.engine.syncNow()
        phone.store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: phone.store.nextDate.id)
        await phone.engine.syncNow()
        let groupSong = try XCTUnwrap(phone.store.lineup.first?.id)
        XCTAssertTrue(SavedState.isServerID(groupSong), "the group has a song of its own")
        await ipad.account.signInForTest(id: "stale-settings-\(run)", name: "Sam Singer")
        await ipad.engine.syncNow()

        for song in [groupSong, "holy"] {
            phone.store.update(song) { p in
                (p.key, p.lyricsOnly, p.fit, p.size, p.columns) = ("E", true, false, 5, 2)
                (p.showNotes, p.showDiagrams, p.practiceBpm) = (false, true, 84)
            }
            await phone.engine.syncLight()
            XCTAssertNil(phone.store.lastRefusal)

            ipad.store.update(song) { $0.capo = 3 }
            await ipad.engine.syncLight()
            XCTAssertNil(ipad.store.lastRefusal)
            await phone.engine.syncLight()
            for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
                let p = store.prefs(song)
                XCTAssertEqual(p.capo, 3, "\(song) on the \(name)")
                XCTAssertEqual(p.key, "E", "\(song) on the \(name)")
                XCTAssertEqual(p.lyricsOnly, true, "\(song) on the \(name)")
                XCTAssertEqual(p.fit, false, "\(song) on the \(name)")
                XCTAssertEqual(p.size, 5, "\(song) on the \(name)")
                XCTAssertEqual(p.columns, 2, "\(song) on the \(name)")
                XCTAssertEqual(p.showNotes, false, "\(song) on the \(name)")
                XCTAssertEqual(p.showDiagrams, true, "\(song) on the \(name)")
                XCTAssertEqual(p.practiceBpm, 84, "\(song) on the \(name)")
            }

            // What the person clears on the stale phone clears, though the save leaves its value out, and takes nothing else with it.
            phone.store.update(song) { $0.capo = 1 }
            await phone.engine.syncLight()
            ipad.store.update(song) { ($0.key, $0.practiceBpm) = (nil, nil) }
            await ipad.engine.syncLight()
            await phone.engine.syncLight()
            for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
                let p = store.prefs(song)
                XCTAssertNil(p.key, "\(song) on the \(name)")
                XCTAssertNil(p.practiceBpm, "\(song) on the \(name)")
                XCTAssertEqual(p.capo, 1, "\(song) on the \(name)")
                XCTAssertEqual(p.columns, 2, "\(song) on the \(name)")
            }
        }
    }

    /// Intent (issue #1669): turning lyrics only off on one phone reaches another phone whose view follows the person's part, and a phone where
    /// nobody chose keeps following it. That rests on the real server saying whether its false was chosen, on both routes that save it.
    /// (`NewerSettingsStayTests` owns the orders of both phones, against a stand-in for the server.)
    func testChoosingToShowTheChordsReachesAPhoneThatFollowsThePartThroughTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "chosen-view-\(run)", name: "Sam Singer")
        let created = await phone.account.createGroup(name: "Chosen view check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, phone.account.failure ?? "")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        await phone.engine.syncNow()
        phone.store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: phone.store.nextDate.id)
        await phone.engine.syncNow()
        let groupSong = try XCTUnwrap(phone.store.lineup.first?.id)
        XCTAssertTrue(SavedState.isServerID(groupSong), "the group has a song of its own")
        await ipad.account.signInForTest(id: "chosen-view-\(run)", name: "Sam Singer")
        await ipad.engine.syncNow()

        for song in [groupSong, "holy"] {
            phone.store.update(song) { $0.capo = 3 }
            await phone.engine.syncLight()
            await ipad.engine.syncLight()
            XCTAssertEqual(ipad.store.prefs(song).capo, 3, song)
            XCTAssertNil(ipad.store.prefs(song).lyricsOnly, "\(song): nobody chose a view, so the iPad follows the part")

            phone.store.update(song) { $0.lyricsOnly = false }
            await phone.engine.syncLight()
            await ipad.engine.syncLight()
            XCTAssertNil(phone.store.lastRefusal, song)
            XCTAssertEqual(ipad.store.prefs(song).lyricsOnly, false, "\(song): the iPad shows the chords")
        }
    }

    /// Intent (issue #1649): the same for the words of a church event, which two leaders change. The server takes a change that holds one word.
    func testAStalePhoneLeavesTheOtherWordsOfAnEventOnTheServer() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "stale-event-\(run)", name: "Lea Leader")
        let created = await phone.account.createGroup(name: "Stale event check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, phone.account.failure ?? "")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        await phone.engine.syncNow()
        let start = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 + 86400 * 30).rounded())
        XCTAssertNotNil(phone.store.addGroupEvent(title: "Carols", startsAt: start, endsAt: start + 3600, place: "Main hall", note: "Bring a friend"))
        await phone.engine.syncNow()
        await ipad.account.signInForTest(id: "stale-event-\(run)", name: "Lea Leader")
        await ipad.engine.syncNow()
        let event = try XCTUnwrap(ipad.store.churchEvents.first)

        XCTAssertTrue(
            phone.store.updateGroupEvent(event.id, title: "Carols", startsAt: start + 1800, endsAt: nil, place: "City park", note: "Bring a coat"))
        await phone.engine.syncLight()
        XCTAssertTrue(
            ipad.store.updateGroupEvent(
                event.id, title: "Carols by candlelight", startsAt: event.startsAt, endsAt: event.endsAt, place: event.place, note: event.note))
        await ipad.engine.syncLight()
        await phone.engine.syncLight()
        for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
            let kept = try XCTUnwrap(store.churchEvents.first, name)
            XCTAssertNil(store.lastRefusal, name)
            XCTAssertEqual(kept.title, "Carols by candlelight", name)
            XCTAssertEqual(kept.startsAt, start + 1800, name)
            XCTAssertNil(kept.endsAt, name)
            XCTAssertEqual(kept.place, "City park", name)
            XCTAssertEqual(kept.note, "Bring a coat", name)
        }
    }
}
