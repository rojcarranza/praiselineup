import StarterSongs
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the captain's words): "A person's key, capo, chord marks and added chords on a starter song reach their other phones and iPads,
/// as they do on a group's own songs." The starter songs the app carries have no server id, so before this their settings stayed on the
/// phone they were made on. The server here keeps them as the backend does, and answers in the shape of its saved answer `starter-prefs-put`,
/// whose settings are the ones the person makes below.
@MainActor
final class StarterSongPrefsSyncTests: SyncTestCase {
    /// The backend's saved answer for one person's settings on a starter song, as the app reads it.
    private func savedAnswer() throws -> [String: Any] {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "starter-prefs-put", withExtension: "json"), "Run ios/Tools/sync_contract.sh.")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func savedSettings() throws -> StarterPrefDTO {
        try XCTUnwrap(APIClient.decode(StarterPrefDTO.self, from: JSONSerialization.data(withJSONObject: savedAnswer())))
    }

    private static func text(_ json: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self) }

    /// The server keeps one row of the person's settings for the song: a PUT writes the body over it (a value left out takes its default, a
    /// list left out keeps the saved one) and answers the row, and every `/changes` answer carries it as `starterPrefs`. Answers the row kept.
    private func stubStarterPrefsServer(for song: String) throws -> () -> [String: Any]? {
        let shape = try savedAnswer()
        nonisolated(unsafe) var row: [String: Any]?
        SyncStub.routes["PUT me/starter-prefs/\(song)"] = { body in
            let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            var kept: [String: Any] = [
                "songID": song, "capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true,
                "showDiagrams": false, "chordMarks": row?["chordMarks"] ?? [Any](), "addedChords": row?["addedChords"] ?? [Any](),
                "updatedAt": shape["updatedAt"] ?? "",
            ]
            kept.merge(sent) { $1 }
            XCTAssertTrue(Set(kept.keys).isSubset(of: shape.keys), "the stand-in answers only what the server's own answer holds: \(kept.keys.sorted())")
            row = kept
            return (200, Self.text(kept))
        }
        let pull = SyncStub.routes["GET churches/\(church)/changes"]
        SyncStub.routes["GET churches/\(church)/changes"] = { body in
            let (status, text) = pull?(body) ?? (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
            var json = try! JSONSerialization.jsonObject(with: Data(text.utf8)) as! [String: Any]
            json["starterPrefs"] = row.map { [$0] } ?? [Any]()
            return (status, Self.text(json))
        }
        return { row }
    }

    func testKeyCapoChordMarksAndAddedChordsOnAStarterSongReachThePersonsOtherDevice() async throws {
        let saved = try savedSettings()
        let song = saved.songID
        XCTAssertTrue(SampleGroup.bundled.contains { $0.id == song }, "a starter song the app carries")
        let (phone, _, engine) = await signedIn()
        let server = try stubStarterPrefsServer(for: song)
        await engine.syncNow()

        SyncStub.offline = true
        phone.update(song) {
            $0.key = saved.viewKey
            $0.capo = saved.capo
            $0.marks = saved.chordMarks
            $0.addedChords = saved.addedChords
        }
        await engine.syncNow()
        XCTAssertTrue(phone.state.hasUnsentStarterPrefs(song), "offline keeps the change to send")
        XCTAssertTrue(Store(directory: dir).state.hasUnsentStarterPrefs(song), "and a relaunch keeps it")

        SyncStub.offline = false
        let calls = await requests { await engine.syncLight() }
        XCTAssertEqual(calls.filter { $0.hasPrefix("PUT") }, ["PUT me/starter-prefs/\(song)"], "a light round sends it, under the app's own id for the song")
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs(song))
        XCTAssertEqual(server()?["capo"] as? Int, saved.capo)

        let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("ipad", isDirectory: true))
        await ipadEngine.syncNow()
        let there = ipad.prefs(song)
        XCTAssertEqual(there.key, saved.viewKey)
        XCTAssertEqual(there.capo, saved.capo)
        XCTAssertEqual(there.marks, saved.chordMarks)
        XCTAssertEqual(there.addedChords, saved.addedChords)
    }

    /// The server's copy comes with every round's pull. A change made while a round is on its way, during its send or during its pull, is
    /// newer than what that round brings: it stays, and goes with the next round.
    func testAChangeMadeWhileARoundIsOnItsWayIsNotUndoneAndGoesNext() async throws {
        let song = try savedSettings().songID
        let (phone, _, engine) = await signedIn()
        let server = try stubStarterPrefsServer(for: song)
        await engine.syncNow()

        let put = try XCTUnwrap(SyncStub.routes["PUT me/starter-prefs/\(song)"])
        SyncStub.routes["PUT me/starter-prefs/\(song)"] = { body in
            phone.update(song) { $0.capo = 3 }
            return put(body)
        }
        phone.update(song) { $0.capo = 2 }
        await engine.syncLight()
        XCTAssertEqual(server()?["capo"] as? Int, 2, "the server took the capo sent")
        XCTAssertEqual(phone.prefs(song).capo, 3, "the change made during the send stays")
        XCTAssertTrue(phone.state.hasUnsentStarterPrefs(song), "and waits to go")
        SyncStub.routes["PUT me/starter-prefs/\(song)"] = put

        let pull = try XCTUnwrap(SyncStub.routes["GET churches/\(church)/changes"])
        SyncStub.routes["GET churches/\(church)/changes"] = { body in
            phone.update(song) { $0.capo = 5 }
            return pull(body)
        }
        await engine.syncLight()
        XCTAssertEqual(server()?["capo"] as? Int, 3)
        XCTAssertEqual(phone.prefs(song).capo, 5, "the pull, which brings the server's capo 3, does not undo the change made during it")
        SyncStub.routes["GET churches/\(church)/changes"] = pull

        await engine.syncLight()
        XCTAssertEqual(server()?["capo"] as? Int, 5)
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs(song))
    }

    /// A server from before these settings answers 404: the change stays on the phone, and goes once a full round finds the route.
    func testAServerWithoutStarterSongSettingsKeepsThemOnThePhoneUntilAFullRoundFindsThem() async throws {
        let song = try savedSettings().songID
        let (phone, _, engine) = await signedIn()
        await engine.syncNow()
        phone.update(song) { $0.capo = 4 }
        let first = await requests { await engine.syncNow() }
        XCTAssertTrue(first.contains("PUT me/starter-prefs/\(song)"))
        XCTAssertTrue(phone.state.hasUnsentStarterPrefs(song), "the change stays to send")
        XCTAssertEqual(phone.prefs(song).capo, 4)
        XCTAssertNil(phone.lastRefusal, "a server without the route refused nothing")
        let light = await requests { await engine.syncLight() }
        XCTAssertFalse(light.contains("PUT me/starter-prefs/\(song)"), "light rounds do not ask again")

        let server = try stubStarterPrefsServer(for: song)
        await engine.syncNow()
        XCTAssertEqual(server()?["capo"] as? Int, 4)
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs(song))
    }

    /// A starter song a leader puts in a date's lineup becomes the group's own song at its first save. Just me and the person's other groups
    /// still show the starter under its own id (as Listen's picks do, by the owner's decision), so it keeps its settings, and a change of them
    /// not yet sent still goes to the person's other devices.
    func testAStarterSongAGroupTakesAsItsOwnKeepsItsSettingsAndTheirChangeStillGoes() async throws {
        let song = try savedSettings().songID
        let (phone, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        _ = stubNewSunday()
        let server = try stubStarterPrefsServer(for: song)
        let groupRow = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "prefs-put", withExtension: "json")), encoding: .utf8)
        SyncStub.routes["PUT churches/\(church)/songs/BBBBBBBB-0000-4000-8000-000000000001/prefs"] = { _ in (200, groupRow) }

        phone.update(song) { $0.capo = 4 }
        phone.saveLineup(Lineup(entries: [LineupEntry(songID: song)]), for: phone.nextDate.id)
        await engine.syncNow()

        let copy = phone.currentSongID(song)
        XCTAssertNotEqual(copy, song, "the group took the song as its own")
        XCTAssertEqual(phone.prefs(copy).capo, 4, "the group's copy has the settings")
        XCTAssertEqual(phone.prefs(song).capo, 4, "and the starter keeps them, for Just me and the person's other groups")
        XCTAssertEqual(server()?["capo"] as? Int, 4, "the change not yet sent still went")
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs(song))
    }

    // MARK: Another person on the phone

    /// Intent (issue #1496, and "own songs, setlist and settings stay" of docs/TECH-SPEC.md, Accounts): signing out leaves a person's settings
    /// for the starter songs on the phone, so a change the server has not taken yet goes once the same person is back.
    func testAnUnsentChangeWaitsThroughASignOutAndGoesOnceItsPersonIsBack() async throws {
        let song = try savedSettings().songID
        let (phone, account, engine) = await signedIn()
        let server = try stubStarterPrefsServer(for: song)
        await engine.syncNow()

        SyncStub.offline = true
        phone.update(song) { $0.capo = 4 }
        await account.signOut(.keepSongs)
        XCTAssertEqual(phone.prefs(song).capo, 4, "the setting stays on the phone")

        SyncStub.offline = false
        await account.signInForTest(id: "anna", name: "Anna Probe")
        await engine.syncNow()
        XCTAssertEqual(server()?["capo"] as? Int, 4)
    }

    /// Intent (issue #1496): the next person to sign in finds none of the last person's settings and sends none of them, and the last person's
    /// settings on the server are not written over with the empty ones the phone holds after that.
    func testTheNextPersonNeitherSeesNorSendsAnUnsentChangeAndTheServersCopyStays() async throws {
        let song = try savedSettings().songID
        let (phone, account, engine) = await signedIn()
        let nothing = SyncStub.routes["GET churches/\(church)/changes"]
        let server = try stubStarterPrefsServer(for: song)
        await engine.syncNow()
        phone.update(song) { $0.capo = 4 }
        await engine.syncLight()
        SyncStub.offline = true
        phone.update(song) { $0.capo = 5 }
        account.signOut()
        SyncStub.offline = false

        let anna = (SyncStub.routes["POST auth/test"], SyncStub.routes["GET churches/\(church)/changes"])
        let daniel = #"{"ageConfirmed16":true,"displayName":"Daniel Bakker","id":"\#(other)"}"#
        SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(daniel),"token":"tok"}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = nothing
        await account.signInForTest(id: "daniel", name: "Daniel Bakker")
        XCTAssertEqual(phone.prefs(song).capo, 0, "Daniel opens the song as he would on a new phone")
        let calls = await requests { await engine.syncNow() }
        XCTAssertFalse(calls.contains("PUT me/starter-prefs/\(song)"), "and sends nothing of Anna's as his own")
        account.signOut()

        (SyncStub.routes["POST auth/test"], SyncStub.routes["GET churches/\(church)/changes"]) = anna
        await account.signInForTest(id: "anna", name: "Anna Probe")
        await engine.syncNow()
        XCTAssertEqual(server()?["capo"] as? Int, 4, "Anna's settings are as the server last took them")
        XCTAssertEqual(phone.prefs(song).capo, 4)
    }

    // MARK: Changed with no group open (issue #1554)

    private enum Move: CaseIterable { case add, edit, remove }

    /// A song's settings as the person sees them. `PrefBody` is what a save sends, which can leave some of them out.
    private struct Settings: Equatable {
        let key: String?, capo: Int, lyricsOnly: Bool, notes: Bool, diagrams: Bool, fit: Bool, size: Int?, columns: Int, bpm: Int?
        let marks: [ChordMark], addedChords: [AddedChord], progress: SongProgress?

        init(_ p: SongPrefs) {
            (key, capo, lyricsOnly, notes, diagrams) = (p.key, p.capo, p.lyricsOnly == true, p.showNotes, p.showDiagrams)
            (fit, size, columns, bpm) = (p.fit, p.size, p.columns, p.practiceBpm)
            (marks, addedChords, progress) = (p.marks ?? [], p.addedChords ?? [], p.progress)
        }
    }

    /// Every setting the server keeps: the ones of its saved answer (add), each of them another value (edit), or none of them (remove).
    private func make(_ move: Move, on phone: Store, _ saved: StarterPrefDTO) {
        phone.update(saved.songID) { p in
            switch move {
            case .add:
                p = SongPrefs(
                    key: saved.viewKey, capo: saved.capo, lyricsOnly: saved.lyricsOnly ? true : nil, showNotes: saved.showNotes,
                    showDiagrams: saved.showDiagrams == true, fit: saved.fitOn, size: saved.textSize, columns: Int(saved.columns) ?? 0,
                    practiceBpm: saved.practiceTempo, marks: saved.chordMarks, addedChords: saved.addedChords,
                    progress: SongProgress(server: saved.progress ?? ""))
            case .edit:
                p.key = "G"
                p.capo = 4
                p.lyricsOnly = true
                p.showNotes = true
                p.showDiagrams = false
                p.fit = true
                p.size = 5
                p.columns = 1
                p.practiceBpm = 84
                p.marks?[0].kind = .play("A")
                p.addedChords?[0].chord = "E"
                p.progress = .canPlay
            case .remove:
                p = SongPrefs()
            }
        }
    }

    /// The server ends the sign-in: it answers 401 to the next round, as when the session ran out.
    private func endSignIn(of phone: Store, _ engine: SyncEngine) async {
        let pull = SyncStub.routes["GET churches/\(church)/changes"]
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
        await engine.syncLight()
        SyncStub.routes["GET churches/\(church)/changes"] = pull
        XCTAssertNil(phone.account, "the sign-in has ended")
    }

    /// The change is still on this phone, waits no longer, and shows on another device of the person.
    private func assertReached(_ wanted: Settings, _ song: String, from phone: Store, _ order: String) async {
        XCTAssertEqual(Settings(phone.prefs(song)), wanted, "\(order): on this phone")
        XCTAssertFalse(phone.state.hasUnsentStarterPrefs(song), "\(order): still waits to be sent")
        let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent(UUID().uuidString, isDirectory: true))
        await ipadEngine.syncNow()
        XCTAssertEqual(Settings(ipad.prefs(song)), wanted, "\(order): on their other device")
    }

    /// Someone who began as Just me keeps the Library after the server ends their sign-in. What they set on a Songbook song there goes once
    /// they sign in again, and the first pull does not undo it.
    func testSettingsChangedAfterTheServerEndedTheSignInGoWhenTheSamePersonIsBack() async throws {
        let saved = try savedSettings()
        for move in Move.allCases {
            for relaunched in [false, true] {
                let order = "\(move)\(relaunched ? ", relaunched" : "")"
                let home = dir.appendingPathComponent(order, isDirectory: true)
                stubChurch()
                _ = try stubStarterPrefsServer(for: saved.songID)
                var (phone, account, engine) = await device(at: home)
                if move != .add { make(.add, on: phone, saved) }
                await engine.syncNow()

                await endSignIn(of: phone, engine)
                make(move, on: phone, saved)
                let wanted = Settings(phone.prefs(saved.songID))
                if relaunched {
                    (phone, account, engine) = await device(at: home)
                } else {
                    await account.signInForTest(id: "anna", name: "Anna Probe")
                }
                await engine.syncNow()
                await assertReached(wanted, saved.songID, from: phone, order)
            }
        }
    }

    /// The two other states with no group open: signed in and in no group, and signed in with the list of groups not read yet.
    func testSettingsChangedWhileSignedInWithNoGroupOpenGoOnceOneOpens() async throws {
        let saved = try savedSettings()
        for (state, groups) in [("in no group", (200, "[]")), ("groups not read", (500, #"{"error":true,"reason":"down"}"#))] {
            for move in Move.allCases {
                let order = "\(state), \(move)"
                stubChurch()
                _ = try stubStarterPrefsServer(for: saved.songID)
                let (phone, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
                if move != .add { make(.add, on: phone, saved) }
                await engine.syncNow()

                let listed = SyncStub.routes["GET churches"]
                SyncStub.routes["GET churches"] = { _ in groups }
                await endSignIn(of: phone, engine)
                await account.signInForTest(id: "anna", name: "Anna Probe")
                XCTAssertTrue(account.isSignedIn && phone.account?.church == nil, order)
                make(move, on: phone, saved)
                let wanted = Settings(phone.prefs(saved.songID))

                SyncStub.routes["GET churches"] = listed
                await account.restore()
                XCTAssertNotNil(phone.account?.church, order)
                await engine.syncNow()
                await assertReached(wanted, saved.songID, from: phone, order)
            }
        }
    }

    /// Somebody else signs in on the phone before the first person is back. The change is not sent as theirs, and what they use is not sent as
    /// the first person's: their pull puts their own settings where the change was.
    func testAnotherPersonsSignInBetweenSendsNobodysSettingsAsSomebodyElses() async throws {
        let song = try savedSettings().songID
        for beforeTheEnd in [true, false] {
            let order = beforeTheEnd ? "changed with no connection, then ended" : "changed after the end"
            stubChurch()
            let annas = try stubStarterPrefsServer(for: song)
            let annasRoutes = SyncStub.routes
            let (phone, account, engine) = await device(at: dir.appendingPathComponent(order, isDirectory: true))
            phone.update(song) { $0.capo = 2 }
            await engine.syncNow()
            if beforeTheEnd {
                phone.update(song) { $0.capo = 4 }
                // The round that finds the sign-in ended does not get as far as sending the change.
                SyncStub.routes["PUT me/starter-prefs/\(song)"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
            }
            await endSignIn(of: phone, engine)
            if !beforeTheEnd { phone.update(song) { $0.capo = 4 } }

            let daniel = #"{"ageConfirmed16":true,"displayName":"Daniel Bakker","id":"\#(other)"}"#
            SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(daniel),"token":"daniels"}"#) }
            SyncStub.routes["GET me"] = { _ in (200, daniel) }
            let daniels = try stubStarterPrefsServer(for: song)
            let (ipad, _, ipadEngine) = await device(at: dir.appendingPathComponent("\(order), Daniel's iPad", isDirectory: true))
            ipad.update(song) { $0.capo = 5 }
            await ipadEngine.syncNow()
            await account.signInForTest(id: "daniel", name: "Daniel Bakker")
            await engine.syncNow()
            XCTAssertEqual(daniels()?["capo"] as? Int, 5, "\(order): Anna's capo is not sent as Daniel's")
            XCTAssertEqual(phone.prefs(song).capo, 5, order)

            await endSignIn(of: phone, engine)
            SyncStub.routes = annasRoutes
            await account.signInForTest(id: "anna", name: "Anna Probe")
            await engine.syncNow()
            XCTAssertEqual(annas()?["capo"] as? Int, 2, "\(order): Daniel's capo is not sent as Anna's")
            XCTAssertEqual(phone.prefs(song).capo, 2, order)
        }
    }
}
