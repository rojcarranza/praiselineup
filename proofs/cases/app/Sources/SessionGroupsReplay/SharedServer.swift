import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// The server of three churches and the two people who take turns on one phone. Every text it answers ends in the name of the person whose
/// sign-in asked ("Holy read-by-anna"), so anything the phone keeps or shows says whose read it came from. It answers as the backend does for
/// what one phone asks: a sign-in it has ended gets a 401. What the real server does is in its own repository and is not checked here.
@MainActor
final class SharedServer {
    struct Group { var id: String, name: String, song: String, date: String, post: String, team: String, place: String, drawing: String }
    static let groups = ["Grace", "Hope", "Zion", "Choir"].enumerated().map { n, name in
        func id(_ kind: Int) -> String { "4A0DB1BB-1B66-40CF-BFFC-6\(n)\(kind)ED1A59F03" }
        return Group(id: id(1), name: name, song: id(2), date: id(3), post: id(4), team: id(5), place: id(6), drawing: id(7))
    }
    static let people = ["anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"]
    /// How every id of a group and of what it holds starts, and no other id.
    static func ids(of name: String) -> String { String(groups.first { $0.name == name }!.id.dropLast(10)) }
    /// Each person's own capo on every song; Ben has set none.
    static let capo = ["anna": 3]
    /// A song the app carries itself, whose settings are the person's in every group.
    static let starter = SampleGroup.bundled[0].id
    static var now = SharedServer()

    /// Both are in Grace; Zion is Anna's and Hope is Ben's. Anna can join Choir.
    var members = ["anna": ["Grace", "Zion"], "ben": ["Grace", "Hope"]]
    /// Whether each account lists the Songbook.
    private(set) var songbook = ["anna": false, "ben": false]
    /// Takes no change of an account, as when the phone has no connection.
    var takesNoAccountChange = false
    private var alive: [String: String] = [:]
    private var signIns = 0

    /// Which of the coming requests to hold, counted down to 1; 0 holds none.
    private var holdIn = 0
    private(set) var held: Late?
    /// Refuses the held request, as when the server ended the sign-in that sent it.
    private var refusesHeld = false

    struct Late {
        var request: String, token: String, body: [String: Any]
        /// The answer the server gave before anything else happened; nil answers only when it is let go.
        var answer: Answer?
        var deliver: @MainActor (Answer) -> Void
    }
    typealias Answer = (status: Int, body: Any)

    func hold(_ number: Int, refused: Bool) {
        holdIn = number
        refusesHeld = refused
    }
    func stopHolding() { holdIn = 0 }

    /// The held answer reaches the phone.
    func letGo() {
        let late = held!
        held = nil
        late.deliver(late.answer ?? answer(late.request, token: late.token, late.body))
    }

    func hear(_ request: String, token: String, _ body: [String: Any], early: Bool, deliver: @escaping @MainActor (Answer) -> Void) {
        if holdIn > 0 {
            holdIn -= 1
            if holdIn == 0 {
                let refused: Answer = (401, ["error": true, "reason": "Unauthorized"])
                held = Late(
                    request: request, token: token, body: body, answer: refusesHeld ? refused : early ? answer(request, token: token, body) : nil,
                    deliver: deliver)
                return
            }
        }
        deliver(answer(request, token: token, body))
    }

    private func answer(_ request: String, token: String, _ body: [String: Any]) -> Answer {
        if request == "POST auth/test" {
            let name = body["appleUserID"] as! String
            signIns += 1
            alive["\(name)-\(signIns)"] = name
            return (200, ["user": user(name), "token": "\(name)-\(signIns)"])
        }
        guard let person = alive[token] else { return (401, ["error": true, "reason": "Unauthorized"]) }
        if request == "DELETE me/session" {
            alive[token] = nil
            return (204, [String: Any]())
        }
        if request == "PATCH me", takesNoAccountChange { return (503, ["error": true, "reason": "Service Unavailable"]) }
        if request == "PATCH me", let on = body["showStarterSongs"] as? Bool { songbook[person] = on }
        if let value = value(request, for: person, body) { return (200, value) }
        // A change with no answer above would end as a refusal the order never meant.
        precondition(request.hasPrefix("GET ") || request.hasSuffix("/prefs"), "the server has no answer to \(request)")
        return request.hasPrefix("GET ") ? (200, [Any]()) : (404, [String: Any]())
    }

    private func user(_ name: String) -> [String: Any] {
        ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true, "showStarterSongs": songbook[name]!]
    }

    private func value(_ request: String, for person: String, _ body: [String: Any]) -> Any? {
        let mark = "read-by-\(person)"
        func church(_ g: Group) -> [String: Any] { ["id": g.id, "name": "\(g.name) \(mark)", "role": "church_admin", "country": "NL", "kind": "church"] }
        switch request {
        case "GET me", "PATCH me": return user(person)
        case "PUT me/away": return body["dates"]
        case "GET churches": return Self.groups.filter { members[person]!.contains($0.name) }.map(church)
        case "POST invites/CHOIR234/accept":
            members[person]!.append("Choir")
            return church(Self.groups[3])
        default: break
        }
        guard let g = Self.groups.first(where: { request.contains("churches/\($0.id)") }), members[person]!.contains(g.name) else { return nil }
        let path = "churches/\(g.id)"
        func song(_ title: String) -> [String: Any] {
            [
                "id": g.song, "title": "\(title) \(mark)", "artist": "", "writers": "", "copyright": "Public domain", "publisher": "",
                "source": "public_domain", "chordpro": "{start_of_verse: Verse 1}\n[D]Holy \(mark)\n{end_of_verse}", "key": "D", "tempo": 80,
                "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false, "archived": false, "version": 1,
            ]
        }
        let date: [String: Any] = [
            "id": g.date, "teamID": g.team, "title": "Harvest \(mark)", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z",
            "notes": "", "scriptNote": mark, "place": "Hall \(mark)", "roles": [["userID": Self.people[person]!, "roleName": "Keys \(mark)"]],
            "songs": [
                [
                    "id": g.place, "songID": g.song, "position": 0, "key": "D", "tempo": 80, "timeSignature": "4/4", "notes": mark, "links": [String](),
                    "arrangement": [String](),
                ] as [String: Any]
            ],
        ]
        let event: [String: Any] = ["id": g.post, "title": "Picnic \(mark)", "startsAt": "2036-11-09T12:00:00Z", "place": "Park", "note": ""]
        let post: [String: Any] = [
            "id": g.post, "teamID": g.team, "kind": "prayer", "authorID": Self.people[person]!, "authorName": person, "body": "Pray for us \(mark)",
            "pinned": false, "createdAt": "2026-11-04T09:00:00Z",
        ]
        switch request {
        case "GET \(path)": return church(g)
        case "GET \(path)/members":
            return Self.people.filter { members[$0.key]!.contains(g.name) }.map {
                ["userID": $1, "displayName": $0, "role": "church_admin", "teamIDs": [g.team], "part": "Keys \(mark)"] as [String: Any]
            }
        case "GET \(path)/teams":
            return [["id": g.team, "name": "Band \(mark)", "archived": false, "memberIDs": Array(Self.people.values)] as [String: Any]]
        case "POST \(path)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": g.team] as [String: Any]
        case "GET \(path)/changes":
            func own(_ song: String) -> [[String: Any]] {
                guard let capo = Self.capo[person] else { return [] }
                return [["songID": song, "capo": capo, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true]]
            }
            let note: [String: Any] = [
                "id": g.place, "songID": g.song, "authorID": Self.people[person]!, "sectionIndex": 0, "lineIndex": 0, "body": "Softly \(mark)",
                "shared": false,
            ]
            // Anna has drawn on the song too; Ben has not.
            var drawing = note
            drawing["id"] = g.drawing
            let strokes = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data("strokes".utf8))
            drawing["body"] = InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [strokes]).noteBody!
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": [song("Holy")], "sundays": [date], "events": [event], "prefs": own(g.song),
                "notes": person == "anna" ? [note, drawing] : [note], "readyMarks": [Any](),
                "starterPrefs": own(Self.starter),
            ]
        case "GET \(path)/sundays": return [date]
        case "GET \(path)/events": return [event]
        case "GET \(path)/teams/\(g.team)/posts": return [post]
        case "POST \(path)/teams/\(g.team)/posts": return post
        case "PUT \(path)/songs/\(g.song)": return song("Holy again")
        case "POST \(path)/leave":
            members[person]!.removeAll { $0 == g.name }
            return [String: Any]()
        default: return nil
        }
    }
}

/// Carries the phone's requests to `SharedServer.now`; nothing leaves the Mac.
final class SharedServerLink: URLProtocol, @unchecked Sendable {
    /// Whether the server answers a held request at once, and the phone hears it late, or answers only when it is let go.
    @MainActor static var answersEarly = true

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
        // Held past this call: URLSession lets a protocol answer later, from any thread.
        nonisolated(unsafe) let link = self
        let sent = body
        DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                SharedServer.now.hear(name, token: token, sent, early: Self.answersEarly) { link.pass(on: $0) }
            }
        }
    }

    private func pass(on answer: SharedServer.Answer) {
        let data = try! JSONSerialization.data(withJSONObject: answer.body)
        let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
