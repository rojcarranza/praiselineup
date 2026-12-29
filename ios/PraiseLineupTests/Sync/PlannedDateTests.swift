import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.1 D and 6.6 rule 23; R6 in docs/ARCHITECTURE.md): a planned date keeps the key, tempo and time it was planned with after a
/// leader changes the song's own, and every phone reads the same, whether it read the date before the change or after it. The server keeps the
/// three on the date and sends a date again only when the date changes.
@MainActor
final class PlannedDateTests: SyncTestCase {
    /// What a date plays of a song: "D 92 4/4 [D]Holy".
    private func played(_ store: Store, _ songID: String? = nil, on date: String? = nil) -> String {
        guard let song = store.lineupSong(songID ?? self.song, on: date ?? sunday) else { return "not on the date" }
        return "\(song.key) \(song.bpm) \(song.time) \(song.chordPro.split(separator: "\n").first { $0.hasPrefix("[") } ?? "")"
    }

    /// The date, planned in the song's own key, tempo and time.
    private var plannedAsTheSong: String { sundayJSON().replacingOccurrences(of: #""tempo":80"#, with: #""tempo":92"#) }

    /// The song after a leader gave it another key, tempo and time in the library.
    private var changedSong: String {
        songJSON.replacingOccurrences(of: #""key":"D""#, with: #""key":"A""#).replacingOccurrences(of: "[D]Holy", with: "[A]Holy")
            .replacingOccurrences(of: #""tempo":92"#, with: #""tempo":120"#).replacingOccurrences(of: #"4\/4"#, with: #"3\/4"#)
            .replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
    }

    private func answer(dates: [String], songs: [String], at second: Int) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T11:00:0\#(second)Z","prefs":[],"sundays":[\#(dates.joined(separator: ","))],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }

    /// A server whose song changed after the date was planned: a phone that asks for what changed since it read the date gets the song alone.
    private func stubASongChangedAfterTheDate() {
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            let whole = SyncStub.log.last?.query == nil
            return (200, self.answer(dates: whole ? [self.plannedAsTheSong] : [], songs: [self.changedSong], at: 2))
        }
    }

    func testAPhoneThatReadTheDateBeforeTheSongChangedAndOneThatReadItAfterPlayTheSame() async {
        let (before, _, engine) = await signedIn(role: "member", changes: answer(dates: [plannedAsTheSong], songs: [songJSON], at: 1))
        await engine.syncNow()
        XCTAssertEqual(played(before), "D 92 4/4 [D]Holy")

        stubASongChangedAfterTheDate()
        await engine.syncNow()
        let (after, _, afterEngine) = await device(at: dir.appendingPathComponent("after", isDirectory: true))
        await afterEngine.syncNow()
        for (phone, store) in [("before", before), ("after", after)] {
            XCTAssertEqual(store.song(song)?.key, "A", "\(phone): the phone read the changed song")
            XCTAssertEqual(played(store), "D 92 4/4 [D]Holy", "\(phone): the date plays as planned")
        }
    }

    /// The leader who makes the change sees the date stay too, with no round in between.
    func testALeadersOwnChangeOfTheSongLeavesTheirDateAsPlanned() async {
        let (store, _, engine) = await signedIn(changes: answer(dates: [plannedAsTheSong], songs: [songJSON], at: 1))
        await engine.syncNow()
        changeTheSong(in: store)
        XCTAssertEqual(played(store), "D 92 4/4 [D]Holy")
    }

    /// A leader gives the song another tempo, with Save for team in the library, and another key and time, in the song editor.
    private func changeTheSong(in store: Store) {
        store.saveTeamTempo(120, for: song, from: .library)
        var edited = store.song(song)!
        edited.key = "A"
        edited.time = "3/4"
        edited.chordPro = edited.chordPro.replacingOccurrences(of: "[D]", with: "[A]")
        store.saveEdited(edited)
        XCTAssertEqual(store.song(song).map { "\($0.key) \($0.bpm) \($0.time)" }, "A 120 3/4")
    }

    /// The song's own tempo or key, saved for the date, is the date's from then on, as any other is.
    func testATempoAndAKeySavedForTheDateStayWhereTheyAreTheSongsOwn() async {
        let (store, _, engine) = await signedIn(
            changes: answer(dates: [sundayJSON().replacingOccurrences(of: #""key":"D""#, with: #""key":"E""#)], songs: [songJSON], at: 1))
        await engine.syncNow()
        XCTAssertEqual(played(store), "E 80 4/4 [E]Holy")
        store.saveTeamTempo(92, for: song, from: .date(sunday))
        store.setLineupKey("D", for: song, on: sunday)
        changeTheSong(in: store)
        XCTAssertEqual(played(store), "D 92 4/4 [D]Holy")
    }

    /// A song put on a date goes to the server with what the leader saw, so a change of the song they had not read yet does not plan another.
    func testASongAddedToADateIsPlannedAsTheLeaderSawIt() async throws {
        let (store, _, engine) = await signedIn(changes: answer(dates: [], songs: [songJSON], at: 1))
        await engine.syncNow()
        let server = stubNewSunday()
        let sent = SyncStub.routes["PUT churches/\(church)/sundays/\(server.sunday)/songs"]!
        nonisolated(unsafe) var rows: [[String: Any]] = []
        SyncStub.routes["PUT churches/\(church)/sundays/\(server.sunday)/songs"] = { body in
            rows = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["songs"] as! [[String: Any]]
            return sent(body)
        }
        let date = store.planDate(kind: .service, date: Date(timeIntervalSince1970: 2_109_834_000), place: "", sets: [], assignments: [:])
        store.saveLineup(Lineup(entries: [LineupEntry(songID: song)]), for: date.id)
        await engine.syncNow()
        let row = try XCTUnwrap(rows.first)
        XCTAssertEqual(row["key"] as? String, "D")
        XCTAssertEqual(row["tempo"] as? Int, 92)
        XCTAssertEqual(row["timeSignature"] as? String, "4/4")
    }

    /// A phone updated from an app that kept the song's own key, tempo and time as nothing reads the date again, once.
    func testAPhoneUpdatedFromAnOlderAppReadsThePlannedValuesOnce() async throws {
        let (old, _, oldEngine) = await signedIn(role: "member", changes: answer(dates: [plannedAsTheSong], songs: [songJSON], at: 1))
        await oldEngine.syncNow()
        old.save()
        try saveAsAnOlderApp(at: dir)

        stubASongChangedAfterTheDate()
        let (store, _, engine) = await device(at: dir)
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(played(store), "D 92 4/4 [D]Holy")
        await engine.syncNow()
        XCTAssertEqual(asked, [nil, "since=2026-10-30T11:00:02Z"], "the whole group is read once, then only what changed")
    }

    /// The date a waiting Ready keeps out of that one whole read is still to be read, so the next pull reads the whole group again.
    func testADateLeftOutOfTheWholeReadIsReadByTheNextOne() async throws {
        let (old, _, oldEngine) = await signedIn(role: "member", changes: answer(dates: [plannedAsTheSong], songs: [songJSON], at: 1))
        await oldEngine.syncNow()
        old.save()
        try saveAsAnOlderApp(at: dir)

        stubASongChangedAfterTheDate()
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (204, "") }
        let (store, _, engine) = await device(at: dir)
        let changes = SyncStub.routes["GET churches/\(church)/changes"]!
        nonisolated(unsafe) var tapped = false
        SyncStub.routes["GET churches/\(church)/changes"] = { body in
            if !tapped { store.setReady(true, for: self.song) }
            tapped = true
            return changes(body)
        }
        SyncStub.log.removeAll()
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "the Ready mark was sent")
        XCTAssertEqual(asked, [nil, nil])
        XCTAssertEqual(played(store), "D 92 4/4 [D]Holy")
    }

    /// What each pull asked for, nil for the whole group.
    private var asked: [String?] { SyncStub.log.filter { $0.key == "GET churches/\(church)/changes" }.map(\.query) }

    /// Takes out of the saved file what an app from before this rule did not hold: the date's key, tempo and time, which were the song's own,
    /// and the note that the whole group was read since.
    private func saveAsAnOlderApp(at home: URL) throws {
        let file = home.appendingPathComponent("church.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var lineups = try XCTUnwrap(json["lineups"] as? [String: [String: Any]])
        let entries = try XCTUnwrap(lineups[sunday]?["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.count, 1)
        lineups[sunday]?["entries"] = entries.map { $0.filter { !["key", "bpm", "time"].contains($0.key) } }
        json["lineups"] = lineups
        var sync = try XCTUnwrap(json["sync"] as? [String: Any])
        sync["plannedValuesRead"] = nil
        json["sync"] = sync
        try JSONSerialization.data(withJSONObject: json).write(to: file)
    }
}
