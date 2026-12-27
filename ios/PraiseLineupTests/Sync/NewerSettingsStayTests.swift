import ChordKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent: "The app never lowers a person's progress mark" (docs/PRD.md section 6.6, rule 5; R20 in docs/ARCHITECTURE.md), and a person's chord
/// marks and added chords follow them to their other devices (docs/TECH-SPEC.md section 6). Before this, every save of a song's settings
/// carried all three, so a phone that had not read the newer ones since undid them with a change of its capo. Each test runs on a group's
/// song and on a starter song, through the engine that ships; proofs/cases/R20.sh plays the other orders on the store.
@MainActor
final class NewerSettingsStayTests: SyncTestCase {
    private let mark = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "G", word: "Amazing", kind: .play("D"))
    private let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 8, chord: "D", word: "grace")

    @MainActor private struct Case {
        var song: String
        var path: String
        var row: @MainActor () -> [String: Any]?
    }

    /// The person's row on the server, as praiselineup-backend keeps it: a mark or a list left out keeps the saved one, any other setting left
    /// out takes its default. `/changes` answers it to every phone.
    private func serve(_ id: String) -> Case {
        let starter = !SavedState.isServerID(id)
        let path = starter ? "PUT me/starter-prefs/\(id)" : "PUT churches/\(church)/songs/\(id)/prefs"
        nonisolated(unsafe) var row: [String: Any]?
        SyncStub.routes[path] = { body in
            var kept: [String: Any] = [
                "songID": id, "capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "showDiagrams": false,
                "chordMarks": row?["chordMarks"] ?? [Any](), "addedChords": row?["addedChords"] ?? [Any](),
            ]
            kept["progress"] = row?["progress"]
            kept.merge(try! JSONSerialization.jsonObject(with: body) as! [String: Any]) { $1 }
            row = kept
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: kept), as: UTF8.self))
        }
        let changes = changesJSON()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            var json = try! JSONSerialization.jsonObject(with: Data(changes.utf8)) as! [String: Any]
            if let row { json[starter ? "starterPrefs" : "prefs"] = [row] }
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self))
        }
        return Case(song: id, path: path, row: { row })
    }

    /// Runs `check` for each kind of song with two fresh phones of the person that have read the group.
    private func onBothKinds(_ check: @MainActor (Case, (Store, SyncEngine), (Store, SyncEngine)) async throws -> Void) async throws {
        for id in [song, "holy"] {
            stubChurch()
            let server = serve(id)
            let (phone, a, phoneEngine) = await device(at: dir.appendingPathComponent("\(id)-phone", isDirectory: true))
            let (ipad, b, ipadEngine) = await device(at: dir.appendingPathComponent("\(id)-ipad", isDirectory: true))
            await phoneEngine.syncNow()
            await ipadEngine.syncNow()
            try await check(server, (phone, phoneEngine), (ipad, ipadEngine))
            withExtendedLifetime((a, b)) {}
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

            XCTAssertEqual(server.row()?["capo"] as? Int, 2, "\(server.song): the iPad's own change went")
            for (name, store) in [("phone", phone.0), ("iPad", ipad.0)] {
                XCTAssertEqual(store.prefs(server.song).progress, .byHeart, "\(server.song): the \(name)'s mark")
                XCTAssertEqual(store.marks(server.song), [mark], "\(server.song): the \(name)'s chord marks")
                XCTAssertEqual(store.addedChords(server.song), [added], "\(server.song): the \(name)'s added chords")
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

    func testAMarkPickedWhileASaveIsOnItsWayGoesNextAndIsNotLowered() async throws {
        try await onBothKinds { server, phone, _ in
            let put = try XCTUnwrap(SyncStub.routes[server.path])
            nonisolated(unsafe) var first = true
            SyncStub.routes[server.path] = { body in
                if first {
                    first = false
                    phone.0.setProgress(.byHeart, for: server.song)
                }
                return put(body)
            }
            phone.0.setProgress(.learning, for: server.song)
            await phone.1.syncNow()
            await phone.1.syncNow()

            XCTAssertEqual(server.row()?["progress"] as? String, "by-heart", server.song)
            XCTAssertEqual(phone.0.prefs(server.song).progress, .byHeart, server.song)
        }
    }

    func testARefusedMarkDoesNotGoAgainOverANewerOne() async throws {
        try await onBothKinds { server, phone, ipad in
            let put = try XCTUnwrap(SyncStub.routes[server.path])
            let changes = try XCTUnwrap(SyncStub.routes["GET churches/\(church)/changes"])
            // The round that is refused does not get to read the server either, as when the connection drops after the refusal.
            SyncStub.routes[server.path] = { _ in (400, #"{"reason":"Capo must be 0 to 11"}"#) }
            SyncStub.routes["GET churches/\(self.church)/changes"] = { _ in (500, #"{"reason":"Try later"}"#) }
            phone.0.setProgress(.learning, for: server.song)
            await phone.1.syncNow()
            SyncStub.routes[server.path] = put
            SyncStub.routes["GET churches/\(church)/changes"] = changes

            ipad.0.setProgress(.byHeart, for: server.song)
            await ipad.1.syncNow()
            phone.0.update(server.song) { $0.capo = 2 }
            await phone.1.syncNow()

            XCTAssertEqual(server.row()?["progress"] as? String, "by-heart", server.song)
            XCTAssertEqual(phone.0.prefs(server.song).progress, .byHeart, server.song)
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
            XCTAssertEqual(server.row()?["progress"] as? String, "can-play", id)
            XCTAssertEqual(again.prefs(id).progress, .canPlay, id)
        }
    }

    /// The store file as the version before `SongPrefs.unsent` left it.
    private func saveAsTheEarlierVersion(_ folder: URL) throws {
        let file = folder.appendingPathComponent("church.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["heldChordsCounted"] = nil
        json["prefs"] = try XCTUnwrap(json["prefs"] as? [String: [String: Any]]).mapValues { $0.filter { $0.key != "unsent" } }
        try JSONSerialization.data(withJSONObject: json).write(to: file)
    }

    private func assertChords(_ server: Case, _ phone: Store, line: UInt = #line) {
        XCTAssertEqual((server.row()?["chordMarks"] as? [Any])?.count, 1, "\(server.song): the server has the chord mark", line: line)
        XCTAssertEqual((server.row()?["addedChords"] as? [Any])?.count, 1, "\(server.song): the server has the added chord", line: line)
        XCTAssertEqual(phone.marks(server.song), [mark], "\(server.song): the phone keeps the chord mark", line: line)
        XCTAssertEqual(phone.addedChords(server.song), [added], "\(server.song): the phone keeps the added chord", line: line)
    }

    /// Found in review: the first version of this fix left out, and the next pull then removed, chords an earlier version had still to send.
    func testChordsStillWaitingWhenTheAppIsUpdatedGoAndStay() async throws {
        for id in [song, "holy"] {
            stubChurch()
            let server = serve(id)
            let folder = dir.appendingPathComponent("\(id)-update", isDirectory: true)
            let (old, _, engine) = await device(at: folder)
            old.update(id) { $0.capo = 1 }
            await engine.syncNow()
            SyncStub.offline = true
            old.setMarks([mark], for: id)
            old.setAddedChords([added], for: id)
            await engine.syncNow()
            SyncStub.offline = false
            try saveAsTheEarlierVersion(folder)

            let (updated, _, later) = await device(at: folder)
            await later.syncNow()
            await later.syncNow()
            assertChords(server, updated)
        }
    }

    /// Found in review, as above: a Just me player's chords on a Songbook song were never sent, and go with the first change made in a group.
    func testAJustMePlayersChordsGoWithTheirFirstChangeInAGroupAfterTheUpdate() async throws {
        stubChurch()
        let server = serve("holy")
        let alone = Store(directory: dir)
        alone.startJustMe()
        alone.setMarks([mark], for: "holy")
        alone.setAddedChords([added], for: "holy")
        try saveAsTheEarlierVersion(dir)

        let (phone, _, engine) = await device(at: dir)
        await engine.syncNow()
        phone.update("holy") { $0.capo = 2 }
        await engine.syncNow()
        await engine.syncNow()
        assertChords(server, phone)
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
            XCTAssertEqual(server.row()?["capo"] as? Int, 2, server.song)
            XCTAssertEqual((server.row()?["chordMarks"] as? [Any])?.count, 0, "\(server.song): the clear made on the iPad stays")
            XCTAssertEqual(again.marks(server.song), [], server.song)
            withExtendedLifetime(account) {}
        }
    }

    /// The group's copy of a starter song is a new song to the server, so the mark the server already has for the starter goes with it.
    func testAStarterSongAGroupTakesAsItsOwnTakesTheMarkAlong() async throws {
        let (phone, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        _ = serve("holy")
        _ = stubNewSunday()
        phone.setProgress(.byHeart, for: "holy")
        await engine.syncNow()
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs("holy"), "the server has the starter's mark")

        nonisolated(unsafe) var sent: [String: Any]?
        let answer = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        SyncStub.routes["PUT churches/\(church)/songs/BBBBBBBB-0000-4000-8000-000000000001/prefs"] = { body in
            sent = try! JSONSerialization.jsonObject(with: body) as? [String: Any]
            return (200, answer)
        }
        phone.saveLineup(Lineup(entries: [LineupEntry(songID: "holy")]), for: phone.nextDate.id)
        await engine.syncNow()
        XCTAssertEqual(sent?["progress"] as? String, "by-heart")
    }
}
