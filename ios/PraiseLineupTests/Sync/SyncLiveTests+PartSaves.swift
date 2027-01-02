import XCTest

@testable import Domain
@testable import PraiseLineup

extension SyncLiveTests {
    /// Intent (docs/TECH-SPEC.md, "Part saves"): of a person's own song changed on two of their phones, what only one of them changed stays,
    /// and what both changed is the later save's. The chart and its key are one thing. Every pair of what a song's editor changes is tried.
    func testAnOwnSongChangedOnTwoPhonesKeepsBothChanges() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "own-songs-\(run)", name: "Sam")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        await ipad.account.signInForTest(id: "own-songs-\(run)", name: "Sam")
        let (first, second) = (plus(phone), plus(ipad))
        let pairs = Self.edits.indices.flatMap { a in Self.edits.indices.map { (a, $0) } }
        for (a, b) in pairs {
            let song = Song(id: "mine-\(a)-\(b)", title: "Mine \(a) \(b)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")
            XCTAssertTrue(phone.store.add(song))
        }
        await first.syncSongs()
        await second.syncSongs()

        // The server keeps the newest save to the second, so each save here gets a second of its own.
        try await nextSecond()
        for (a, b) in pairs { try edit(phone.store, "mine-\(a)-\(b)") { Self.edits[a].apply(&$0, 1) } }
        await first.syncSongs()
        try await nextSecond()
        for (a, b) in pairs { try edit(ipad.store, "mine-\(a)-\(b)") { Self.edits[b].apply(&$0, 2) } }
        await second.syncSongs()
        await first.syncSongs()

        XCTAssertNil(first.syncProblem)
        XCTAssertNil(second.syncProblem)
        var broken: [String] = []
        for (a, b) in pairs {
            let id = "mine-\(a)-\(b)"
            var expected = Song(id: id, title: "Mine \(a) \(b)", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")
            // The chart and the key are one thing: the later save's whole.
            if Self.edits[a].group != Self.edits[b].group { Self.edits[a].apply(&expected, 1) }
            Self.edits[b].apply(&expected, 2)
            for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
                let song = try XCTUnwrap(store.song(id), name)
                if Self.words(song) != Self.words(expected) {
                    broken.append("\(name): \(Self.edits[a].group) then \(Self.edits[b].group): \(Self.words(song))")
                }
            }
        }
        XCTAssertEqual(broken.count, 0, broken.prefix(5).joined(separator: "\n"))
    }

    /// Intent (docs/TECH-SPEC.md, "Part saves"): a song deleted and typed again under its title, then changed before the next sync, reaches
    /// the server as it was typed, not as the deleted one.
    func testASongTypedAgainAfterDeletingItReachesTheServerAsTyped() async throws {
        try await requireLocalServer()
        let run = UUID().uuidString.prefix(8)
        let phone = person("phone")
        let ipad = person("ipad")
        await phone.account.signInForTest(id: "typed-again-\(run)", name: "Sam")
        addTeardownBlock { _ = await phone.account.deleteAccount() }
        await ipad.account.signInForTest(id: "typed-again-\(run)", name: "Sam")
        let sync = plus(phone)
        var song = Song(id: "mine", title: "Mine", artist: "Me", key: "G", time: "4/4", bpm: 90, chordPro: "[G]La")
        XCTAssertTrue(phone.store.add(song))
        await sync.syncSongs()

        // Typed again in a later second than the save the server holds, which it keeps to the second.
        try await nextSecond()
        phone.store.removeSong(song.id)
        song.chordPro = "[C]Lo"
        XCTAssertTrue(phone.store.add(song))
        try edit(phone.store, song.id) { $0.bpm = 120 }
        await sync.syncSongs()

        let other = plus(ipad)
        await other.syncSongs()

        XCTAssertNil(sync.syncProblem)
        XCTAssertNil(other.syncProblem)
        // The phone keeps its own words also when the server did not take them; the iPad shows what the server holds.
        for (name, store) in [("phone", phone.store), ("iPad", ipad.store)] {
            XCTAssertEqual(store.song(song.id)?.chordPro, "[C]Lo", name)
            XCTAssertEqual(store.song(song.id)?.bpm, 120, name)
        }
    }

    private struct Edit {
        var group: String
        var apply: (inout Song, Int) -> Void
    }

    private static var edits: [Edit] {
        [
            Edit(group: "title") { $0.title = "Title \($1)" },
            Edit(group: "artist") { $0.artist = "Artist \($1)" },
            Edit(group: "time") { $0.time = "\($1 + 4)/4" },
            Edit(group: "tempo") { $0.bpm = 100 + $1 },
            Edit(group: "note") { $0.stageNote = "Note \($1)" },
            Edit(group: "feel") { $0.feel = "Feel \($1)" },
            Edit(group: "subdivision") { $0.subdivision = "\($1 * 8)ths" },
            Edit(group: "count in") { $0.countInBars = 1 + $1 },
            Edit(group: "chart") { $0.chordPro = $1 == 1 ? "[C]Lo" : "[D]Li" },
            Edit(group: "chart") { $0.key = $1 == 1 ? "A" : "B" },
        ]
    }

    private static func words(_ song: Song) -> [String] {
        [
            song.title, song.artist, song.key, song.time, "\(song.bpm)", song.chordPro, song.stageNote ?? "-", song.feel ?? "-",
            song.subdivision ?? "-", "\(song.countInBars)",
        ]
    }

    /// Intent (docs/TECH-SPEC.md, "Part saves"): what another phone saved between this phone's read and its send stays.
    func testASaveBetweenAPhonesReadAndItsSendStays() async throws {
        try await requireLocalServer()
        let environment = ProcessInfo.processInfo.environment
        let proxy = try XCTUnwrap(environment["PL_LINEUP_SERVER"].flatMap(URL.init(string:)))
        let rules = try XCTUnwrap(environment["PL_SLOW_RULES"])
        addTeardownBlock { try? Data().write(to: URL(fileURLWithPath: rules)) }
        let run = UUID().uuidString.prefix(8)
        let slow = person("slow", server: proxy)
        let other = person("other")
        await slow.account.signInForTest(id: "between-\(run)", name: "Lea Leader")
        let created = await slow.account.createGroup(name: "Between check \(run)", country: "NL", ccli: "", team: "Band")
        XCTAssertTrue(created, slow.account.failure ?? "")
        addTeardownBlock { _ = await other.account.deleteAccount() }
        await slow.engine.syncNow()
        await other.account.signInForTest(id: "between-\(run)", name: "Lea Leader")
        await other.engine.syncNow()
        let days = ["2036-12-01", "2036-12-02"].map { AwayRange(startsOn: $0, endsOn: $0) }

        for (path, change, theirs) in [
            ("me/away", { slow.store.addAway(days[0]) }, { other.store.addAway(days[1]) }),
            ("/parts", { _ = slow.store.addRole("Cello") }, { _ = other.store.addRole("Violin") }),
        ] {
            try Data("PUT \(path) until-released\n".utf8).write(to: URL(fileURLWithPath: rules))
            try? FileManager.default.removeItem(atPath: rules + ".held")
            change()
            let sending = Task { await slow.engine.syncLight() }
            // Held on its way: the phone has read the list and not yet saved its own.
            try await waitUntil { (try? String(contentsOfFile: rules + ".held", encoding: .utf8))?.contains(path) == true }
            theirs()
            await other.engine.syncLight()
            try Data().write(to: URL(fileURLWithPath: rules))
            await sending.value
        }

        for device in [slow, other] { await device.engine.syncNow() }
        for (name, store) in [("slow", slow.store), ("other", other.store)] {
            XCTAssertNil(store.lastRefusal, name)
            XCTAssertEqual(store.myAway, days, name)
            XCTAssertEqual(Set(store.parts).intersection(["Cello", "Violin"]), ["Cello", "Violin"], name)
        }
    }

    private func plus(_ person: Person) -> PlusModel { PlusModel(store: person.store, account: person.account) }

    private func edit(_ store: Store, _ id: String, _ change: (inout Song) -> Void) throws {
        var song = try XCTUnwrap(store.song(id))
        change(&song)
        XCTAssertTrue(store.add(song))
    }

    private func nextSecond() async throws {
        let now = Store.now()
        try await waitUntil { Store.now() > now }
    }

    private func waitUntil(_ done: () -> Bool) async throws {
        while !done() { try await Task.sleep(for: .milliseconds(50)) }
    }
}
