import Foundation

@testable import PraiseLineup

/// One church's server, holding one song, one published date that plays it, and each person's own settings. It answers as the backend does
/// for what the two phones ask, gives a person's settings to that person only, and keeps the name of every change to what the team shares.
/// What the real server does with a request is in its own repository and is not checked here.
@MainActor
final class TeamServer {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    static let place = "913C3D93-A2A2-43B3-A868-71696569F56C"
    static let people = [
        "L": (id: "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", role: "church_admin"), "M": (id: "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", role: "member"),
    ]
    static var now = TeamServer(key: "C", tempo: 80, chart: "")

    var song: [String: Any]
    /// The date's own key and tempo; nil plays the song's.
    var dateKey: String?, dateTempo: Int?
    var prefs: [String: [String: Any]] = [:]
    var live: LivePosition?
    var sent: [String] = []

    init(key: String, tempo: Int, chart: String) {
        song = [
            "id": Self.song, "title": "Holy", "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": chart, "key": key, "tempo": tempo, "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false,
            "archived": false, "version": 1,
        ]
    }

    private var row: [String: Any] {
        [
            "id": Self.place, "songID": Self.song, "position": 0, "key": dateKey ?? song["key"]!, "tempo": dateTempo ?? song["tempo"]!, "timeSignature": "4/4",
            "notes": "", "links": [String](), "arrangement": [String](),
        ]
    }

    private var day: [String: Any] {
        [
            "id": Self.date, "teamID": Self.team, "title": "", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z", "notes": "",
            "scriptNote": "", "roles": [Any](), "songs": [row],
        ]
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!.id, "displayName": name, "ageConfirmed16": true] }

    /// The answer to one request of `person`'s phone; nil for a route this server does not have.
    func answer(_ request: String, from person: String, _ body: [String: Any]) -> Any? {
        let church = "churches/\(Self.church)"
        let places = "\(church)/sundays/\(Self.date)/songs"
        switch request {
        case "POST auth/test": return ["user": user(body["appleUserID"] as! String), "token": body["appleUserID"]!]
        case "GET me": return user(person)
        case "GET churches": return [["id": Self.church, "name": "Church", "role": Self.people[person]!.role, "country": "NL"]]
        case "GET \(church)/members":
            return Self.people.map { ["userID": $1.id, "displayName": $0, "role": $1.role, "teamIDs": [Self.team]] as [String: Any] }
        case "GET \(church)/teams": return [["id": Self.team, "name": "Band", "archived": false, "memberIDs": Self.people.values.map(\.id)] as [String: Any]]
        case "GET \(church)/sundays": return [day]
        case "GET \(church)/changes":
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": [song], "sundays": [day], "prefs": prefs[person].map { [$0] } ?? [], "notes": [Any](),
                "readyMarks": [Any](),
            ]
        case "POST \(church)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any]
        case "GET starter-songs", "GET blocks", "GET \(church)/invites", "GET \(church)/teams/\(Self.team)/posts": return [Any]()
        case "PUT \(church)/songs/\(Self.song)/prefs":
            prefs[person] = ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true].merging(body) { $1 }
            prefs[person]!["songID"] = Self.song
            return prefs[person]
        case "PUT \(places)/\(Self.place)/key":
            sent.append("key")
            dateKey = body["key"] as? String
            return row
        case "PUT \(places)/\(Self.place)/tempo":
            sent.append("tempo")
            dateTempo = body["tempo"] as? Int
            return row
        case "PUT \(church)/songs/\(Self.song)":
            sent.append("song")
            guard body["baseVersion"] as? Int == song["version"] as? Int else { return nil }
            song = song.merging(body) { $1 }
            song["version"] = (body["baseVersion"] as! Int) + 1
            return song
        default:
            // A change with no answer above still shows in the case's line, where it disagrees with the proof.
            if !request.hasPrefix("GET ") { sent.append(request) }
            return nil
        }
    }
}

/// Carries a phone's requests to `TeamServer.now`; nothing leaves the Mac.
final class TeamServerLink: URLProtocol {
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
        let name = "\(request.httpMethod!) \(request.url!.path.dropFirst())"
        let person = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let answer = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                return TeamServer.now.answer(name, from: person, sent).map { try! JSONSerialization.data(withJSONObject: $0) }
            }
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: answer == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer ?? Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// The server's one live position, as stage mode's link reads and writes it.
struct TeamLiveLink: LiveLink {
    func send(_ position: LivePosition, lead: LiveLead, run: LiveRun) async throws {
        await MainActor.run {
            TeamServer.now.sent.append("live")
            TeamServer.now.live = position
        }
    }
    func read() async throws -> LivePosition? { await MainActor.run { TeamServer.now.live } }
}
