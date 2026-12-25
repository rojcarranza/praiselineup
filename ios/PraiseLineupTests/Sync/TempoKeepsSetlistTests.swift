import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1349): a tempo a leader saves for the team takes back nobody's edit to the setlist, also one the leader's phone has
/// not read yet.
@MainActor
final class TempoKeepsSetlistTests: SyncTestCase {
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

    private func row(_ id: String, song: String, tempo: Int, position: Int) -> [String: Any] {
        [
            "notes": "", "tempo": tempo, "songID": song, "id": id, "links": [String](), "key": "D", "arrangement": [String](), "position": position,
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

    func testATempoSavedForTheTeamKeepsTheSongAnotherLeaderJustAdded() async {
        let server = DateServer()
        server.rows = [row(lineupSong, song: song, tempo: 80, position: 0)]
        let (store, _, engine) = await signedIn(changes: pull(server))
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song])

        // Another leader adds a song; this phone has not asked since.
        server.rows.append(row("AAAAAAAA-A2A2-43B3-A868-71696569F56D", song: second, tempo: 92, position: 1))
        server.change()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.pull(server)) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.date(server)) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { body in
            let sent = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["songs"] as! [[String: Any]]
            server.rows = sent.enumerated().map { i, row in
                self.row(row["id"] as? String ?? UUID().uuidString, song: row["songID"] as! String, tempo: row["tempo"] as? Int ?? 92, position: i)
            }
            server.change()
            return (200, self.date(server))
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo"] = { body in
            server.rows[0]["tempo"] = (try! JSONSerialization.jsonObject(with: body) as! [String: Int])["tempo"]
            server.change()
            return (200, self.json(server.rows[0]))
        }
        store.saveTeamTempo(100, for: song, from: .date(sunday))
        await engine.syncNow()
        XCTAssertEqual(server.rows.first?["tempo"] as? Int, 100)
        XCTAssertEqual(server.rows.map { $0["songID"] as? String }, [song, second], "the added song is still on the setlist")
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song, second], "this phone reads the added song")
    }
}
