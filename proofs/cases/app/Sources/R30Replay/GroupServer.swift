import Foundation

/// The server of one person's two groups, a church and a band, both of which they lead. It answers as the backend does for what the phone
/// asks. What the real server does with a request is in its own repository and is not checked here.
@MainActor
final class GroupServer {
    enum Group: String, CaseIterable { case church, band }

    static let ruth = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    static var now = GroupServer()

    static func id(_ group: Group) -> String {
        switch group {
        case .church: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
        case .band: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
        }
    }

    private(set) var memberOf = Set(Group.allCases)
    /// The sign-in the server takes; any other is answered 401.
    private var session = 1
    private var songs: [Group: [[String: Any]]] = [
        .church: [GroupServer.song("11111111-1111-4111-8111-111111111111", "Great Is Thy Faithfulness", "[D]Great is Thy [G]faithfulness")],
        .band: [GroupServer.song("22222222-2222-4222-8222-222222222222", "Down by the Riverside", "[G]Gonna lay down my [D]burden")],
    ]

    /// A leader took this person out of the group.
    func remove(from group: Group) { memberOf.remove(group) }
    /// The server ended the sign-in the phone holds.
    func endSessions() { session += 1 }

    private static func song(_ id: String, _ title: String, _ chart: String) -> [String: Any] {
        [
            "id": id, "title": title, "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": chart, "key": "D", "tempo": 72, "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false,
            "archived": false, "version": 1,
        ]
    }

    private func user() -> [String: Any] { ["id": Self.ruth, "displayName": "Ruth", "ageConfirmed16": true] }
    private func row(_ group: Group) -> [String: Any] {
        ["id": Self.id(group), "name": group == .church ? "New Life Church" : "The Wanderers", "role": "church_admin", "country": "NL", "kind": group.rawValue]
    }

    /// The answer to one request: a status and a body.
    func answer(_ request: String, token: String, _ body: [String: Any]) -> (Int, Any) {
        if request == "POST auth/test" { return (200, ["user": user(), "token": "\(session)"]) }
        guard token == "\(session)" else { return (401, [String: Any]()) }
        switch request {
        case "GET me": return (200, user())
        case "GET churches": return (200, Group.allCases.filter(memberOf.contains).map(row))
        case "POST invites/K7Q4MD/accept":
            memberOf.insert(.church)
            return (200, row(.church))
        case "GET starter-songs", "GET blocks", "GET me/away": return (200, [Any]())
        default: break
        }
        guard let group = Group.allCases.first(where: { request.contains("churches/\(Self.id($0))") }), memberOf.contains(group) else {
            return (404, [String: Any]())
        }
        let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130\(group == .church ? "E" : "F")"
        switch request.replacingOccurrences(of: "churches/\(Self.id(group))", with: "*") {
        case "GET *": return (200, row(group))
        case "POST */leave":
            memberOf.remove(group)
            return (204, [String: Any]())
        case "GET */members": return (200, [["userID": Self.ruth, "displayName": "Ruth", "role": "church_admin", "teamIDs": [team]] as [String: Any]])
        case "GET */teams": return (200, [["id": team, "name": "Band", "archived": false, "memberIDs": [Self.ruth]] as [String: Any]])
        case "GET */changes":
            let none = [Any]()
            return (
                200,
                ["serverTime": "2026-10-30T10:55:54Z", "songs": songs[group]!, "sundays": none, "prefs": none, "notes": none, "readyMarks": none]
                    as [String: Any]
            )
        case "POST */invites":
            return (200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": team] as [String: Any])
        case "POST */songs":
            // A new song of the group's, with an id the server gives.
            let made = Self.song(UUID().uuidString, "", "").merging(body) { $1 }
            songs[group]!.append(made)
            return (200, made)
        case "GET */invites", "GET */sundays", "GET */events", "GET */away", "GET */reports", "GET */catalog-songs", "GET */teams/\(team)/posts":
            return (200, [Any]())
        default: return (404, [String: Any]())
        }
    }
}

/// Carries the phone's requests to `GroupServer.now`; nothing leaves the Mac.
final class GroupServerLink: URLProtocol {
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
        let token = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let (status, answer) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                let (status, answer) = GroupServer.now.answer(name, token: token, sent)
                return (status, try! JSONSerialization.data(withJSONObject: answer))
            }
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer)
        client?.urlProtocolDidFinishLoading(self)
    }
}
