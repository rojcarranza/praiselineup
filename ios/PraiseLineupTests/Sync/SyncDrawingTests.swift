import PencilKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Sync tests for drawings: notes on a group's song that follow a person to their other devices, and notes shared on a lineup song.
@MainActor
final class SyncDrawingTests: SyncTestCase {
    // MARK: Drawings

    // Intent (PLS-107, the captain: "draw notes ... during practice or rehearsal"; piece 2, PLS-110): a drawing on a group's song follows the
    // person to their other devices as a song note, a leader can share one with the team on a lineup song, and teammates see it read-only until it
    // is unshared. The notes' shapes are the backend's `NoteDTO` and the `/changes` tombstones (PLS-109, merged).
    private let note1 = "DDDDDDDD-0000-4000-8000-000000000001"
    private let note2 = "DDDDDDDD-0000-4000-8000-000000000002"
    private let inkPath = "churches/E880D9ED-9385-4F35-9923-A58B20F4C554/songs/4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03/notes"

    private func inkGroup(_ x: CGFloat) -> InkGroup {
        let points = [CGPoint(x: x, y: 1), CGPoint(x: x + 2, y: 3)].enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) / 10, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let drawing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))])
        return InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: drawing.dataRepresentation())
    }

    /// The server's answer to a note's save: the body it was sent, stored under its own id for this author.
    private func storedNote(from body: Data, id: String, authorID: String, lineupSongID: String? = nil) -> String {
        let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        var out: [String: Any] = [
            "id": id, "songID": song, "authorID": authorID, "sectionIndex": 0, "lineIndex": 0, "updatedAt": "2026-11-07T10:00:00Z",
            "body": json["body"] as? String ?? "", "shared": json["shared"] as? Bool ?? false,
        ]
        if let ls = lineupSongID ?? json["lineupSongID"] as? String { out["lineupSongID"] = ls }
        return String(decoding: try! JSONSerialization.data(withJSONObject: out), as: UTF8.self)
    }

    private func tombstone(_ id: String) -> String {
        #"{"id":"\#(id)","songID":"\#(song)","sectionIndex":0,"lineIndex":0,"body":"","shared":false,"deletedAt":"2026-11-07T10:05:00Z"}"#
    }

    private func changes(notes: String, serverTime: String = "2026-10-30T11:00:00Z") -> String {
        #"{"notes":[\#(notes)],"serverTime":"\#(serverTime)","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#
    }

    func testADrawingOnAChurchSongGoesUpAsANoteAndComesBackOnThisPersonsOtherDevice() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var posted: [String] = []
        var stored = ""
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            posted.append(json["body"] as! String)
            XCTAssertEqual(
                json["lineupSongID"] as? String, self.lineupSong, "a note on this Sunday's song names its lineup song, so a leader can share it later")
            XCTAssertEqual(json["shared"] as? Bool, false)
            stored = self.storedNote(from: body, id: self.note1, authorID: self.me)
            return (200, stored)
        }
        let group = inkGroup(1)
        store.setInk([group], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
        let sent = try XCTUnwrap(InkLayer.note(in: try XCTUnwrap(posted.first)))
        XCTAssertEqual(sent.key, "D")
        XCTAssertEqual(sent.groups, [group])
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)

        // The same person's other device finds the drawing in the changes feed, in the key it was drawn in, as their own.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: stored)) }
        let other = await device(at: dir.appendingPathComponent("other"))
        await other.2.syncNow()
        XCTAssertEqual(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups, [group])
        XCTAssertEqual(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)
        XCTAssertNil(other.0.ink(song, key: "E", capo: 0, lyricsOnly: false))
        XCTAssertEqual(other.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false), [], "my own drawing is not a teammate's")

        // A second stroke patches the same note; erased to nothing, the note is deleted and the tombstone takes it off the other device.
        var patched: [String] = []
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            patched.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["body"] as! String)
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong))
        }
        let second = inkGroup(5)
        store.setInk([group, second], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(InkLayer.note(in: patched.last ?? "")?.groups, [group, second])
        XCTAssertEqual(posted.count, 1, "the note is made once")

        var deleted = 0
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            // From here the server's feed carries the note's tombstone.
            SyncStub.routes["GET churches/\(self.church)/changes"] = { _ in
                (200, self.changes(notes: self.tombstone(self.note1), serverTime: "2026-10-30T11:01:00Z"))
            }
            return (204, "")
        }
        store.setInk([], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(deleted, 1)
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false))
        await other.2.syncNow()
        XCTAssertNil(other.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "the tombstone took it off the other device")
    }

    // Intent (PLS-461, Undo, Redo and Clear for drawings): Clear on a shared drawing deletes its note, and Undo after it posts the drawing
    // again, shared as it was. (The existing test above owns "erased to nothing deletes the note".)
    func testUndoAfterClearSendsTheDrawingAgainSharedWhenItWasShared() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var posts: [[String: Any]] = []
        var deleted = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            posts.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, self.storedNote(from: body, id: posts.count == 1 ? self.note1 : self.note2, authorID: self.me))
        }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            (200, self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            return (204, "")
        }
        let group = inkGroup(3)
        store.drawInk([group], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        store.setInkShared(true, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await engine.syncNow()

        store.clearInk(for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(deleted, 1, "Clear removes the note, and with it the drawing from the team's charts")
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false))

        XCTAssertTrue(store.undoInk(for: song, key: "D", capo: 0, lyricsOnly: false))
        await engine.syncNow()
        XCTAssertEqual(posts.count, 2, "Undo posts the drawing again")
        let again = try XCTUnwrap(posts.last)
        XCTAssertEqual(again["shared"] as? Bool, true)
        XCTAssertEqual(again["lineupSongID"] as? String, lineupSong)
        XCTAssertEqual(InkLayer.note(in: try XCTUnwrap(again["body"] as? String))?.groups, [group])
        XCTAssertNil(store.lastRefusal)
    }

    func testALeaderSharesADrawingOnALineupSongAndTeammatesSeeItReadOnlyUntilItIsUnshared() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var stored = ""
        var sharedSent: [Bool] = []
        var made = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            // The leader's note first; a later one (the teammate's own) gets its own id.
            made += 1
            let answer = self.storedNote(from: body, id: made == 1 ? self.note1 : self.note2, authorID: self.me)
            if made == 1 { stored = answer }
            return (200, answer)
        }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            sharedSent.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["shared"] as! Bool)
            stored = self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong)
            return (200, stored)
        }
        let group = inkGroup(2)
        store.setInk([group], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        store.setInkShared(true, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        XCTAssertEqual(store.outbox, [.ink(song)])
        await engine.syncNow()
        XCTAssertEqual(sharedSent, [true], "the note already names the lineup song, so sharing is one change to it")
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.shared, true)
        XCTAssertNil(store.lastRefusal)

        // A teammate's phone gets the note in the changes feed, by its author: it shows under their own ink, in the leader's key, and is never theirs.
        let theirs = stored.replacingOccurrences(of: me, with: other)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: theirs)) }
        let mate = await device(at: dir.appendingPathComponent("mate"))
        await mate.2.syncNow()
        let seen = try XCTUnwrap(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).first)
        XCTAssertEqual(seen.groups, [group])
        XCTAssertEqual(seen.author, "Daniel Bakker")
        XCTAssertEqual(seen.authorFirstName, "Daniel")
        XCTAssertNil(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "not their own drawing")
        XCTAssertEqual(mate.0.sharedInk(song, key: "E", capo: 0, lyricsOnly: false), [], "shown only in the key it was drawn in")
        XCTAssertEqual(mate.0.otherInk(song, key: "E", capo: 0, lyricsOnly: false)?.key, "D", "and the badge offers the way back to it")
        mate.0.setInk([inkGroup(9)], for: song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false).first?.groups, [group], "their own ink goes over it, never into it")
        await mate.2.syncNow()
        XCTAssertEqual(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note2, "their own drawing is its own note")

        // Unshared: the leader's phone turns shared off on the note; the teammate gets a tombstone and the drawing leaves, their own staying.
        store.setInkShared(false, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await engine.syncNow()
        XCTAssertEqual(sharedSent, [true, false])
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: self.tombstone(self.note1), serverTime: "2026-10-30T11:01:00Z")) }
        await mate.2.syncNow()
        XCTAssertEqual(mate.0.sharedInk(song, key: "D", capo: 0, lyricsOnly: false), [])
        XCTAssertNotNil(mate.0.ink(song, key: "D", capo: 0, lyricsOnly: false), "their own drawing stays")
    }

    func testSharingADrawingWhoseNoteNamesNoLineupSongMakesTheNoteAgainOnTheLineupSong() async {
        // The song is on no lineup when the drawing is made, so its note names no lineup song.
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songJSON)]}"#)
        await engine.syncNow()
        var calls: [String] = []
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            calls.append("POST \(json["lineupSongID"] as? String ?? "-") \(json["shared"] as! Bool)")
            return (200, self.storedNote(from: body, id: calls.count == 1 ? self.note1 : self.note2, authorID: self.me))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            calls.append("DELETE 1")
            return (204, "")
        }
        store.setInk([inkGroup(4)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(calls, ["POST - false"])
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.lineupSongID)

        // The lineup arrives with the song on it and the leader shares. The server cannot move a note onto a lineup song, so the note is made again.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changesJSON()) }
        await engine.syncNow()
        XCTAssertEqual(store.nextDateLineupSongID(song), lineupSong)
        store.setInkShared(true, for: song, key: "D", capo: 0, lyricsOnly: false, lineupSongID: lineupSong)
        await engine.syncNow()
        XCTAssertEqual(calls, ["POST - false", "DELETE 1", "POST \(lineupSong) true"])
        let layer = store.ink(song, key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(layer?.noteID, note2)
        XCTAssertEqual(layer?.shared, true)
        XCTAssertNil(layer?.replacesNoteID)
        XCTAssertNil(store.lastRefusal)
    }

    func testADrawingOnAHymnTheServerHasNotHeardOfStaysHereAndGoesUpOnceTheLineupSavesTheHymn() async {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        let group = inkGroup(3)
        store.setInk([group], for: "grace", key: "G", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.outbox, [], "a bundled hymn is not on the server, so its drawing stays on this device")
        _ = stubNewSunday()
        let serverID = "BBBBBBBB-0000-4000-8000-000000000001"
        var posted: [String?] = []
        SyncStub.routes["GET churches/\(church)/songs/\(serverID)/notes"] = { _ in (200, "[]") }
        SyncStub.routes["POST churches/\(church)/songs/\(serverID)/notes"] = { body in
            posted.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["lineupSongID"] as? String)
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me).replacingOccurrences(of: self.song, with: serverID))
        }
        store.saveLineup(Lineup(entries: [LineupEntry(songID: "grace")]), for: store.nextDate.id)
        await engine.syncNow()
        XCTAssertEqual(store.currentSongID("grace"), serverID)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(posted, ["CCCCCCCC-0000-4000-8000-000000000000"], "the hymn became a church song on the lineup, and its drawing went with it")
        XCTAssertEqual(store.ink(serverID, key: "G", capo: 0, lyricsOnly: false)?.groups, [group])
        XCTAssertEqual(store.ink(serverID, key: "G", capo: 0, lyricsOnly: false)?.noteID, note1)
        XCTAssertNil(store.ink("grace", key: "G", capo: 0, lyricsOnly: false))
    }

    func testAFirstSendTheServerAnsweredAfterThePhoneGaveUpIsTakenOverNotMadeTwice() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var made: [String] = []
        var patched = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[\(made.joined(separator: ","))]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            made.append(self.storedNote(from: body, id: self.note1, authorID: self.me))
            return (200, made.last!)
        }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            patched += 1
            return (200, self.storedNote(from: body, id: self.note1, authorID: self.me, lineupSongID: self.lineupSong))
        }
        SyncStub.lostAnswers = ["POST \(inkPath)"]
        store.setInk([inkGroup(6)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.ink(song)], "the answer never came, so the change waits")
        XCTAssertEqual(made.count, 1, "but the server made the note")
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(made.count, 1, "the note of this view is taken over, not made again")
        XCTAssertEqual(patched, 1)
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID, note1)
    }

    func testADrawingStillQueuedWinsOverTheServersOlderCopyOfIt() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.offline = true
        let mine = inkGroup(7)
        store.setInk([mine], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.ink(song)])
        // A pull that lands while the send is queued (this person drew during the fetch) carries the server's older copy of the drawing.
        let older = try XCTUnwrap(InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [inkGroup(8)]).noteBody)
        let body = try JSONSerialization.data(withJSONObject: ["body": older, "shared": false])
        let data = Data(changes(notes: storedNote(from: body, id: note1, authorID: me)).utf8)
        store.applyChanges(try XCTUnwrap(APIClient.decode(ChangesDTO.self, from: data)))
        XCTAssertEqual(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups, [mine], "what was drawn here stands until it is sent")
    }

    // Intent (PLS-422, drawings part; PLS-460 trace): a drawing erased, undone or cleared while its first post is in flight stays erased. The
    // layer has no note id yet, so it must wait for the server's answer, and the note the server made is looked up and deleted.
    func testADrawingErasedWhileItsFirstPostIsInFlightIsDeletedFromTheServerAndStaysErased() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var made: [String] = []
        var deleted = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[\(made.joined(separator: ","))]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            made.append(self.storedNote(from: body, id: self.note1, authorID: self.me))
            // The person erases the line while this request is out.
            store.setInk([], for: self.song, key: "D", capo: 0, lyricsOnly: false)
            return (200, made.last!)
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            made = []
            return (204, "")
        }
        store.setInk([inkGroup(9)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(deleted, 1, "the note the server made is deleted")
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false), "nothing is drawn and nothing is waiting")
    }

    func testADrawingErasedAfterItsFirstPostLostItsAnswerIsDeletedOnTheServer() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var made: [String] = []
        var deleted = 0
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[\(made.joined(separator: ","))]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            made.append(self.storedNote(from: body, id: self.note1, authorID: self.me))
            return (200, made.last!)
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            made = []
            return (204, "")
        }
        SyncStub.lostAnswers = ["POST \(inkPath)"]
        store.setInk([inkGroup(11)], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.ink(song)], "the answer never came, so the change waits")
        XCTAssertEqual(made.count, 1, "but the server made the note")
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.noteID)
        store.setInk([], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(deleted, 1, "the note the lost post made is looked up and deleted")
        XCTAssertEqual(made, [], "the server keeps no copy of the erased drawing")
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false), "nothing is drawn and nothing is waiting")
    }

    func testAnErasedDrawingTheServerNeverHeardOfLooksUpAndFindsNothingToDelete() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        store.setInk([inkGroup(10)], for: song, key: "D", capo: 0, lyricsOnly: false)
        store.setInk([], for: song, key: "D", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.ink(song, key: "D", capo: 0, lyricsOnly: false))
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("DELETE") }, "no note existed, so none is deleted")
    }

    /// Intent (the captain's words, "both phones show what the server holds"): a phone sends only the drawing that was changed on it, and an app
    /// from before drawings were marked, which kept only that one of the song's changed, sends them all once, beside a new one too.
    func testOnlyTheDrawingChangedHereIsSentAndOneChangedInAnEarlierVersionStillGoes() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        for id in [note1, note2] {
            SyncStub.routes["PATCH churches/\(church)/notes/\(id)"] = { body in (200, self.storedNote(from: body, id: id, authorID: self.me)) }
        }
        func patched() -> [String] { SyncStub.log.map(\.key).filter { $0.hasPrefix("PATCH") }.sorted() }
        store.mutate {
            $0.ink[self.song] = [
                InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [self.inkGroup(1)], noteID: self.note1),
                InkLayer(key: "E", capo: 0, lyricsOnly: false, groups: [self.inkGroup(2)], noteID: self.note2),
            ]
        }
        store.setInk([inkGroup(9)], for: song, key: "E", capo: 0, lyricsOnly: false)
        await engine.syncNow()
        XCTAssertEqual(patched(), ["PATCH churches/\(church)/notes/\(note2)"])

        let erased = "DDDDDDDD-0000-4000-8000-000000000003"
        SyncStub.routes["DELETE churches/\(church)/notes/\(erased)"] = { _ in (204, "") }
        SyncStub.routes["GET \(inkPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(inkPath)"] = { body in
            (200, self.storedNote(from: body, id: "DDDDDDDD-0000-4000-8000-000000000004", authorID: self.me))
        }
        store.mutate {
            $0.ink[self.song]?.append(InkLayer(key: "F", capo: 0, lyricsOnly: false, groups: [], noteID: erased))
            $0.ink[self.song]?.append(InkLayer(key: "G", capo: 0, lyricsOnly: false, groups: [self.inkGroup(4)]))
            $0.sync?.move(.enqueue(.ink(self.song)))
        }
        store.save()
        SyncStub.log.removeAll()
        let updated = await device(at: dir)
        await updated.2.syncNow()
        XCTAssertEqual(patched(), [note1, note2].map { "PATCH churches/\(church)/notes/\($0)" })
        XCTAssertEqual(SyncStub.log.filter { $0.key.hasPrefix("DELETE") }.map(\.key), ["DELETE churches/\(church)/notes/\(erased)"])
        XCTAssertEqual(SyncStub.log.filter { $0.key == "POST \(inkPath)" }.count, 1, "the new drawing")
        XCTAssertEqual(updated.0.outbox, [])
    }
}
