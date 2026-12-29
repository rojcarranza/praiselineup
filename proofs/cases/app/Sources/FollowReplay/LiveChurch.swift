import Foundation

@testable import PraiseLineup

/// The pretend server of one church with two leaders and one published date. Its live route follows the backend's `putLive`, `getLive` and
/// `deleteLive` as its tech spec describes them: a turn is refused while another sign-in leads, and so is a tap that counts as made before
/// that one took the lead; an exit clears only its own position. It also does what issue #1505 plans for that route: a position keeps the
/// run that sent it, and an exit that names another run clears nothing. The real server is in its own repository and is not checked here.
@MainActor
final class LiveChurch {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    static let place = "913C3D93-A2A2-43B3-A868-71696569F56C"
    static let live = "churches/\(church)/sundays/\(date)/live"
    static let people = ["anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"]
    static var now = LiveChurch()

    struct Position {
        var by: String, songID: String, index: Int, page: Int
        var stamp: Double, taken: Double, run: String?
    }

    /// The seconds since the order began. A step that the spec orders moves it, so a tap's age and the time the server counts agree with the spec's.
    var clock = 0.0
    var position: Position?
    /// An exit on its way waits here until the order lets it reach the server.
    var heldEnds: [String: () -> Void] = [:]
    private let began = Date()

    typealias Answer = (status: Int, json: Any?)

    func answer(_ request: String, query: String?, from person: String, _ body: [String: Any]) -> Answer {
        let church = "churches/\(Self.church)"
        func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true] }
        switch request {
        case "PUT \(Self.live)": return put(body, by: person)
        case "GET \(Self.live)":
            guard let held = position else { return (404, nil) }
            let stamp = APIClient.iso(began.addingTimeInterval(held.stamp))
            return (200, ["songID": held.songID, "index": held.index, "page": held.page, "updatedAt": stamp, "mine": held.by == person] as [String: Any])
        case "DELETE \(Self.live)":
            let run = query.map { String($0.dropFirst("run=".count)) }
            if let held = position, held.by == person, run == nil || held.run == nil || held.run == run { position = nil }
            return (204, nil)
        case "POST auth/test": return (200, ["user": user(body["appleUserID"] as! String), "token": body["appleUserID"]!])
        case "GET me": return (200, user(person))
        case "GET churches": return (200, [["id": Self.church, "name": "Church", "role": "church_admin", "country": "NL"]])
        case "GET \(church)/members":
            return (200, Self.people.map { ["userID": $1, "displayName": $0, "role": "church_admin", "teamIDs": [Self.team]] as [String: Any] })
        case "GET \(church)/teams":
            return (200, [["id": Self.team, "name": "Band", "archived": false, "memberIDs": Array(Self.people.values)] as [String: Any]])
        case "GET \(church)/changes": return (200, changes)
        case "POST \(church)/invites":
            return (200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any])
        case "GET starter-songs", "GET blocks", "GET \(church)/invites", "GET \(church)/teams/\(Self.team)/posts": return (200, [Any]())
        default: return (404, nil)
        }
    }

    private func put(_ body: [String: Any], by person: String) -> Answer {
        let now = clock + 1
        let tapped = body["lead"] as! String == "tap" ? now - (body["tapAge"] as! Double) : nil
        if let held = position, held.by != person, tapped.map({ held.taken > $0 }) ?? true { return (412, nil) }
        let taken = tapped ?? (position?.by == person ? position!.taken : now)
        clock = now
        position = Position(
            by: person, songID: body["songID"] as! String, index: body["index"] as! Int, page: body["page"] as! Int, stamp: now, taken: taken,
            run: body["run"] as? String)
        return (204, nil)
    }

    private var changes: [String: Any] {
        let song: [String: Any] = [
            "id": Self.song, "title": "Holy", "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": "{title: Holy}\n[D]Holy", "key": "D", "tempo": 80, "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true,
            "starter": false, "archived": false, "version": 1,
        ]
        let row: [String: Any] = [
            "id": Self.place, "songID": Self.song, "position": 0, "key": "D", "tempo": 80, "timeSignature": "4/4", "notes": "", "links": [String](),
            "arrangement": [String](),
        ]
        let date: [String: Any] = [
            "id": Self.date, "teamID": Self.team, "title": "", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z", "notes": "",
            "scriptNote": "", "roles": [Any](), "songs": [row],
        ]
        return ["serverTime": "2026-10-30T10:55:54Z", "songs": [song], "sundays": [date], "prefs": [Any](), "notes": [Any](), "readyMarks": [Any]()]
    }
}

/// Carries the phones' requests to `LiveChurch.now`; nothing leaves the Mac.
final class LiveChurchLink: URLProtocol, @unchecked Sendable {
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
        let sent = body
        nonisolated(unsafe) let link = self
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let reply = {
                    let json = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                    link.reply(LiveChurch.now.answer(name, query: link.request.url!.query, from: person, json))
                }
                if name == "DELETE \(LiveChurch.live)" { LiveChurch.now.heldEnds[person] = reply } else { reply() }
            }
        }
    }

    private func reply(_ answer: LiveChurch.Answer) {
        let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer.json.map { try! JSONSerialization.data(withJSONObject: $0) } ?? Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
