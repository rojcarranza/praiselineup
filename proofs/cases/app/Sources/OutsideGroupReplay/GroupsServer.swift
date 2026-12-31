import Foundation

@testable import PraiseLineup

/// The server of two churches Anna is in and leads. Every text of a group ends in the group's mark ("Holy in-grace"), so anything shown anywhere
/// says whose it is. It answers as the backend does for what one phone asks: a person outside a group gets a 403 for it and a list without it, and
/// a sign-in it has ended gets a 401. What the real server does is in its own repository and is not checked here.
@MainActor
final class GroupsServer {
    struct Group { var name: String, id: String, song: String, date: String, post: String, team: String, place: String, tom: String }
    static let groups = ["grace", "hope"].enumerated().map { n, name in
        func id(_ kind: Int) -> String { "4A0DB1BB-1B66-40CF-BFFC-6\(n)\(kind)ED1A59F03" }
        return Group(name: name, id: id(1), song: id(2), date: id(3), post: id(4), team: id(5), place: id(6), tom: id(7))
    }
    static let anna = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", ben = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    static var now = GroupsServer()

    private(set) var members: Set<String> = ["grace", "hope"]
    /// The groups Anna is outside of as far as her phone has been told: a list without them reached it, or it left them itself.
    private(set) var toldOutside: Set<String> = []
    private var alive = true
    /// Ben, who is in no group, signs in from here on.
    var letsBenIn = false
    /// The phone has no connection.
    var isOffline = false

    /// Anna's own away dates, as her phone last sent them.
    private var away: Any = [Any]()
    func keepAway(_ body: Data) { if let sent = try? JSONSerialization.jsonObject(with: body) as? [String: Any] { away = sent["dates"] ?? [Any]() } }

    /// The server as it is at this moment, for a phone whose app is stopped there.
    func copy() -> GroupsServer {
        let copy = GroupsServer()
        (copy.members, copy.toldOutside, copy.alive, copy.away) = (members, toldOutside, alive, away)
        return copy
    }

    func remove(from group: String) { members.remove(group) }
    func endSignIn() { alive = false }

    enum Hold: String {
        /// The server answers at once and the phone hears it late.
        case late
        /// The server answers only when the request is let go.
        case stall
    }
    private var holdIn = 0, how = Hold.late
    private var held: (() -> Void)?
    var isHolding: Bool { held != nil }
    /// Holds the request that many from now.
    func hold(_ number: Int, _ how: Hold) { (holdIn, self.how) = (number, how) }
    /// Whether the held request was ever sent.
    func stopHolding() -> Bool {
        defer { holdIn = 0 }
        return holdIn == 0
    }
    func letGo() {
        let go = held
        held = nil
        go?()
    }

    typealias Answer = (status: Int, body: Any)

    func hear(_ request: String, deliver: @escaping @MainActor (Answer) -> Void) {
        let hears = { (answer: Answer, listed: Set<String>) in
            if request == "GET churches", answer.status == 200 { self.toldOutside.formUnion(["grace", "hope"].filter { !listed.contains($0) }) }
            deliver(answer)
        }
        if holdIn > 0 {
            holdIn -= 1
            if holdIn == 0 {
                let early = how == .late ? (answer(request), members) : nil
                held = {
                    let (answer, listed) = early ?? (self.answer(request), self.members)
                    hears(answer, listed)
                }
                return
            }
        }
        hears(answer(request), members)
    }

    private func answer(_ request: String) -> Answer {
        if request == "POST auth/test" {
            guard letsBenIn else { return (200, ["user": Self.user, "token": "anna-1"]) }
            (members, alive) = ([], true)
            return (200, ["user": user, "token": "ben-1"])
        }
        guard alive else { return (401, ["error": true, "reason": "Unauthorized"]) }
        switch request {
        case "DELETE me/session":
            alive = false
            return (204, [String: Any]())
        case "GET me", "PATCH me": return (200, user)
        case "GET me/away" where !letsBenIn, "PUT me/away" where !letsBenIn: return (200, away)
        case "GET churches": return (200, Self.groups.filter { members.contains($0.name) }.map(church))
        default: break
        }
        guard let g = Self.groups.first(where: { request.contains("churches/\($0.id)") }) else { return (200, [Any]()) }
        guard members.contains(g.name) else { return (403, ["error": true, "reason": "You are not in this group."]) }
        if request == "POST churches/\(g.id)/leave" {
            members.remove(g.name)
            toldOutside.insert(g.name)
            return (200, [String: Any]())
        }
        return (200, rows(request, of: g))
    }

    private var user: [String: Any] { letsBenIn ? ["id": Self.ben, "displayName": "Ben", "ageConfirmed16": true] : Self.user }
    private static let user: [String: Any] = ["id": anna, "displayName": "Anna", "ageConfirmed16": true]
    private func church(_ g: Group) -> [String: Any] {
        ["id": g.id, "name": "Church in-\(g.name)", "role": "church_admin", "country": "NL", "kind": "church"]
    }

    private func rows(_ request: String, of g: Group) -> Any {
        let mark = "in-\(g.name)"
        let path = "churches/\(g.id)"
        let song: [String: Any] = [
            "id": g.song, "title": "Holy \(mark)", "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": "{start_of_verse: Verse 1}\n[D]Holy \(mark)\n{end_of_verse}", "key": "D", "tempo": 80, "timeSignature": "4/4", "stageNote": "",
            "feel": "", "countIn": true, "starter": false, "archived": false, "version": 1,
        ]
        let date: [String: Any] = [
            "id": g.date, "teamID": g.team, "title": "Harvest \(mark)", "serviceAt": g.name == "grace" ? "2036-11-08T09:00:00Z" : "2036-11-15T09:00:00Z",
            "publishedAt": "2026-10-30T10:56:00Z", "notes": "", "scriptNote": mark, "place": "Hall \(mark)",
            "roles": [["userID": Self.anna, "roleName": "Keys \(mark)"]],
            "songs": [
                [
                    "id": g.place, "songID": g.song, "position": 0, "key": "D", "tempo": 80, "timeSignature": "4/4", "notes": mark, "links": [String](),
                    "arrangement": [String](),
                ] as [String: Any]
            ],
        ]
        let event: [String: Any] = ["id": g.post, "title": "Picnic \(mark)", "startsAt": "2036-11-09T12:00:00Z", "place": "Park", "note": ""]
        let post: [String: Any] = [
            "id": g.post, "teamID": g.team, "kind": "prayer", "authorID": Self.anna, "authorName": "Anna", "body": "Pray for us \(mark)", "pinned": false,
            "createdAt": "2026-11-04T09:00:00Z",
        ]
        switch request {
        case "GET \(path)": return church(g)
        case "GET \(path)/members":
            return [
                ["userID": Self.anna, "displayName": "Anna", "role": "church_admin", "teamIDs": [g.team], "part": "Keys \(mark)"] as [String: Any],
                ["userID": g.tom, "displayName": "Tom \(mark)", "role": "member", "teamIDs": [g.team], "photoVersion": 1] as [String: Any],
            ]
        case "GET \(path)/members/\(g.tom)/photo": return Data("a picture of Tom \(mark)".utf8)
        case "GET \(path)/teams": return [["id": g.team, "name": "Band \(mark)", "archived": false, "memberIDs": [Self.anna]] as [String: Any]]
        case "POST \(path)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": g.team] as [String: Any]
        case "GET \(path)/changes":
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": [song], "sundays": [date], "events": [event], "prefs": [Any](), "notes": [Any](),
                "readyMarks": [Any](), "starterPrefs": [Any](),
            ] as [String: Any]
        case "GET \(path)/sundays": return [date]
        case "GET \(path)/events": return [event]
        case "GET \(path)/teams/\(g.team)/posts": return [post]
        default:
            precondition(request.hasPrefix("GET "), "the server has no answer to \(request)")
            return [Any]()
        }
    }
}

/// Carries the phone's requests to `GroupsServer.now`; nothing leaves the Mac.
final class GroupsServerLink: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let name = "\(request.httpMethod!) \(request.url!.path.dropFirst())"
        let away = name == "PUT me/away" ? request.httpBodyStream.map(Self.read) : nil
        // Held past this call: URLSession lets a protocol answer later, from any thread.
        nonisolated(unsafe) let link = self
        DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                if GroupsServer.now.isOffline {
                    link.client?.urlProtocol(link, didFailWithError: URLError(.notConnectedToInternet))
                } else {
                    if let away { GroupsServer.now.keepAway(away) }
                    GroupsServer.now.hear(name) { link.pass(on: $0) }
                }
            }
        }
    }

    private static func read(_ body: InputStream) -> Data {
        body.open()
        defer { body.close() }
        var all = Data()
        var part = [UInt8](repeating: 0, count: 4096)
        while case let count = body.read(&part, maxLength: part.count), count > 0 { all.append(contentsOf: part[..<count]) }
        return all
    }

    private func pass(on answer: GroupsServer.Answer) {
        let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer.body as? Data ?? (try! JSONSerialization.data(withJSONObject: answer.body)))
        client?.urlProtocolDidFinishLoading(self)
    }
}
