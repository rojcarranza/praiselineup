import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (the owner's decision on a corrected key name, PRD 6.1 D): when a leader corrects the name of a song's key, every date planned with
/// the song takes the corrected name and keeps its chords, a passed date and a date in another key too, and nobody edits a date. A key a person
/// chose for themselves counts from the same name, so it keeps its chords too. The orders two leaders and a member can do this in are played by
/// proofs/cases/R6.sh; here is what one phone holds and sends.
@MainActor
final class CorrectedKeyTests: SyncTestCase {
    private let passed = "2B6F0E51-7C1D-4E0B-9F43-0D1C5A7E9B22"
    private let passedRow = "6D0A4C9E-52B7-4B0F-8C55-3A1E7F60D9C4"

    /// The song is in D.
    private var planned: [String: String] { [sunday: "D", passed: "A"] }
    /// The key of each date as the server holds it now, where a change comes after the phone's first read.
    private var datesPlay: [String: String] = [:]
    private var datesJSON: [String] {
        let coming = sundayJSON()
        let before = coming.replacingOccurrences(of: sunday, with: passed).replacingOccurrences(of: lineupSong, with: passedRow)
            .replacingOccurrences(of: "2036-11-08", with: "2026-05-10")
        return [(coming, sunday), (before, passed)].map { json, date in
            json.replacingOccurrences(of: #""key":"D""#, with: #""key":"\#(datesPlay[date]!)""#)
                .replacingOccurrences(of: "10:55:56Z", with: datesPlay[date] == planned[date] ? "10:55:56Z" : "11:05:00Z")
        }
    }
    /// The song after a leader corrected its key to B minor, the relative minor its chords belong to.
    private var correctedJSON: String {
        songJSON.replacingOccurrences(of: #""key":"D""#, with: #""key":"Bm""#).replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
    }
    private var ownKeyJSON: String {
        #"{"songID":"\#(song)","viewKey":"E","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#
    }

    private func answer(songs: [String] = [], dates: [String] = [], prefs: [String] = []) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T11:00:00Z","prefs":[\#(prefs.joined(separator: ","))],"sundays":[\#(dates.joined(separator: ","))],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }

    /// A phone that has read the group, against a server with nothing newer from then on.
    private func phone(role: String = "church_admin") async -> (Store, AccountModel, SyncEngine) {
        datesPlay = planned
        let (store, account, engine) = await signedIn(role: role, changes: answer(songs: [songJSON], dates: datesJSON, prefs: [ownKeyJSON]))
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, "[\(self.datesJSON.joined(separator: ","))]") }
        await engine.syncNow()
        XCTAssertEqual(shown(store), ["D [D]Holy", "A [A]Holy", "own E plays E"], "before the correction")
        changes(answer())
        stubSaves()
        return (store, account, engine)
    }

    private func changes(_ json: String) { SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, json) } }

    private func stubSaves() {
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { [song] in (200, storedSong(from: $0, id: song, version: 2)) }
        for (date, row) in [(sunday, lineupSong), (passed, passedRow)] {
            SyncStub.routes["PUT churches/\(church)/sundays/\(date)/songs/\(row)/key"] = { [song] body in
                let key = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["key"] as! String
                self.datesPlay[date] = key
                return (
                    200,
                    #"{"notes":"","tempo":80,"songID":"\#(song)","id":"\#(row)","links":[],"key":"\#(key)","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
                )
            }
        }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { [ownKeyJSON] _ in (200, ownKeyJSON) }
    }

    /// What the two dates play and what this person's own key makes of the chart: the key's name and its first chord.
    private func shown(_ store: Store) -> [String] {
        let dates = [sunday, passed].map { date in
            store.lineupSong(song, on: date).map { "\($0.key) \($0.chordPro.split(separator: "\n").first { $0.hasPrefix("[") } ?? "")" } ?? "not on the date"
        }
        let library = store.song(song)!
        let own = library.chartKey(store.prefs(song))
        return dates + ["own \(own) plays \(ChordDisplay(writtenKey: library.key, key: own, capo: 0, nashville: false).name(for: "D"))"]
    }
    private let corrected = ["Bm [D]Holy", "F♯m [A]Holy", "own C♯m plays E"]

    /// Each key the phone sent, in order, by what it is the key of.
    private var keysSent: [String] {
        SyncStub.log.compactMap { call in
            let json = (try? JSONSerialization.jsonObject(with: call.body)) as? [String: Any]
            return switch call.key {
            case "PUT churches/\(church)/songs/\(song)": "song \(json?["key"] ?? "none")"
            case "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/key": "coming \(json?["key"] ?? "none")"
            case "PUT churches/\(church)/sundays/\(passed)/songs/\(passedRow)/key": "passed \(json?["key"] ?? "none")"
            case "PUT churches/\(church)/songs/\(song)/prefs": "own \(json?["viewKey"] ?? "none")"
            default: nil
            }
        }
    }

    /// The app may be closed before the correction is sent: what is owed to the server is kept with it.
    func testACorrectedNameGoesToEveryDateAndEachKeepsItsChords() async throws {
        let (store, _, _) = await phone()
        let opened = store.editorOpening(store.song(song)!)
        var draft = SongEditorDraft(song: opened.song)
        draft.key = "Bm"
        store.saveFromEditor(draft.song(existing: opened.song, id: song), openedOn: opened)
        XCTAssertEqual(shown(store), corrected, "at once, with nothing sent")
        store.save()

        let (next, _, engine) = await device(at: dir)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["song Bm", "coming Bm", "passed F#m", "own C♯m"], "the dates' keys follow the name")
        let own = try XCTUnwrap(SyncStub.log.first { $0.key == "PUT churches/\(church)/songs/\(song)/prefs" })
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: own.body) as? [String: Any])
        XCTAssertEqual(body["changed"] as? [String], ["viewKey"], "the person's other settings stay as they set them elsewhere")
        XCTAssertEqual(shown(next), corrected)
        XCTAssertEqual(next.outbox, [])
    }

    /// An older app sends the corrected name alone. The next leader's phone that reads it corrects the dates.
    func testALeadersPhoneCorrectsTheDatesASaveFromAnOlderAppLeft() async {
        let (store, _, engine) = await phone()
        changes(answer(songs: [correctedJSON]))
        await engine.syncNow()
        changes(answer())
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["coming Bm", "passed F#m", "own C♯m"])
        XCTAssertEqual(shown(store), corrected)
    }

    /// A member's phone may not save a date's key, and takes it from the server. Their own key is theirs to send.
    func testAMembersPhoneSendsOnlyTheirOwnKey() async {
        let (store, _, engine) = await phone(role: "member")
        datesPlay = [sunday: "Bm", passed: "F#m"]
        changes(answer(songs: [correctedJSON], dates: datesJSON))
        await engine.syncNow()
        XCTAssertEqual(shown(store), corrected)
        changes(answer())
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["own C♯m"])
    }

    /// A person's other device already moved their own key: the one in the answer is not moved again.
    func testAnOwnKeyAlreadyCorrectedOnAnotherDeviceIsTakenAsItIs() async {
        let (store, _, engine) = await phone(role: "member")
        datesPlay = [sunday: "Bm", passed: "F#m"]
        changes(answer(songs: [correctedJSON], dates: datesJSON, prefs: [ownKeyJSON.replacingOccurrences(of: #""E""#, with: #""C♯m""#)]))
        await engine.syncNow()
        XCTAssertEqual(shown(store).last, corrected.last)
        XCTAssertEqual(store.outbox, [])
    }

    /// A leader picks a key for the coming date with no connection and opens their band. An older app corrects the name meanwhile, and the round
    /// that sends the leader's change reads the church first, which is not open then.
    func testAKeyThatWaitsInAClosedGroupKeepsItsChords() async throws {
        let (store, account, engine) = await phone()
        SyncStub.offline = true
        store.setLineupKey("E", for: song, on: sunday)
        SyncStub.offline = false
        try await openABand(store, account)
        changes(answer(songs: [correctedJSON], dates: datesJSON))
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["own none", "coming C#m", "passed F#m"], "a key picked for the team takes the leader's own away")
        SyncStub.offline = true
        store.open(group: UUID(uuidString: church)!)
        XCTAssertEqual(shown(store), ["C♯m [E]Holy", "F♯m [A]Holy", "own Bm plays D"])
    }

    /// A member has their band open when the corrected name and the dates' keys reach the church. The whole of it is read, and nothing in the
    /// answer says that their own key was chosen under the name before.
    func testAnOwnKeyInAClosedGroupKeepsItsChords() async throws {
        let (store, account, engine) = await phone(role: "member")
        try await openABand(store, account)
        let groups = SyncStub.routes["GET churches"]!
        SyncStub.routes["GET churches"] = { body in (200, groups(body).1.replacingOccurrences(of: "church_admin", with: "member")) }
        datesPlay = [sunday: "Bm", passed: "F#m"]
        changes(answer(songs: [correctedJSON], dates: datesJSON, prefs: [ownKeyJSON]))
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(keysSent, ["own C♯m"])
        SyncStub.offline = true
        store.open(group: UUID(uuidString: church)!)
        XCTAssertEqual(shown(store), corrected)
    }

    /// A song of the person's own, corrected on their iPad, keeps its chords in the key they chose for it on the iPhone.
    func testAnOwnSongCorrectedOnAnotherDeviceKeepsTheChordsOfTheOwnKey() throws {
        let store = Store(directory: dir)
        store.grantPlus()
        store.startJustMe()
        store.add(Song(id: "mine", title: "Mine", artist: "", key: "D", time: "4/4", bpm: 80, chordPro: "[D]Mine"))
        store.update("mine") { $0.key = "E" }
        var song = try XCTUnwrap(store.song("mine"))
        XCTAssertEqual(song.own, true)
        song.key = "Bm"
        let body = String(decoding: try JSONEncoder().encode(song), as: UTF8.self)
        store.mergeOwnSongs([OwnSongDTO(id: "mine", body: body, updatedAt: .now.addingTimeInterval(60), deleted: false)])
        XCTAssertEqual(store.song("mine")?.key, "Bm")
        XCTAssertEqual(store.prefs("mine").key, "C♯m")
    }
}
