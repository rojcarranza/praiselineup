import Foundation

@testable import PraiseLineup

/// The server of one case: two churches and a band, each with one date, and the owner's licensed catalog. It offers a church the songs whose
/// licence runs while the catalog's switch is on for it, and sends a song the church's date plays, but that it is no longer offered, as
/// archived, as the backend does (docs/TECH-SPEC.md, section 6). What the real server does is in its own repository and is not checked here.
@MainActor
final class GroupsServer {
    struct Group {
        let letter: String, name: String, id: String, team: String, date: String
        var isChurch: Bool { letter != "V" }
    }
    static let groups = ["Grace", "Hope", "Vine"].enumerated().map { n, name in
        func id(_ kind: Int) -> String { "4A0DB1BB-1B66-40CF-BFFC-6\(n)\(kind)ED1A59F03" }
        return Group(letter: String(name.prefix(1)), name: name, id: id(1), team: id(2), date: id(3))
    }
    static let songs = ["A": "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A01", "B": "6B9E2F10-1C2D-4E3F-8A4B-5C6D7E8F9A02"]
    static func letter(of song: String) -> String? { songs.first { $0.value == song }?.key }
    static let me = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"
    /// Every case has a server of its own, found by the host its phone asks.
    static var byHost: [String: GroupsServer] = [:]

    /// The songs in the catalog, each with the end of its licence, nil while it runs until the owner ends it.
    var licences: [String: Date?] = [:]
    var switchedOn: Set<String> = []
    /// The songs each group's date plays.
    var dates: [String: [String]] = [:]
    var left: Set<String> = []

    func answer(_ request: String, _ body: [String: Any]) -> (status: Int, body: Any) {
        if let value = value(request, body) { return (200, value) }
        // A change with no answer above would end as a refusal the case never meant.
        precondition(request.hasPrefix("GET "), "the server has no answer to \(request)")
        return request == "GET admin/config" ? (404, [String: Any]()) : (200, [Any]())
    }

    private func value(_ request: String, _ body: [String: Any]) -> Any? {
        let user: [String: Any] = ["id": Self.me, "displayName": "Ruth", "ageConfirmed16": true]
        switch request {
        case "POST auth/test": return ["user": user, "token": "ruth"] as [String: Any]
        case "GET me", "PATCH me": return user
        case "GET churches": return Self.groups.filter { !left.contains($0.letter) }.map(church)
        case "GET app-status":
            let own = Self.groups.map { ["key": "licensed-catalog", "churchID": $0.id, "enabled": switchedOn.contains($0.letter)] as [String: Any] }
            return ["announcements": [Any](), "flags": [Any](), "groupFlags": own] as [String: Any]
        default: break
        }
        guard let g = Self.groups.first(where: { request.contains("churches/\($0.id)") }) else { return nil }
        let path = "churches/\(g.id)"
        switch request {
        case "GET \(path)": return church(g)
        case "POST \(path)/leave":
            left.insert(g.letter)
            return [String: Any]()
        case "GET \(path)/members":
            return [["userID": Self.me, "displayName": "Ruth", "role": "church_admin", "teamIDs": [g.team]] as [String: Any]]
        case "GET \(path)/teams": return [["id": g.team, "name": "Team", "archived": false, "memberIDs": [Self.me]] as [String: Any]]
        case "POST \(path)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": g.team] as [String: Any]
        case "GET \(path)/changes":
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": [Any](), "sundays": [date(g)], "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
            ] as [String: Any]
        case "GET \(path)/sundays": return [date(g)]
        case "GET \(path)/catalog-songs": return g.isChurch ? catalog(for: g) : nil
        case "PUT \(path)/sundays/\(g.date)/songs":
            dates[g.letter] = (body["songs"] as! [[String: Any]]).map { Self.letter(of: $0["songID"] as! String)! }
            return date(g)
        case "PATCH \(path)/sundays/\(g.date)": return date(g)
        default: return nil
        }
    }

    private func church(_ g: Group) -> [String: Any] {
        ["id": g.id, "name": g.name, "role": "church_admin", "country": "NL", "kind": g.isChurch ? "church" : "band"]
    }

    private func date(_ g: Group) -> [String: Any] {
        [
            "id": g.date, "teamID": g.team, "title": "Harvest", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z",
            "notes": "", "scriptNote": "", "roles": [Any](),
            "songs": (dates[g.letter] ?? []).enumerated().map { place, song in
                [
                    "id": "4A0DB1BB-1B66-40CF-BFFC-7\(song == "A" ? 1 : 2)0ED1A59F03", "songID": Self.songs[song]!, "position": place, "key": "G",
                    "tempo": 72, "timeSignature": "4/4", "notes": "", "links": [String](), "arrangement": [String](),
                ] as [String: Any]
            },
        ]
    }

    private func catalog(for g: Group) -> [[String: Any]] {
        licences.keys.sorted().compactMap { letter in
            let ends = licences[letter]!
            let offered = switchedOn.contains(g.letter) && ends.map { $0 > Date() } ?? true
            guard offered || dates[g.letter]?.contains(letter) == true else { return nil }
            var song: [String: Any] = [
                "id": Self.songs[letter]!, "title": "Anthem \(letter)", "artist": "Probe Writers", "writers": "A. Writer", "copyright": "© 2024 Probe Music",
                "publisher": "Probe Music Publishing", "chordpro": "{title: Anthem \(letter)}\n[G]Holy [D]is the [Em]Lord", "key": "G", "tempo": 72,
                "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false, "archived": !offered, "version": 1,
                "licensor": "PraiseCharts",
            ]
            if let ends { song["licensedUntil"] = ISO8601DateFormatter().string(from: ends) }
            return song
        }
    }
}

/// Carries each phone's requests to its case's server; nothing leaves the Mac.
final class GroupsServerLink: URLProtocol, @unchecked Sendable {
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
        let (status, data) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let json = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                let answer = GroupsServer.byHost[url.host()!]!.answer(name, json)
                return (answer.status, try! JSONSerialization.data(withJSONObject: answer.body))
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
