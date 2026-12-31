// Also described together with `LineNoteTests`: see the comment at the top of `LineNoteTests.swift`.

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD Q17, "a leader can share a note with the team on a setlist song"): a typed note on a group's song goes up as a song note only its
/// author reads, follows the person to their other devices, and a leader can share it with the team on a lineup song. The note's shape is the
/// backend's `NoteDTO`, `NoteBody` and the `/changes` tombstones.
@MainActor
final class SyncLineNoteTests: SyncTestCase {
    private let note1 = "DDDDDDDD-0000-4000-8000-000000000011"
    private let teammatesNote = "DDDDDDDD-0000-4000-8000-000000000012"
    private var notesPath: String { "churches/\(church)/songs/\(song)/notes" }

    /// The server's answer to a note's save: the body it was sent, stored under its own id for this author, at the place it was sent for.
    private func stored(from body: Data, id: String, authorID: String, section: Int? = nil, line: Int? = nil, lineupSongID: String? = nil) -> String {
        let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        var out: [String: Any] = [
            "id": id, "songID": song, "authorID": authorID, "sectionIndex": section ?? json["sectionIndex"] as? Int ?? 0,
            "lineIndex": line ?? json["lineIndex"] as? Int ?? 0, "updatedAt": "2026-11-07T10:00:00Z",
            "body": json["body"] as? String ?? "", "shared": json["shared"] as? Bool ?? false,
        ]
        if let ls = lineupSongID ?? json["lineupSongID"] as? String { out["lineupSongID"] = ls }
        return String(decoding: try! JSONSerialization.data(withJSONObject: out), as: UTF8.self)
    }

    private func changes(notes: String) -> String {
        #"{"notes":[\#(notes)],"serverTime":"2026-10-30T11:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#
    }

    func testATypedNoteGoesUpAtItsPlaceAndComesBackOnThisPersonsOtherDevice() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var posted: [[String: Any]] = []
        var answer = ""
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(notesPath)"] = { body in
            posted.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            answer = self.stored(from: body, id: self.note1, authorID: self.me)
            return (200, answer)
        }
        store.setLineNote("softly here", for: song, section: 0, line: 0)
        XCTAssertEqual(store.outbox, [.lineNote(song)])
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.lastRefusal)
        XCTAssertEqual(posted.count, 1)
        XCTAssertEqual(posted[0]["body"] as? String, "softly here")
        XCTAssertEqual(posted[0]["sectionIndex"] as? Int, 0)
        XCTAssertEqual(posted[0]["lineIndex"] as? Int, 0)
        XCTAssertEqual(posted[0]["shared"] as? Bool, false)
        XCTAssertEqual(store.lineNote(song, section: 0, line: 0)?.noteID, note1)

        // The same person's other device finds it in the changes feed, as their own and not as a teammate's.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: answer)) }
        let other = await device(at: dir.appendingPathComponent("other"))
        await other.2.syncNow()
        XCTAssertEqual(other.0.lineNote(song, section: 0, line: 0)?.text, "softly here")
        XCTAssertEqual(other.0.sharedLineNotes(song), [])
        XCTAssertEqual(store.state.ink[song] ?? [], [], "a typed note is not a drawing")

        // A changed text patches the same note; a deleted one is deleted on the server and its tombstone takes it off the other device.
        var patched: [String] = []
        var deleted = 0
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            patched.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["body"] as! String)
            return (200, self.stored(from: body, id: self.note1, authorID: self.me, section: 0, line: 0))
        }
        store.setLineNote("quieter", for: song, section: 0, line: 0)
        await engine.syncNow()
        XCTAssertEqual(patched, ["quieter"])
        XCTAssertEqual(posted.count, 1, "the note is made once")
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted += 1
            SyncStub.routes["GET churches/\(self.church)/changes"] = { _ in
                (
                    200,
                    self.changes(
                        notes:
                            #"{"id":"\#(self.note1)","songID":"\#(self.song)","sectionIndex":0,"lineIndex":0,"body":"","shared":false,"deletedAt":"2026-11-07T10:05:00Z"}"#
                    )
                )
            }
            return (204, "")
        }
        store.removeLineNote(for: song, section: 0, line: 0)
        XCTAssertEqual(store.lineNotes(song), [], "gone at once on this device")
        await engine.syncNow()
        XCTAssertEqual(deleted, 1)
        XCTAssertEqual(store.rawLineNotes(song), [])
        await other.2.syncNow()
        XCTAssertEqual(other.0.lineNotes(song), [], "the tombstone took it off the other device")
    }

    func testALeaderSharesANoteOnALineupSongAndATeammateSeesItWithTheLeadersNameUntilItIsUnshared() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var sharedSent: [Bool] = []
        var answer = ""
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(notesPath)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sharedSent.append(json["shared"] as? Bool ?? false)
            XCTAssertEqual(json["lineupSongID"] as? String, self.lineupSong, "a note on this Sunday's song names its lineup song, so a leader can share it")
            XCTAssertEqual(json["lineIndex"] as? Int, LineNote.heading)
            answer = self.stored(from: body, id: self.note1, authorID: self.me)
            return (200, answer)
        }
        store.setLineNote("build here", for: song, section: 1, line: LineNote.heading)
        await engine.syncNow()
        store.setLineNoteShared(true, for: song, section: 1, line: LineNote.heading, lineupSongID: lineupSong)
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            sharedSent.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["shared"] as! Bool)
            answer = self.stored(from: body, id: self.note1, authorID: self.me, section: 1, line: LineNote.heading, lineupSongID: self.lineupSong)
            return (200, answer)
        }
        await engine.syncNow()
        XCTAssertEqual(sharedSent, [false, true])
        XCTAssertEqual(store.lineNote(song, section: 1, line: LineNote.heading)?.shared, true)

        // The teammate's phone: the leader's note arrives as a shared one under the leader's name, and never as the teammate's own.
        let teammate = await device(at: dir.appendingPathComponent("teammate"))
        let theirs = answer.replacingOccurrences(of: me, with: other).replacingOccurrences(of: #""shared":false"#, with: #""shared":true"#)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(notes: theirs)) }
        await teammate.2.syncNow()
        XCTAssertEqual(teammate.0.lineNotes(song), [])
        let seen = try XCTUnwrap(teammate.0.sharedLineNotes(song).first)
        XCTAssertEqual(seen.text, "build here")
        XCTAssertEqual(seen.author, "Daniel Bakker")

        // Unshared, the server sends the teammate a tombstone and the note leaves their chart.
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                self.changes(
                    notes:
                        #"{"id":"\#(self.note1)","songID":"\#(self.song)","sectionIndex":1,"lineIndex":-1,"body":"","shared":false,"deletedAt":"2026-11-07T10:05:00Z"}"#
                )
            )
        }
        await teammate.2.syncNow()
        XCTAssertEqual(teammate.0.sharedLineNotes(song), [])
    }

    func testANoteDeletedWhileItsFirstSendIsUnderWayIsDeletedOnTheServerToo() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var deleted: [String] = []
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(notesPath)"] = { body in
            store.removeLineNote(for: self.song, section: 0, line: 0)
            return (200, self.stored(from: body, id: self.note1, authorID: self.me))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted.append(self.note1)
            return (204, "")
        }
        store.setLineNote("softly here", for: song, section: 0, line: 0)
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(deleted, [note1], "the note the send made is deleted")
        XCTAssertEqual(store.rawLineNotes(song), [])
        XCTAssertEqual(store.outbox, [])
    }

    func testANoteWhoseLineAChartEditTookOutCanBeFoundOnItsHeadingAndDeleted() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(store.song(song)?.chart.sections.first?.lines.count, 1, "the song has one line")
        var deleted: [String] = []
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(notesPath)"] = { body in (200, self.stored(from: body, id: self.note1, authorID: self.me)) }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted.append(self.note1)
            return (204, "")
        }
        store.setLineNote("was on line 3", for: song, section: 0, line: 2)
        await engine.syncNow()
        XCTAssertEqual(store.lineNote(song, section: 0, line: LineNote.heading)?.text, "was on line 3", "it shows on its section's heading")
        store.removeLineNote(for: song, section: 0, line: LineNote.heading)
        XCTAssertNil(store.lineNote(song, section: 0, line: LineNote.heading))
        await engine.syncNow()
        XCTAssertEqual(deleted, [note1], "the delete at the heading reaches the server")
        XCTAssertEqual(store.rawLineNotes(song), [])
    }

    func testAHeadingShowingItsOwnNoteAndAMovedOneOpensBothAndSavingKeepsOneNoteThere() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.setLineNote("intro", for: song, section: 0, line: LineNote.heading)
        store.setLineNote("softly", for: song, section: 0, line: 2)
        XCTAssertEqual(store.lineNotes(song, section: 0, line: LineNote.heading).map(\.text), ["intro", "softly"], "the heading shows both")
        store.setLineNote("intro, softly", for: song, section: 0, line: LineNote.heading)
        XCTAssertEqual(store.lineNotes(song).map(\.text), ["intro, softly"], "one note to a place")
        XCTAssertEqual(store.lineNote(song, section: 0, line: LineNote.heading)?.isHeading, true)
        store.setLineNote("again", for: song, section: 0, line: 2)
        store.removeLineNote(for: song, section: 0, line: LineNote.heading)
        XCTAssertEqual(store.lineNotes(song), [], "deleting at the heading deletes every note it shows")
    }

    /// Intent (PRD 6.6 rule 3): a private note is shown to nobody else until its author shares it.
    func testAPrivateNotesWordsSavedWithASharedNotesGoUpUnshared() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let privateNote = "DDDDDDDD-0000-4000-8000-000000000013"
        store.mutate {
            $0.lineNotes[self.song] = [
                LineNote(section: 0, line: LineNote.heading, text: "build here", noteID: self.note1, lineupSongID: self.lineupSong, shared: true),
                LineNote(section: 0, line: 2, text: "my wrist hurts", noteID: privateNote),
            ]
        }
        var sent: [(body: String, shared: Bool)] = []
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent.append((json["body"] as! String, json["shared"] as! Bool))
            return (200, self.stored(from: body, id: self.note1, authorID: self.me, section: 0, line: LineNote.heading, lineupSongID: self.lineupSong))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(privateNote)"] = { _ in (204, "") }
        store.setLineNote("build here\nmy wrist hurts", for: song, section: 0, line: LineNote.heading)
        await engine.syncNow()
        XCTAssertEqual(sent.map(\.body), ["build here\nmy wrist hurts"])
        XCTAssertEqual(sent.map(\.shared), [false], "the private note's words went up shared with the team")
        XCTAssertEqual(store.outbox, [])
    }

    func testANoteDeletedAfterItsFirstSendLostItsAnswerIsDeletedOnTheServer() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var serverNotes = "[]"
        var deleted: [String] = []
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, serverNotes) }
        SyncStub.routes["POST \(notesPath)"] = { body in
            serverNotes = "[\(self.stored(from: body, id: self.note1, authorID: self.me))]"
            return (200, serverNotes)
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note1)"] = { _ in
            deleted.append(self.note1)
            serverNotes = "[]"
            return (204, "")
        }
        SyncStub.lostAnswers = ["POST \(notesPath)"]
        store.setLineNote("softly here", for: song, section: 0, line: 0)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.lineNote(song)], "the send waits to be tried again")
        XCTAssertNil(store.rawLineNotes(song).first?.noteID)
        store.removeLineNote(for: song, section: 0, line: 0)
        await engine.syncNow()
        XCTAssertEqual(deleted, [note1], "the note the lost send made is deleted")
        XCTAssertEqual(store.rawLineNotes(song), [])
        XCTAssertEqual(store.outbox, [])
    }

    func testANoteOnASongOnlyThisDeviceKnowsIsKeptHereAndSendsNothing() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.setLineNote("softly", for: "local-only-song", section: 0, line: 0)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.lineNotes("local-only-song").map(\.text), ["softly"])
        _ = engine
    }

    // MARK: Which notes are sent

    /// A second note of this person's, at another line of the song.
    private let note2 = "DDDDDDDD-0000-4000-8000-000000000014"

    private func patchedNotes() -> [String] { SyncStub.log.map(\.key).filter { $0.hasPrefix("PATCH") } }

    /// Intent (the captain's words, "both phones show what the server holds"): a phone sends only the note that was changed on it, since the
    /// person may have changed the song's other notes on another device this phone has not read.
    func testOnlyTheNoteChangedHereIsSent() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        store.mutate {
            $0.lineNotes[self.song] = [
                LineNote(section: 0, line: 0, text: "softly here", noteID: self.note1), LineNote(section: 1, line: 0, text: "build", noteID: self.note2),
            ]
        }
        for id in [note1, note2] {
            SyncStub.routes["PATCH churches/\(church)/notes/\(id)"] = { body in (200, self.stored(from: body, id: id, authorID: self.me, section: 1, line: 0)) }
        }
        store.setLineNote("build slowly", for: song, section: 1, line: 0)
        await engine.syncNow()
        XCTAssertEqual(patchedNotes(), ["PATCH churches/\(church)/notes/\(note2)"])
        XCTAssertEqual(store.outbox, [])
    }

    /// An app from before notes were marked says of a waiting song only that one of its notes changed, not which: all of them go, as they did
    /// there, and none is lost, beside a new one too.
    func testNotesChangedInAnEarlierVersionOfTheAppStillGo() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var deleted = LineNote(section: 1, line: 0, text: "build", noteID: note2)
        deleted.deleted = true
        store.mutate {
            $0.lineNotes[self.song] = [
                LineNote(section: 0, line: 0, text: "changed offline", noteID: self.note1), deleted, LineNote(section: 1, line: 1, text: "new offline"),
            ]
            $0.sync?.move(.enqueue(.lineNote(self.song)))
        }
        store.save()
        var sent: [String] = []
        func text(_ body: Data) -> String { (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["body"] as! String }
        SyncStub.routes["PATCH churches/\(church)/notes/\(note1)"] = { body in
            sent.append("changed \(text(body))")
            return (200, self.stored(from: body, id: self.note1, authorID: self.me, section: 0, line: 0))
        }
        SyncStub.routes["DELETE churches/\(church)/notes/\(note2)"] = { _ in
            sent.append("deleted")
            return (204, "")
        }
        SyncStub.routes["GET \(notesPath)"] = { _ in (200, "[]") }
        SyncStub.routes["POST \(notesPath)"] = { body in
            sent.append("made \(text(body))")
            return (201, self.stored(from: body, id: "DDDDDDDD-0000-4000-8000-000000000015", authorID: self.me, section: 1, line: 1))
        }
        let updated = await device(at: dir)
        await updated.2.syncNow()
        XCTAssertEqual(sent.sorted(), ["changed changed offline", "deleted", "made new offline"])
        XCTAssertEqual(updated.0.outbox, [])
    }
}
