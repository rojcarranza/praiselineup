import Domain
import Foundation

@testable import PraiseLineup

/// The server of a choir and a band, whose dates each have the group's one song. It answers as the backend does for what one phone asks: a save
/// made on an older version of a song is a conflict (409) that carries the version it holds. What the real server does is in its own repository and
/// is not checked here.
@MainActor
final class StageServer {
    struct Group { var name: String, id: String, team: String, song: String, version = 1, words = "Holy", dates: [String] = [] }

    static var now = StageServer()
    static let anna = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"

    private(set) var groups: [Group] = []
    var offline = false
    /// The connection goes once this request is answered.
    var goesAfter: String?

    init() {
        for (n, name) in ["choir", "band"].enumerated() {
            func id(_ kind: Int) -> String { "6E2B4C10-93A7-4D5F-8C21-7\(n)\(kind)5D0E4F1A9" }
            groups.append(Group(name: name, id: id(1), team: id(2), song: id(3)))
            plan(in: n)
        }
    }

    func index(_ name: String) -> Int { groups.firstIndex { $0.name == name }! }

    func plan(in g: Int) { groups[g].dates.append("B5D7A9C1-04E6-4F28-9A3B-\(g)0000000000\(groups[g].dates.count)") }
    func edit(in g: Int) {
        groups[g].version += 1
        groups[g].words += "+"
    }

    /// Nil when the phone never hears an answer.
    func answer(_ request: String, _ body: [String: Any]) -> (status: Int, body: Any)? {
        if offline { return nil }
        let user: [String: Any] = ["id": Self.anna, "displayName": "anna", "ageConfirmed16": true]
        switch request {
        case "POST auth/test": return (200, ["user": user, "token": "anna"])
        case "GET me": return (200, user)
        case "GET churches": return (200, groups.map(church))
        default: break
        }
        guard let g = groups.firstIndex(where: { request.contains("churches/\($0.id)") }) else {
            precondition(request.hasPrefix("GET "), "the server has no answer to \(request)")
            return (200, [Any]())
        }
        let group = groups[g]
        let name = request.replacingOccurrences(of: "churches/\(group.id)", with: "")
        defer { if goesAfter == "\(group.name) \(name.dropFirst(5))" { (offline, goesAfter) = (true, nil) } }
        switch name {
        case "GET ": return (200, church(group))
        case "GET /members": return (200, [["userID": Self.anna, "displayName": "anna", "role": "church_admin", "teamIDs": [group.team]] as [String: Any]])
        case "GET /teams": return (200, [["id": group.team, "name": "Team", "archived": false, "memberIDs": [Self.anna]] as [String: Any]])
        case "GET /changes":
            return (
                200,
                [
                    "serverTime": "2026-10-30T10:55:54Z", "songs": [song(group)], "sundays": group.dates.map { date($0, group) }, "events": [Any](),
                    "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
                ] as [String: Any]
            )
        case "GET /sundays": return (200, group.dates.map { date($0, group) })
        case "GET /songs": return (200, [song(group)])
        case "POST /invites":
            return (
                200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": group.team] as [String: Any]
            )
        case "PUT /songs/\(group.song)":
            guard body["baseVersion"] as? Int == group.version else { return (409, ["server": song(group)]) }
            groups[g].version += 1
            groups[g].words = body["title"] as! String
            return (200, song(groups[g]))
        default:
            precondition(name.hasPrefix("GET "), "the server has no answer to \(name)")
            return (200, [Any]())
        }
    }

    private func church(_ g: Group) -> [String: Any] { ["id": g.id, "name": g.name, "role": "church_admin", "country": "NL", "kind": "church"] }
    private func song(_ g: Group) -> [String: Any] {
        [
            "id": g.song, "title": g.words, "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": "{start_of_verse: Verse 1}\n[D]Holy, holy\n{end_of_verse}", "key": "D", "tempo": 80, "timeSignature": "4/4", "stageNote": "",
            "feel": "", "countIn": true, "starter": false, "archived": false, "version": g.version,
        ]
    }
    private func date(_ id: String, _ g: Group) -> [String: Any] {
        [
            "id": id, "teamID": g.team, "title": "", "serviceAt": "2036-11-0\(g.dates.firstIndex(of: id)! + 1)T09:00:00Z",
            "publishedAt": "2026-10-30T10:56:00Z", "firstPublishedAt": "2026-10-30T10:56:00Z", "notes": "", "scriptNote": "", "place": "",
            "roles": [Any](),
            "songs": [
                [
                    "id": id, "songID": g.song, "position": 0, "key": "D", "tempo": 80, "timeSignature": "4/4", "notes": "", "links": [String](),
                    "arrangement": [String](),
                ] as [String: Any]
            ],
        ]
    }
}

/// Carries the phone's requests to `StageServer.now`; nothing leaves the Mac.
final class StageServerLink: URLProtocol {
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
        let sent = body
        let (status, data): (Int, Data?) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                guard let answer = StageServer.now.answer(name, sent) else { return (0, nil) }
                return (answer.status, try! JSONSerialization.data(withJSONObject: answer.body))
            }
        }
        guard let data else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
