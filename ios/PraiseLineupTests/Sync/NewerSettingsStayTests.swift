import ChordKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent: "Changing one song setting on a phone that has not read the person's newer key, capo, view, text size, columns, notes, diagrams or
/// practice tempo leaves those as they are", "The app never lowers a person's progress mark" (docs/PRD.md section 6.6, rule 5; R20 in
/// docs/ARCHITECTURE.md), and a person's chord marks and added chords follow them to their other devices (docs/TECH-SPEC.md section 6).
/// Before this, every save of a song's settings carried all of them, so a phone that had not read the newer ones since undid them with a change of
/// its capo. Each test runs on a group's song and on a starter song, through the engine that ships; proofs/cases/R20.sh plays the other orders on
/// the store.
@MainActor
final class NewerSettingsStayTests: SyncTestCase {
    private let mark = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "G", word: "Amazing", kind: .play("D"))
    private let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 8, chord: "D", word: "grace")

    /// The person's row for the song on the server.
    private func serve(_ id: String) -> SettingsServer { SettingsServer(song: id, isStarter: !SavedState.isServerID(id), church: church) }

    /// Runs `check` for each kind of song with two fresh phones of the person that have read the group.
    private func onBothKinds(
        _ name: String = "", _ check: @MainActor (SettingsServer, (Store, SyncEngine), (Store, SyncEngine)) async throws -> Void
    ) async throws {
        for id in [song, "holy"] {
            stubChurch()
            let server = serve(id)
            let (phone, a, phoneEngine) = await device(at: dir.appendingPathComponent("\(name)\(id)-phone", isDirectory: true))
            let (ipad, b, ipadEngine) = await device(at: dir.appendingPathComponent("\(name)\(id)-ipad", isDirectory: true))
            await phoneEngine.syncNow()
            await ipadEngine.syncNow()
            try await check(server, (phone, phoneEngine), (ipad, ipadEngine))
            withExtendedLifetime((a, b)) {}
        }
    }

    /// What a person sets on a song that the server keeps, as they see it.
    private struct Shown: Equatable {
        var key: String?, capo: Int, lyricsOnly: Bool, size: String, columns: Int, notes: Bool, diagrams: Bool, tempo: Int?
        var progress: SongProgress?, marks: [ChordMark], added: [AddedChord]

        init(_ p: SongPrefs) {
            (key, capo, lyricsOnly, columns) = (p.key, p.capo, p.lyricsOnly == true, p.columns)
            size = p.fit ? "fit" : p.size.map(String.init) ?? "none"
            (notes, diagrams, tempo) = (p.showNotes, p.showDiagrams, p.practiceBpm)
            (progress, marks, added) = (p.progress, p.marks ?? [], p.addedChords ?? [])
        }
    }

    /// One tap for each setting, which puts it at the first value, another one, or back where it was before the person set anything.
    private enum Setting: String, CaseIterable { case key, capo, view, textSize, columns, notes, diagrams, tempo, progress, marks, added }
    private enum Value: CaseIterable { case first, other, none }

    private func tap(_ setting: Setting, _ value: Value, _ p: inout SongPrefs) {
        func pick<T>(_ first: T, _ other: T, _ none: T) -> T { value == .first ? first : value == .other ? other : none }
        switch setting {
        case .key: p.key = pick("E", "G", nil)
        case .capo: p.capo = pick(2, 4, 0)
        case .view: p.lyricsOnly = pick(true, false, false)
        case .textSize: (p.fit, p.size) = pick((false, 5), (false, 3), (true, 5))
        case .columns: p.columns = pick(2, 1, 0)
        case .notes: p.showNotes = pick(false, true, true)
        case .diagrams: p.showDiagrams = pick(true, false, false)
        case .tempo: p.practiceBpm = pick(84, 60, nil)
        case .progress: p.progress = pick(.learning, .byHeart, nil)
        case .marks: p.marks = pick([mark], [ChordMark(anchor: mark.anchor, chord: "G", word: "Amazing", kind: .play("A"))], nil)
        case .added: p.addedChords = pick([added], [AddedChord(sectionIndex: 0, lineIndex: 0, offset: 8, chord: "E", word: "grace")], nil)
        }
    }

    /// The person sets, changes or clears everything on one phone, but for one setting. The other, which has not read it, then changes that one.
    func testOneSettingChangedOnAStalePhoneLeavesEveryNewerOneAsItIs() async throws {
        for (move, held, newer) in [("add", Value.none, Value.first), ("edit", .first, .other), ("remove", .first, .none)] {
            for own in Setting.allCases {
                try await onBothKinds("\(move) \(own)") { server, phone, ipad in
                    phone.0.update(server.song) { p in for setting in Setting.allCases { self.tap(setting, held, &p) } }
                    await phone.1.syncNow()
                    await ipad.1.syncNow()
                    let order = "\(server.song), \(move), the iPad's own \(own)"
                    XCTAssertEqual(Shown(ipad.0.prefs(server.song)), Shown(phone.0.prefs(server.song)), "\(order): both phones start alike")

                    phone.0.update(server.song) { p in for setting in Setting.allCases where setting != own { self.tap(setting, newer, &p) } }
                    await phone.1.syncNow()
                    ipad.0.update(server.song) { self.tap(own, newer, &$0) }
                    await ipad.1.syncNow()
                    await phone.1.syncNow()

                    var wanted = SongPrefs()
                    for setting in Setting.allCases { self.tap(setting, newer, &wanted) }
                    XCTAssertEqual(Shown(ipad.0.prefs(server.song)), Shown(wanted), "\(order): the iPad")
                    XCTAssertEqual(Shown(phone.0.prefs(server.song)), Shown(wanted), "\(order): the phone")
                }
            }
        }
    }

    /// Intent: "Turning lyrics-only off on one phone reaches another phone whose view follows the person's part." A song whose view nobody chose
    /// holds nil and follows the part; a singer's or drummer's then starts with lyrics only (docs/PRD.md section 6.1 C). Plays every order of
    /// two changes, the first on the phone and the second on either, each read by the server at once or not until the end.
    func testTheLastChoiceToShowOrHideChordsReachesBothPhonesAndNoOtherChangeMakesOne() async throws {
        enum Change: String, CaseIterable { case hideChords, showChords, capo }
        struct Step { var onIPad: Bool, change: Change, syncs: Bool }
        let steps = [false, true].flatMap { iPad in
            Change.allCases.flatMap { change in [true, false].map { Step(onIPad: iPad, change: change, syncs: $0) } }
        }
        let orders = steps.filter { !$0.onIPad }.flatMap { first in steps.map { [first, $0] } }
        for (number, order) in orders.enumerated() {
            let name = order.map { "\($0.onIPad ? "iPad" : "phone") \($0.change.rawValue)\($0.syncs ? ", synced" : "")" }.joined(separator: "; ")
            try await onBothKinds("view \(number) ") { server, phone, ipad in
                let phones = [phone, ipad]
                var (shown, waiting): ([Bool?], [Bool?]) = ([nil, nil], [nil, nil])
                var kept: Bool?
                func sync(_ i: Int) async {
                    await phones[i].1.syncNow()
                    kept = waiting[i] ?? kept
                    (shown[i], waiting[i]) = (kept, nil)
                }
                for (n, step) in order.enumerated() {
                    let i = step.onIPad ? 1 : 0
                    phones[i].0.update(server.song) { p in
                        switch step.change {
                        case .hideChords: p.lyricsOnly = true
                        case .showChords: p.lyricsOnly = false
                        case .capo: p.capo = n + 1
                        }
                    }
                    // Choosing what the phone already shows changes nothing, so nothing goes.
                    if step.change != .capo, shown[i] != (step.change == .hideChords) {
                        shown[i] = step.change == .hideChords
                        waiting[i] = shown[i]
                    }
                    if step.syncs { await sync(i) }
                }
                await sync(0)
                await sync(1)
                await phone.1.syncNow()
                XCTAssertEqual(phone.0.prefs(server.song).lyricsOnly, kept, "\(server.song), the phone after \(name)")
                XCTAssertEqual(ipad.0.prefs(server.song).lyricsOnly, kept, "\(server.song), the iPad after \(name)")
            }
        }
    }

    /// A server from before `lyricsOnlyChosen` leaves it out (docs/TECH-SPEC.md section 6): its false still turns off what the person had turned on,
    /// and still says nothing to a phone where nobody chose.
    func testAnOlderServersFalseCountsOnlyWhereThePersonHadChosen() throws {
        let row = #"{"songID":"holy","capo":2,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#
        let dto = try JSONDecoder().decode(StarterPrefDTO.self, from: Data(row.utf8))
        for (held, wanted) in [(true, false), (false, false), (nil, nil)] as [(Bool?, Bool?)] {
            var state = SavedState()
            state.prefs["holy"] = SongPrefs(lyricsOnly: held)
            state.applyPref(dto, to: "holy")
            XCTAssertEqual(state.prefs["holy"]?.lyricsOnly, wanted, "held \(String(describing: held))")
        }
    }

    func testAPhoneThatHasNotReadTheNewerMarkAndChordsKeepsThemWhenItSavesItsCapo() async throws {
        try await onBothKinds { server, phone, ipad in
            phone.0.setProgress(.byHeart, for: server.song)
            phone.0.setMarks([mark], for: server.song)
            phone.0.setAddedChords([added], for: server.song)
            await phone.1.syncNow()

            ipad.0.update(server.song) { $0.capo = 2 }
            await ipad.1.syncNow()
            await phone.1.syncNow()

            XCTAssertEqual(server.row?["capo"] as? Int, 2, "\(server.song): the iPad's own change went")
            for (name, store) in [("phone", phone.0), ("iPad", ipad.0)] {
                XCTAssertEqual(store.prefs(server.song).progress, .byHeart, "\(server.song): the \(name)'s mark")
                XCTAssertEqual(store.prefs(server.song).marks, [mark], "\(server.song): the \(name)'s chord marks")
                XCTAssertEqual(store.prefs(server.song).addedChords, [added], "\(server.song): the \(name)'s added chords")
            }
        }
    }

    func testWhatThePersonClearsClearsOnTheirOtherPhone() async throws {
        try await onBothKinds { server, phone, ipad in
            phone.0.setProgress(.byHeart, for: server.song)
            phone.0.setMarks([mark], for: server.song)
            phone.0.setAddedChords([added], for: server.song)
            await phone.1.syncNow()
            await ipad.1.syncNow()

            ipad.0.setProgress(nil, for: server.song)
            ipad.0.setMarks([], for: server.song)
            ipad.0.setAddedChords([], for: server.song)
            await ipad.1.syncNow()
            await phone.1.syncNow()

            XCTAssertNil(phone.0.prefs(server.song).progress, server.song)
            XCTAssertEqual(phone.0.marks(server.song), [], server.song)
            XCTAssertEqual(phone.0.addedChords(server.song), [], server.song)
        }
    }

    func testAChangeMadeWhileASaveIsOnItsWayGoesNextAndIsNotUndone() async throws {
        try await onBothKinds { server, phone, _ in
            let put = try XCTUnwrap(SyncStub.routes[server.path])
            nonisolated(unsafe) var first = true
            SyncStub.routes[server.path] = { body in
                if first {
                    first = false
                    phone.0.setProgress(.byHeart, for: server.song)
                    phone.0.update(server.song) { $0.practiceBpm = 60 }
                }
                return put(body)
            }
            phone.0.setProgress(.learning, for: server.song)
            phone.0.update(server.song) { $0.practiceBpm = 84 }
            await phone.1.syncNow()
            await phone.1.syncNow()

            XCTAssertEqual(server.row?["progress"] as? String, "by-heart", server.song)
            XCTAssertEqual(phone.0.prefs(server.song).progress, .byHeart, server.song)
            XCTAssertEqual(server.row?["practiceTempo"] as? Int, 60, server.song)
            XCTAssertEqual(phone.0.prefs(server.song).practiceBpm, 60, server.song)
        }
    }

    func testARefusedChangeDoesNotGoAgainOverANewerOne() async throws {
        try await onBothKinds { server, phone, ipad in
            let put = try XCTUnwrap(SyncStub.routes[server.path])
            let changes = try XCTUnwrap(SyncStub.routes["GET churches/\(church)/changes"])
            // The round that is refused does not get to read the server either, as when the connection drops after the refusal.
            SyncStub.routes[server.path] = { _ in (400, #"{"reason":"Capo must be 0 to 11"}"#) }
            SyncStub.routes["GET churches/\(self.church)/changes"] = { _ in (500, #"{"reason":"Try later"}"#) }
            phone.0.setProgress(.learning, for: server.song)
            phone.0.update(server.song) { $0.practiceBpm = 84 }
            await phone.1.syncNow()
            SyncStub.routes[server.path] = put
            SyncStub.routes["GET churches/\(church)/changes"] = changes

            ipad.0.setProgress(.byHeart, for: server.song)
            ipad.0.update(server.song) { $0.practiceBpm = 60 }
            await ipad.1.syncNow()
            phone.0.update(server.song) { $0.capo = 2 }
            await phone.1.syncNow()

            XCTAssertEqual(server.row?["progress"] as? String, "by-heart", server.song)
            XCTAssertEqual(phone.0.prefs(server.song).progress, .byHeart, server.song)
            XCTAssertEqual(server.row?["practiceTempo"] as? Int, 60, server.song)
            XCTAssertEqual(phone.0.prefs(server.song).practiceBpm, 60, server.song)
        }
    }

    func testAMarkPickedOfflineGoesAfterARelaunch() async throws {
        for id in [song, "holy"] {
            stubChurch()
            let server = serve(id)
            let folder = dir.appendingPathComponent("\(id)-relaunch", isDirectory: true)
            let (phone, _, engine) = await device(at: folder)
            await engine.syncNow()
            SyncStub.offline = true
            phone.setProgress(.canPlay, for: id)
            await engine.syncNow()
            SyncStub.offline = false

            let (again, _, later) = await device(at: folder)
            await later.syncNow()
            XCTAssertEqual(server.row?["progress"] as? String, "can-play", id)
            XCTAssertEqual(again.prefs(id).progress, .canPlay, id)
        }
    }

    /// The store file as the version before `SongPrefs.unsent` left it.
    private func saveAsTheEarlierVersion(_ folder: URL) throws {
        let file = folder.appendingPathComponent("church.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["heldSettingsCounted"] = nil
        json["prefs"] = try XCTUnwrap(json["prefs"] as? [String: [String: Any]]).mapValues { $0.filter { $0.key != "unsent" } }
        try JSONSerialization.data(withJSONObject: json).write(to: file)
    }

    /// What a version from before `SongPrefs.unsent` could still have to send. It did not say when a progress mark was, so one is never raised
    /// or lowered on its word (`countHeldSettings`).
    private let counted = Setting.allCases.filter { $0 != .progress }

    private func settings(_ value: Value) -> SongPrefs {
        var p = SongPrefs()
        for setting in counted { tap(setting, value, &p) }
        return p
    }

    private func set(_ value: Value, on store: Store, _ id: String, leaving left: Setting? = nil) {
        store.update(id) { p in for setting in counted where setting != left { self.tap(setting, value, &p) } }
    }

    /// What the person changed or cleared with an earlier version of the app, and it had still to send, goes with the first round after the
    /// update, and the next pull does not undo it.
    func testSettingsStillWaitingWhenTheAppIsUpdatedGoAndStay() async throws {
        for id in [song, "holy"] {
            for value in [Value.other, .none] {
                stubChurch()
                let server = serve(id)
                let folder = dir.appendingPathComponent("\(id)-update-\(value)", isDirectory: true)
                let (old, _, engine) = await device(at: folder)
                set(.first, on: old, id)
                await engine.syncNow()
                SyncStub.offline = true
                set(value, on: old, id)
                await engine.syncNow()
                SyncStub.offline = false
                try saveAsTheEarlierVersion(folder)

                let (updated, _, later) = await device(at: folder)
                await later.syncNow()
                await later.syncNow()
                XCTAssertEqual(Shown(updated.prefs(id)), Shown(settings(value)), "\(id), \(value): the phone keeps them")
                let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("\(id)-ipad-\(value)", isDirectory: true))
                await ipadEngine.syncNow()
                XCTAssertEqual(Shown(ipad.prefs(id)), Shown(settings(value)), "\(id), \(value): the person's other device")
                XCTAssertEqual(server.saves.count, 2, "\(id), \(value): each went once")
            }
        }
    }

    /// A Just me player's settings on a Songbook song were never sent; they go with the first change made in a group.
    func testAJustMePlayersSettingsGoWithTheirFirstChangeInAGroupAfterTheUpdate() async throws {
        stubChurch()
        _ = serve("holy")
        let alone = Store(directory: dir)
        alone.startJustMe()
        set(.first, on: alone, "holy")
        try saveAsTheEarlierVersion(dir)

        let (phone, _, engine) = await device(at: dir)
        await engine.syncNow()
        phone.update("holy") { self.tap(.capo, .other, &$0) }
        await engine.syncNow()
        await engine.syncNow()

        var wanted = settings(.first)
        tap(.capo, .other, &wanted)
        XCTAssertEqual(Shown(phone.prefs("holy")), Shown(wanted), "the phone")
        let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("ipad", isDirectory: true))
        await ipadEngine.syncNow()
        XCTAssertEqual(Shown(ipad.prefs("holy")), Shown(wanted), "their other device")
    }

    /// The person's phone, signed out with an earlier version of the app that kept their settings on the Songbook but not whose they were.
    private func signOutWithTheEarlierVersion(_ folder: URL) async throws {
        let (old, account, engine) = await device(at: folder)
        await engine.syncNow()
        set(.first, on: old, "holy")
        await engine.syncNow()
        await account.signOut(.keepSongs)
        old.mutate { $0.starterPrefsUnsent = nil }
        old.save()
        try saveAsTheEarlierVersion(folder)
    }

    /// Intent ("both phones show what the server holds"): what a signed-out phone still held at the update may be old, or another person's. Whoever
    /// signs in reads what the server has for them, and only what they changed since the update goes over it.
    func testSettingsHeldByASignedOutPhoneAtTheUpdateDoNotGoOverThoseOfWhoeverSignsIn() async throws {
        for isSamePerson in [true, false] {
            for changesOne in [false, true] {
                let order = "\(isSamePerson ? "the same person" : "another person"), \(changesOne ? "a capo set" : "nothing set") since the update"
                let folder = dir.appendingPathComponent(order, isDirectory: true)
                stubChurch()
                var server = serve("holy")
                try await signOutWithTheEarlierVersion(folder)
                if !isSamePerson {
                    stubChurch()
                    server = serve("holy")
                }
                let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("\(order), iPad", isDirectory: true))
                await ipadEngine.syncNow()
                set(.other, on: ipad, "holy")
                await ipadEngine.syncNow()

                let saves = server.saves.count
                let signedOut = Store(directory: folder)
                if changesOne { signedOut.update("holy") { self.tap(.capo, .none, &$0) } }
                signedOut.save()
                let (phone, _, engine) = await device(at: folder)
                await engine.syncNow()
                await ipadEngine.syncNow()

                var wanted = settings(.other)
                if changesOne { tap(.capo, .none, &wanted) }
                XCTAssertEqual(Shown(phone.prefs("holy")), Shown(wanted), "\(order): the updated phone")
                XCTAssertEqual(Shown(ipad.prefs("holy")), Shown(wanted), "\(order): the iPad")
                XCTAssertEqual(server.saves.dropFirst(saves).map { $0["changed"] as? [String] }, changesOne ? [["capo"]] : [], order)
            }
        }
    }

    /// Where the server has nothing of the person's for the song, all of it goes with what they changed since the update.
    func testAJustMePlayersSettingsGoWithWhatTheyChangedBeforeTheySignedIn() async throws {
        stubChurch()
        let server = serve("holy")
        let alone = Store(directory: dir)
        alone.startJustMe()
        set(.first, on: alone, "holy")
        try saveAsTheEarlierVersion(dir)
        let updated = Store(directory: dir)
        updated.update("holy") { self.tap(.capo, .other, &$0) }
        updated.save()

        let (phone, _, engine) = await device(at: dir)
        await engine.syncNow()
        var wanted = settings(.first)
        tap(.capo, .other, &wanted)
        XCTAssertEqual(Shown(phone.prefs("holy")), Shown(wanted), "the phone")
        let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("ipad", isDirectory: true))
        await ipadEngine.syncNow()
        XCTAssertEqual(Shown(ipad.prefs("holy")), Shown(wanted), "their other device")
        XCTAssertEqual(server.saves.count, 1)
    }

    /// An updated phone does not know that the server has its settings until it has read the group whole. After that, none of them goes over
    /// what the person sets on their other phone.
    func testSettingsTheServerHadBeforeTheUpdateDoNotGoOverNewerOnes() async throws {
        for id in [song, "holy"] {
            stubChurch()
            _ = serve(id)
            let folder = dir.appendingPathComponent("\(id)-had", isDirectory: true)
            let (old, _, engine) = await device(at: folder)
            set(.first, on: old, id)
            await engine.syncNow()
            await engine.syncNow()
            try saveAsTheEarlierVersion(folder)
            let (updated, _, later) = await device(at: folder)
            await later.syncNow()

            let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("\(id)-had-ipad", isDirectory: true))
            await ipadEngine.syncNow()
            set(.other, on: ipad, id, leaving: .capo)
            await ipadEngine.syncNow()
            updated.update(id) { self.tap(.capo, .other, &$0) }
            await later.syncNow()
            await ipadEngine.syncNow()
            XCTAssertEqual(Shown(updated.prefs(id)), Shown(settings(.other)), "\(id): the updated phone")
            XCTAssertEqual(Shown(ipad.prefs(id)), Shown(settings(.other)), "\(id): the other one")
        }
    }

    /// Nashville numbers are this device's alone, so turning them on sends nothing and holds back nothing the person set elsewhere.
    func testAChoiceKeptOnThisDeviceSendsNoneOfTheOthers() async throws {
        try await onBothKinds { server, phone, ipad in
            set(.first, on: phone.0, server.song)
            await phone.1.syncNow()
            ipad.0.update(server.song) { $0.nashville = true }
            await ipad.1.syncNow()
            XCTAssertEqual(server.saves.count, 1, "\(server.song): the phone's save alone")
            XCTAssertEqual(Shown(ipad.0.prefs(server.song)), Shown(settings(.first)), server.song)
            XCTAssertTrue(ipad.0.prefs(server.song).nashville, server.song)
        }
    }

    /// What an earlier version held is counted once: counted at every launch, a phone's old chords would go over newer ones again.
    func testChordsTheServerHasAreNotSentAgainAfterARelaunch() async throws {
        try await onBothKinds { server, phone, ipad in
            phone.0.setMarks([mark], for: server.song)
            await phone.1.syncNow()
            await ipad.1.syncNow()
            ipad.0.setMarks([], for: server.song)
            await ipad.1.syncNow()

            let (again, account, later) = await device(at: dir.appendingPathComponent("\(server.song)-phone", isDirectory: true))
            again.update(server.song) { $0.capo = 2 }
            await later.syncNow()
            XCTAssertEqual(server.row?["capo"] as? Int, 2, server.song)
            XCTAssertEqual((server.row?["chordMarks"] as? [Any])?.count, 0, "\(server.song): the clear made on the iPad stays")
            XCTAssertEqual(again.marks(server.song), [], server.song)
            withExtendedLifetime(account) {}
        }
    }

    /// The group's copy of a starter song is a new song to the server, so the settings the server already has for the starter go with it.
    func testAStarterSongAGroupTakesAsItsOwnTakesThePersonsSettingsAlong() async throws {
        let (phone, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        _ = serve("holy")
        _ = stubNewSunday()
        phone.setProgress(.byHeart, for: "holy")
        phone.update("holy") { $0.capo = 2 }
        await engine.syncNow()
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs("holy"), "the server has the starter's settings")

        nonisolated(unsafe) var sent: [String: Any]?
        let answer = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        SyncStub.routes["PUT churches/\(church)/songs/BBBBBBBB-0000-4000-8000-000000000001/prefs"] = { body in
            sent = try! JSONSerialization.jsonObject(with: body) as? [String: Any]
            return (200, answer)
        }
        phone.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: phone.nextDate.id)
        await engine.syncNow()
        XCTAssertEqual(sent?["progress"] as? String, "by-heart")
        XCTAssertEqual(sent?["capo"] as? Int, 2)
        XCTAssertEqual((sent?["changed"] as? [String]).map(Set.init), ["progress", "capo"], "the server writes the settings a save names")
    }
}
