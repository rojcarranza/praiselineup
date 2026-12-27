import Foundation

@testable import PraiseLineup

/// One church's server, which keeps the new songs, dates and events a phone sends and counts how many it made. It answers as the backend does:
/// a first save whose key it has seen is answered with what that key made, and the leader's role is checked before the key is looked up, so a
/// repeat can be refused. What the real server does with a request is in its own repository and is not checked here.
@MainActor
final class OneServer {
    /// What becomes of the next save of the thing under test.
    enum Fate { case answered, lost, refused }

    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let leader = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"
    static var now = OneServer(minds: "songs", keys: true)

    let collection: String
    /// Whether it knows a first save's key: false is R1.broken.cfg's server.
    let keys: Bool
    var fate = Fate.answered
    /// Runs while the next save is on its way, before the server takes it.
    var onTheWay: (() -> Void)?
    private(set) var made = 0
    /// How many first saves came, the refused ones too.
    private(set) var firstSaves = 0
    private var rows: [String: [String: Any]] = [:]
    private var byKey: [String: String] = [:]

    init(minds collection: String, keys: Bool) { (self.collection, self.keys) = (collection, keys) }

    /// The answer to one request: its status and body, or nil for an answer that never reaches the phone.
    func answer(_ request: String, _ body: [String: Any]) -> (Int, Any)? {
        let church = "churches/\(Self.church)"
        let own = "\(church)/\(collection)"
        let user: [String: Any] = ["id": Self.leader, "displayName": "Anna", "ageConfirmed16": true]
        let parts = request.split(separator: " ").map(String.init)
        if parts[0] != "GET", parts[1] == own || parts[1].hasPrefix(own + "/") {
            onTheWay?()
            onTheWay = nil
            let fate = fate
            self.fate = .answered
            if parts[0] == "POST" { firstSaves += 1 }
            if fate == .refused { return (403, ["error": true, "reason": "Only a leader can do this."]) }
            let taken = take(parts[0], String(parts[1].dropFirst(own.count + 1)), body)
            return fate == .lost ? nil : taken
        }
        switch request {
        case "POST auth/test": return (200, ["user": user, "token": "token"])
        case "GET me": return (200, user)
        case "GET churches": return (200, [["id": Self.church, "name": "Church", "role": "church_admin", "country": "NL"]])
        case "GET \(church)/members":
            return (200, [["userID": Self.leader, "displayName": "Anna", "role": "church_admin", "teamIDs": [Self.team]] as [String: Any]])
        case "GET \(church)/teams": return (200, [["id": Self.team, "name": "Band", "archived": false, "memberIDs": [Self.leader]] as [String: Any]])
        case "GET \(church)/changes":
            var changes: [String: Any] = ["serverTime": "2026-10-30T10:55:54Z", "prefs": [Any](), "notes": [Any](), "readyMarks": [Any]()]
            for name in ["songs", "sundays", "events"] { changes[name] = name == collection ? Array(rows.values) : [] }
            return (200, changes)
        case "GET \(own)": return (200, Array(rows.values))
        case "POST \(church)/invites":
            return (200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any])
        default: return request.hasPrefix("GET ") ? (200, [Any]()) : (404, ["error": true, "reason": "Not found"])
        }
    }

    private func take(_ method: String, _ path: String, _ body: [String: Any]) -> (Int, Any) {
        if method == "POST" {
            let key = body["clientID"] as? String
            if keys, let key, let id = byKey[key], let row = rows[id] { return (200, row) }
            made += 1
            let id = UUID().uuidString
            if let key { byKey[key] = id }
            rows[id] = row(body, id: id, version: 1)
            return (200, rows[id]!)
        }
        guard let row = rows[path] else { return (404, ["error": true, "reason": "Not found"]) }
        if method == "DELETE" {
            rows[path] = nil
            return (204, [String: Any]())
        }
        rows[path] = self.row(body, id: path, version: (row["version"] as! Int) + 1)
        return (200, rows[path]!)
    }

    private func row(_ body: [String: Any], id: String, version: Int) -> [String: Any] {
        // What the server fills in where a body leaves it out, for a song, a date and an event together: each is read by its own fields.
        let blank: [String: Any] = [
            "artist": "", "writers": "", "publisher": "", "starter": false, "archived": false, "stageNote": "", "feel": "", "countIn": true,
            "teamID": Self.team, "title": "", "songs": [Any](), "roles": [Any](), "updatedAt": "2026-10-30T10:55:56Z",
        ]
        var row = blank.merging(body.filter { !($1 is NSNull) }) { $1 }
        row["clientID"] = nil
        row["id"] = id
        row["version"] = version
        return row
    }
}

/// Carries a phone's requests to `OneServer.now`; nothing leaves the Mac.
final class OneServerLink: URLProtocol {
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
        let answer = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                return OneServer.now.answer(name, sent).map { ($0, try! JSONSerialization.data(withJSONObject: $1)) }
            }
        }
        guard let (status, data) = answer else {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        client?.urlProtocol(
            self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
