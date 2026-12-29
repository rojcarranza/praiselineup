import Foundation

@testable import PraiseLineup

/// The server of one case: a church with one song and one published date that plays it, its leader A and its member B. It answers as the
/// backend does, gives each person's settings to that person only, and writes down every change that reaches the group, with any word in it
/// that the change has no need of. What the real server does with a request is in its own repository and is not checked here.
@MainActor
final class TeamServer {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    static let place = "913C3D93-A2A2-43B3-A868-71696569F56C"
    static let people = [
        "A": (id: "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", role: "church_admin"), "B": (id: "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", role: "member"),
    ]
    /// Every case has a server of its own, found by the host its phones ask.
    static var byHost: [String: TeamServer] = [:]

    private var song: [String: Any] = [
        "id": TeamServer.song, "title": "Holy", "artist": "", "writers": "", "copyright": "Public domain", "publisher": "",
        // The app writes a song's credits into its chart, so a chart without them would not be the one a phone holds.
        "chordpro": "{copyright: Public domain}\n[C]La",
        "key": "C", "tempo": 80, "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false, "source": "public_domain",
        "archived": false, "version": 1,
    ]
    private var tempo = 72
    private var prefs: [String: [String: Any]] = [:]
    private var starterPrefs: [String: [String: Any]] = [:]
    private var ready: [String: Bool] = [:]
    private var signIns = 0
    /// Sign-ins the server has ended.
    var refused: Set<String> = []
    private(set) var sent: [String] = []

    private var row: [String: Any] {
        [
            "id": Self.place, "songID": Self.song, "position": 0, "key": "C", "tempo": tempo, "timeSignature": "4/4", "notes": "", "links": [String](),
            "arrangement": [String](),
        ]
    }
    private var day: [String: Any] {
        [
            "id": Self.date, "teamID": Self.team, "title": "Harvest", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z", "notes": "",
            "scriptNote": "", "kind": "service", "sets": [Any](), "roles": [Any](), "songs": [row],
        ]
    }
    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!.id, "displayName": name, "ageConfirmed16": true] }

    /// Every word of a change but its tempo that is not what the group already holds, so a mark sent along under any name shows.
    private func more(_ body: [String: Any], than known: [String: Any]) -> String {
        body.keys.sorted().filter { key in
            let word = body[key] as! NSObject
            return !["tempo", "baseVersion"].contains(key) && !(known[key] as? NSObject ?? "" as NSString).isEqual(word)
        }
        .map { " with \($0)=\(body[$0]!)" }.joined()
    }

    func answer(_ request: String, token: String, _ body: [String: Any]) -> (status: Int, body: Any) {
        if refused.contains(token) { return (401, ["reason": "This sign-in has ended."]) }
        if let value = value(request, from: String(token.prefix(1)), body) { return (200, value) }
        // A change with no answer below still shows in the case's line, where it disagrees with the proof.
        if !request.hasPrefix("GET ") { sent.append("\(request)\(more(body, than: [:]))") }
        return (404, [String: Any]())
    }

    private func value(_ request: String, from person: String, _ body: [String: Any]) -> Any? {
        let church = "churches/\(Self.church)"
        let date = "\(church)/sundays/\(Self.date)"
        switch request {
        case "POST auth/test":
            signIns += 1
            let name = body["appleUserID"] as! String
            return ["user": user(name), "token": "\(name)\(signIns)"] as [String: Any]
        case "DELETE me/session": return [String: Any]()
        case "GET me": return user(person)
        case "GET churches": return [["id": Self.church, "name": "Church", "role": Self.people[person]!.role, "country": "NL"]]
        case "GET \(church)/members":
            return Self.people.map { ["userID": $1.id, "displayName": $0, "role": $1.role, "teamIDs": [Self.team]] as [String: Any] }
        case "GET \(church)/teams": return [["id": Self.team, "name": "Band", "archived": false, "memberIDs": Self.people.values.map(\.id)] as [String: Any]]
        case "GET \(church)/changes":
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": [song], "sundays": [day], "prefs": prefs[person].map { [$0] } ?? [],
                "starterPrefs": starterPrefs[person].map { [$0] } ?? [], "notes": [Any](),
                "readyMarks": ready.map { ["lineupSongID": Self.place, "userID": Self.people[$0]!.id, "ready": $1] as [String: Any] },
            ] as [String: Any]
        case "GET \(church)/sundays": return [day]
        case "POST \(church)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any]
        case "GET starter-songs", "GET blocks", "GET \(church)/invites", "GET \(church)/teams/\(Self.team)/posts", "GET \(church)/events",
            "GET \(church)/catalog-songs", "GET \(church)/away", "GET me/away":
            return [Any]()
        case "PUT \(church)/songs/\(Self.song)/prefs":
            prefs[person] = settings(body, of: Self.song, over: prefs[person])
            return prefs[person]
        case "PUT me/starter-prefs/\(TeamPhone.songs["H"]!)":
            starterPrefs[person] = settings(body, of: TeamPhone.songs["H"]!, over: starterPrefs[person])
            return starterPrefs[person]
        case "PUT \(date)/songs/\(Self.place)/ready", "DELETE \(date)/ready/\(Self.place)":
            ready[person] = request.hasPrefix("PUT")
            sent.append("\(person) \(ready[person]! ? "ready" : "not ready")\(more(body, than: [:]))")
            return [String: Any]()
        case "PUT \(date)/songs/\(Self.place)/tempo":
            tempo = body["tempo"] as! Int
            sent.append("tempo \(tempo)\(more(body, than: [:]))")
            return row
        case "PUT \(church)/songs/\(Self.song)":
            guard body["baseVersion"] as? Int == song["version"] as? Int else { return nil }
            sent.append("song \(body["tempo"]!)\(more(body, than: song))")
            song = song.merging(body) { $1 }
            song["version"] = (body["baseVersion"] as! Int) + 1
            return song
        case "PUT \(date)/songs":
            let entry = (body["songs"] as! [[String: Any]])[0]
            tempo = entry["tempo"] as? Int ?? song["tempo"] as! Int
            sent.append("setlist \(tempo)\(more(entry, than: row.merging(["setIndex": 0]) { $1 }))\(more(body.filter { $0.key != "songs" }, than: [:]))")
            return day
        case "PATCH \(date)":
            let words = more(body, than: day)
            if !words.isEmpty { sent.append("date\(words)") }
            return day
        case "POST \(date)/publish": return day
        default: return nil
        }
    }

    /// A mark or a list of chords that a save leaves out stays as it was saved; any other setting left out takes its default.
    private func settings(_ body: [String: Any], of song: String, over saved: [String: Any]?) -> [String: Any] {
        let kept = (saved ?? [:]).filter { ["progress", "chordMarks", "addedChords"].contains($0.key) }
        return ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "songID": song]
            .merging(kept) { $1 }.merging(body) { $1 }
    }
}

/// Carries each phone's requests to its case's server; nothing leaves the Mac.
final class TeamServerLink: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { body.append(buffer, count: n) }
            stream.close()
        }
        let url = request.url!
        let sent = body
        let name = "\(request.httpMethod!) \(url.path.dropFirst())"
        let token = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let (status, data) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let json = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                let answer = TeamServer.byHost[url.host()!]!.answer(name, token: token, json)
                return (answer.status, try! JSONSerialization.data(withJSONObject: answer.body))
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
