import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1349, and the same for the key): a tempo or key a leader saves for the team changes that value and nothing else on
/// the setlist, also when the leader's phone has not read another leader's edit yet.
@MainActor
final class TeamSaveKeepsSetlistTests: SyncTestCase {
    private let second = "5B1DB1BB-1B66-40CF-BFFC-636ED1A59F04"

    /// The server's one published date and its setlist rows as last saved.
    private final class DateServer {
        var rows: [[String: Any]] = []
        /// Seconds on the server's clock: each change and each answer moves it on.
        var now = 0
        var changedAt = 0
        func change() {
            now += 1
            changedAt = now
        }
    }

    private func row(_ id: String, song: String, tempo: Int, position: Int, key: String = "D") -> [String: Any] {
        [
            "notes": "", "tempo": tempo, "songID": song, "id": id, "links": [String](), "key": key, "arrangement": [String](), "position": position,
            "timeSignature": "4/4",
        ]
    }

    private func json(_ object: Any) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) }

    private func date(_ server: DateServer) -> String {
        #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[],"teamID":"\#(team)","id":"\#(sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"Pray first","publishedAt":"2026-10-30T10:56:00Z","songs":\#(json(server.rows))}"#
    }

    /// `/changes` answers the date when it changed after the `since` the phone sent, as the backend's does.
    private func pull(_ server: DateServer) -> String {
        let start = Date(timeIntervalSince1970: 1_793_357_754)
        let since = SyncStub.log.last?.query.flatMap { ISO8601DateFormatter().date(from: $0.replacingOccurrences(of: "since=", with: "")) }
        let dates = since.map { $0 >= start + Double(server.changedAt) } == true ? "" : date(server)
        server.now += 1
        let time = (start + Double(server.now)).formatted(.iso8601)
        let other = songJSON.replacingOccurrences(of: song, with: second).replacingOccurrences(of: "Holy", with: "Oceans")
        return #"{"notes":[],"serverTime":"\#(time)","prefs":[],"sundays":[\#(dates)],"readyMarks":[],"songs":[\#(songJSON),\#(other)]}"#
    }

    private var keyRoute: String { "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/key" }

    /// A leader's phone that has read the date, after which another leader added a song the phone has not asked about.
    private func phoneThatMissedAnAddedSong(_ server: DateServer, key: String = "D") async -> (Store, SyncEngine) {
        server.rows = [row(lineupSong, song: song, tempo: 80, position: 0, key: key)]
        let (store, _, engine) = await signedIn(changes: pull(server))
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song])

        server.rows.append(row("AAAAAAAA-A2A2-43B3-A868-71696569F56D", song: second, tempo: 92, position: 1))
        server.change()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.pull(server)) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.date(server)) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { body in
            let sent = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["songs"] as! [[String: Any]]
            server.rows = sent.enumerated().map { i, row in
                var saved = self.row(row["id"] as? String ?? UUID().uuidString, song: row["songID"] as! String, tempo: row["tempo"] as? Int ?? 92, position: i)
                saved["key"] = row["key"] as? String ?? "D"
                return saved
            }
            server.change()
            return (200, self.date(server))
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo"] = { body in
            server.rows[0]["tempo"] = (try! JSONSerialization.jsonObject(with: body) as! [String: Int])["tempo"]
            server.change()
            return (200, self.json(server.rows[0]))
        }
        SyncStub.routes[keyRoute] = { body in
            let key = (try! JSONSerialization.jsonObject(with: body) as! [String: String])["key"]!
            // As the backend checks a key on this route.
            guard key.wholeMatch(of: /[A-G][#b]?m?/) != nil else { return (400, #"{"error":true,"reason":"Bad key"}"#) }
            server.rows[0]["key"] = key
            server.change()
            return (200, self.json(server.rows[0]))
        }
        // A key saved for the team also clears the leader's own key for the song, which goes as their preferences.
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { _ in
            (200, #"{"songID":"\#(self.song)","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }
        return (store, engine)
    }

    private func assertTheAddedSongStayed(_ server: DateServer, _ store: Store) {
        XCTAssertEqual(server.rows.map { $0["songID"] as? String }, [song, second], "the added song is still on the setlist")
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song, second], "this phone reads the added song")
    }

    func testATempoSavedForTheTeamKeepsTheSongAnotherLeaderJustAdded() async {
        let server = DateServer()
        let (store, engine) = await phoneThatMissedAnAddedSong(server)
        store.saveTeamTempo(100, for: song, from: .date(sunday))
        await engine.syncNow()
        XCTAssertEqual(server.rows.first?["tempo"] as? Int, 100)
        assertTheAddedSongStayed(server, store)
    }

    func testAKeySavedForTheTeamKeepsTheSongAnotherLeaderJustAdded() async {
        let server = DateServer()
        let (store, engine) = await phoneThatMissedAnAddedSong(server)
        store.setLineupKey("E", for: song, on: sunday)
        await engine.syncNow()
        XCTAssertEqual(server.rows.first?["key"] as? String, "E")
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.key, "E")
        assertTheAddedSongStayed(server, store)
    }

    /// The server refuses B♭ and F♯ on this route, and a refused key would be lost with the leader's tap.
    func testAKeyNamedWithASignSavedForTheTeamReachesTheServer() async {
        let server = DateServer()
        let (store, engine) = await phoneThatMissedAnAddedSong(server)
        for (key, sent) in [("B♭", "Bb"), ("F♯", "F#")] {
            store.setLineupKey(key, for: song, on: sunday)
            await engine.syncNow()
            XCTAssertEqual(server.rows.first?["key"] as? String, sent)
            XCTAssertEqual(store.lineup(for: sunday).entries.first?.key, key)
        }
    }

    /// The song's own key, D, saved for the team goes by its name (PRD 6.1 D: a planned date keeps its key), not as "whatever the song is in".
    func testTheSongsOwnKeySavedForTheTeamIsTheSetlistsKey() async throws {
        let server = DateServer()
        let (store, engine) = await phoneThatMissedAnAddedSong(server, key: "E")
        store.setLineupKey("D", for: song, on: sunday)
        await engine.syncNow()
        XCTAssertEqual(server.rows.first?["key"] as? String, "D")
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.key, "D")
        assertTheAddedSongStayed(server, store)
    }

    /// SetlistSync, PhonesAgree: a key saved while `/changes` is on its way is not written over by the older key in the answer.
    func testAKeySavedWhileThePhoneIsAskingIsKept() async {
        let server = DateServer()
        let (store, engine) = await phoneThatMissedAnAddedSong(server)
        nonisolated(unsafe) var saved = false
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            if !saved { store.setLineupKey("E", for: self.song, on: self.sunday) }
            saved = true
            return (200, self.pull(server))
        }
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.key, "E")
        await engine.syncNow()
        XCTAssertEqual(server.rows.first?["key"] as? String, "E")
        assertTheAddedSongStayed(server, store)
    }
}
