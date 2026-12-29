import Foundation

@testable import PraiseLineup

/// A band's server, holding one song and one published date that plays it. It answers as the backend does for what the two phones ask, and
/// keeps every word they send it. What the real server does with a request is in its own repository and is not checked here.
@MainActor
final class TeamServer {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    static let place = "913C3D93-A2A2-43B3-A868-71696569F56C"
    static let people = ["anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"]
    static var now = TeamServer()

    private var song: [String: Any] = [
        "id": TeamServer.song, "title": Hymn.title, "artist": Hymn.artist, "writers": "", "copyright": "Public domain", "publisher": "",
        "source": "public_domain", "chordpro": Hymn.chart, "key": "D", "tempo": 118, "timeSignature": "4/4", "stageNote": "", "feel": "",
        "countIn": true, "starter": false, "archived": false, "version": 1,
    ]
    /// What the phones sent, their charts among it, one entry a request.
    private(set) var heard: [String] = []

    var chart: String { song["chordpro"] as! String }

    private var day: [String: Any] {
        let row: [String: Any] = [
            "id": Self.place, "songID": Self.song, "position": 0, "key": song["key"]!, "tempo": song["tempo"]!, "timeSignature": "4/4", "notes": "",
            "links": [String](), "arrangement": [String](),
        ]
        return [
            "id": Self.date, "teamID": Self.team, "title": "", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z", "notes": "",
            "scriptNote": "", "roles": [Any](), "songs": [row],
        ]
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true] }

    /// The answer to one request of `person`'s phone: a status and a body; nil for a route this server does not have.
    func answer(_ request: String, from person: String, _ body: [String: Any]) -> (Int, Any)? {
        if !request.hasPrefix("GET ") { heard.append("\(request) \(body)") }
        let church = "churches/\(Self.church)"
        switch request {
        case "POST auth/test": return (200, ["user": user(body["appleUserID"] as! String), "token": body["appleUserID"]!])
        case "GET me": return (200, user(person))
        case "GET churches": return (200, [["id": Self.church, "name": "Church", "role": "church_admin", "country": "NL"]])
        case "GET \(church)/members":
            return (200, Self.people.map { ["userID": $1, "displayName": $0, "role": "church_admin", "teamIDs": [Self.team]] as [String: Any] })
        case "GET \(church)/teams":
            return (200, [["id": Self.team, "name": "Band", "archived": false, "memberIDs": Array(Self.people.values)] as [String: Any]])
        case "GET \(church)/sundays": return (200, [day])
        case "GET \(church)/changes":
            return (
                200,
                [
                    "serverTime": "2026-10-30T10:55:54Z", "songs": [song], "sundays": [day], "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
                ] as [String: Any]
            )
        case "POST \(church)/invites":
            return (200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any])
        case "GET starter-songs", "GET blocks", "GET \(church)/invites", "GET \(church)/teams/\(Self.team)/posts": return (200, [Any]())
        case "PUT \(church)/songs/\(Self.song)":
            // A save made on an older version is answered with the group's own, as the backend does.
            guard body["baseVersion"] as? Int == song["version"] as? Int else { return (409, ["server": song]) }
            song = song.merging(body) { $1 }
            song["version"] = (body["baseVersion"] as! Int) + 1
            return (200, song)
        default: return nil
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
        let (status, answer) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                let (status, answer) = TeamServer.now.answer(name, from: person, sent) ?? (404, [String: Any]())
                return (status, try! JSONSerialization.data(withJSONObject: answer))
            }
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer)
        client?.urlProtocolDidFinishLoading(self)
    }
}
