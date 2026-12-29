import Domain
import Foundation

@testable import PraiseLineup

/// The server of two churches, Grace and Hope, with the dates, events and posts of each. It answers as the backend does for what one phone
/// asks: a save a member may not make is refused (403), a first save sent again is answered with the row it made, `/changes` sends the rows
/// changed after `since`, and a date never published reaches only leaders. What the real server does is in its own repository and is not
/// checked here.
@MainActor
final class GroupServer {
    enum Kind: String { case date, event, post }

    struct Row {
        var kind: Kind, id: String, words: String, hour: Int
        /// The member who plays keys on the date.
        var part: String?
        /// How many songs the date's setlist has.
        var songs = 0
        var author = "ben", draft = false, gone = false, changed = 0
        /// The key its first save came with.
        var key: String?
    }
    struct Group {
        var id: String, team: String, name: String, role = "church_admin"
        var members = ["anna", "ben"], membersChanged = 0
        var rows: [Row] = []
    }

    static let people = [
        "anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", "cas": "0F4C9A1E-5E0B-4B53-9E53-8B0E3B7A9D21",
    ]
    static var now = GroupServer()

    private(set) var groups: [Group] = []
    /// Counts every change. `/changes` is asked for what changed after the last count read, so a change read past is not sent again.
    private(set) var changes = 1
    private var rowsMade = 0

    /// The count at the phone's last read of a group's kind of row, by "<group> <kind>". It counts once the round that read it ends well.
    private(set) var read: [String: Int] = [:]
    private var reading: [String: Int] = [:]

    var offline = false
    var losesNextSave = false
    /// What happens while the phone's next request of a kind ("saving" or "reading") is on its way: the server has answered, the phone has not
    /// heard it yet.
    var meanwhile: [String: @MainActor () -> Void] = [:]

    init() {
        for (n, name) in ["Grace", "Hope"].enumerated() {
            groups.append(Group(id: "E880D9ED-9385-4F35-9923-A58B20F4C55\(n)", team: "43E725AC-5216-4FA2-8EBD-2C5382BEFE7\(n)", name: name))
            for kind in [Kind.date, .event, .post] { add(kind, "First", in: n) }
        }
    }

    // MARK: What a teammate does on their own phone

    func they(_ verb: String, _ kind: Kind?, in g: Int) {
        guard ["add", "draft", "join", "leave", "promote", "demote"].contains(verb) || held(kind ?? .date, in: g).isEmpty == false else { return }
        switch verb {
        case "add": add(kind!, "Theirs", in: g)
        case "draft": add(.date, "Draft", in: g, draft: true)
        case "publish": change(last(.date, in: g), in: g) { $0.draft = false }
        case "edit":
            change(last(kind!, in: g), in: g) {
                $0.words += "+"
                $0.hour += 1
            }
        case "assign": change(last(.date, in: g), in: g) { $0.part = groups[g].members.last }
        case "fill": change(last(.date, in: g), in: g) { $0.songs += 1 }
        case "remove": change(last(kind!, in: g), in: g) { $0.gone = true }
        case "join":
            groups[g].members.append("cas")
            changes += 1
            groups[g].membersChanged = changes
        case "leave":
            // The server frees the parts they had on coming dates, and sends those dates again.
            guard groups[g].members.count > 2 else { return }
            let who = groups[g].members.removeLast()
            for i in groups[g].rows.indices where groups[g].rows[i].part == who { change(i, in: g) { $0.part = nil } }
            changes += 1
            groups[g].membersChanged = changes
        case "promote", "demote":
            // The server keeps the role apart from the dates, so no date is sent again for it.
            groups[g].role = verb == "promote" ? "leader" : "member"
            changes += 1
            groups[g].membersChanged = changes
        default: fatalError("no change is named \(verb)")
        }
    }

    private func last(_ kind: Kind, in g: Int) -> Int { groups[g].rows.lastIndex { $0.kind == kind && !$0.gone }! }

    @discardableResult
    private func add(_ kind: Kind, _ words: String, in g: Int, hour: Int = 9, author: String = "ben", draft: Bool = false, key: String? = nil) -> Int {
        rowsMade += 1
        let id = "14F4D73A-BD66-42E5-A0E4-0F10380D4F\(String(format: "%02X", rowsMade))"
        changes += 1
        groups[g].rows.append(Row(kind: kind, id: id, words: words, hour: hour, author: author, draft: draft, changed: changes, key: key))
        return groups[g].rows.count - 1
    }

    private func change(_ i: Int, in g: Int, _ edit: (inout Row) -> Void) {
        changes += 1
        var row = groups[g].rows[i]
        edit(&row)
        row.changed = changes
        groups[g].rows[i] = row
    }

    // MARK: What the phone's person may see

    func held(_ kind: Kind, in g: Int) -> [Row] { groups[g].rows.filter { $0.kind == kind && !$0.gone && (!$0.draft || leads(g)) } }
    private func leads(_ g: Int) -> Bool { groups[g].role != "member" }

    /// Whether the phone read the group's rows of a kind since the last of them changed; for dates and events, its members and this person's role
    /// too, which decide what of a date the phone gets and shows.
    func isRead(_ kind: Kind, in g: Int) -> Bool {
        let last = groups[g].rows.filter { $0.kind == kind }.map(\.changed).max()!
        let rows = read["\(g) \(kind)", default: 0]
        let members = read["\(g) members", default: 0]
        return rows >= last && (kind == .post || rows >= groups[g].membersChanged && members >= groups[g].membersChanged)
    }
    func roundEnded(well: Bool) {
        if well { read.merge(reading) { $1 } }
        reading = [:]
    }

    // MARK: Answers

    enum Answer {
        case body(Any)
        case refused(Int)
        case lost
    }

    static let start = Date(timeIntervalSince1970: 1_793_357_754)
    static func songID(_ g: Int) -> String { "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F0\(g)" }
    /// The one song of each group, which its setlists play.
    private static func hymn(_ g: Int) -> [String: Any] {
        [
            "id": songID(g), "title": "Holy, Holy, Holy", "artist": "", "writers": "Reginald Heber", "copyright": "Public domain", "publisher": "",
            "chordpro": "{title: Holy, Holy, Holy}\n[D]Holy, [A]holy, [D]holy", "key": "D", "tempo": 92, "timeSignature": "4/4", "stageNote": "", "feel": "",
            "countIn": true, "starter": false, "archived": false, "version": 1,
        ]
    }
    static func time(_ hour: Int) -> String { "2036-11-08T\(String(format: "%02d", hour)):00:00Z" }

    /// `open` is the group open on the phone, whose events it takes from `/changes`; the other's it takes from their list.
    func answer(_ request: String, since: Date?, open: String?, _ body: [String: Any]) -> Answer {
        if offline { return .lost }
        switch request {
        case "POST auth/test": return .body(["user": user, "token": "anna"])
        case "GET me": return .body(user)
        case "GET churches": return .body(groups.map(church))
        default: break
        }
        guard let g = groups.firstIndex(where: { request.contains("churches/\($0.id)") }) else {
            precondition(request.hasPrefix("GET "), "the server has no answer to \(request)")
            return .body([Any]())
        }
        let name = request.replacingOccurrences(of: "churches/\(groups[g].id)", with: "").replacingOccurrences(of: "teams/\(groups[g].team)/", with: "")
        if request.hasPrefix("GET ") {
            let answer = list(name, g, since: since, open: open == groups[g].id)
            if open == groups[g].id, name == "GET /changes" || name == "GET /posts" { meanwhile.removeValue(forKey: "reading \(name.dropFirst(5))")?() }
            return answer
        }
        let answer = save(name, g, body)
        // A read counts only when it was asked for after the phone's own last change was answered.
        let kind: Kind = name.contains("/posts") ? .post : name.contains("/events") ? .event : .date
        (read["\(g) \(kind)"], reading["\(g) \(kind)"]) = (0, 0)
        if name.contains("/sundays") || name.contains("/events") || name.contains("/posts") {
            meanwhile.removeValue(forKey: "saving")?()
            if losesNextSave {
                losesNextSave = false
                return .lost
            }
        }
        return answer
    }

    private var user: [String: Any] { ["id": Self.people["anna"]!, "displayName": "anna", "ageConfirmed16": true] }
    private func church(_ g: Group) -> [String: Any] { ["id": g.id, "name": g.name, "role": g.role, "country": "NL", "kind": "church"] }

    private func list(_ name: String, _ g: Int, since: Date?, open: Bool) -> Answer {
        let group = groups[g]
        func rows(_ kind: Kind) -> [[String: Any]] {
            reading["\(g) \(kind)"] = changes
            return held(kind, in: g).map { json($0, g) }
        }
        switch name {
        case "GET ": return .body(church(group))
        case "GET /members":
            reading["\(g) members"] = changes
            return .body(
                group.members.map {
                    ["userID": Self.people[$0]!, "displayName": $0, "role": $0 == "anna" ? group.role : "leader", "teamIDs": [group.team]] as [String: Any]
                })
        case "GET /teams":
            return .body([["id": group.team, "name": "Band", "archived": false, "memberIDs": group.members.map { Self.people[$0]! }] as [String: Any]])
        case "GET /changes":
            func unread(_ kind: Kind) -> [[String: Any]] {
                if open { reading["\(g) \(kind)"] = changes }
                return group.rows.filter { row in
                    row.kind == kind && (!row.draft || leads(g)) && since.map { Double(row.changed) > $0.timeIntervalSince(Self.start) } ?? true
                }.map { json($0, g) }
            }
            return .body(
                [
                    "serverTime": APIClient.iso(Self.start.addingTimeInterval(Double(changes))), "songs": [Self.hymn(g)], "sundays": unread(.date),
                    "events": unread(.event), "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
                ] as [String: Any])
        case "GET /sundays": return .body(rows(.date))
        // The open group's phone reads this list once more, for events an older app dropped: only `/changes` counts as its read.
        case "GET /events": return .body(open ? held(.event, in: g).map { json($0, g) } : rows(.event))
        case "GET /posts": return .body(rows(.post))
        default: return .body([Any]())
        }
    }

    private func save(_ name: String, _ g: Int, _ body: [String: Any]) -> Answer {
        if name == "POST /invites" {
            return .body(["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": groups[g].team] as [String: Any])
        }
        let words = (body["place"] ?? body["title"] ?? body["body"]) as? String
        let hour = ((body["serviceAt"] ?? body["startsAt"]) as? String).map { Int($0.dropFirst(11).prefix(2))! }
        if let kind = ["POST /sundays": Kind.date, "POST /events": .event, "POST /posts": .post][name] {
            guard kind == .post || leads(g) else { return .refused(403) }
            let title = kind == .event ? body["title"] as! String : words!
            let key = body["clientID"] as! String
            let i = groups[g].rows.firstIndex { $0.key == key } ?? add(kind, title, in: g, hour: hour ?? 9, author: "anna", draft: kind == .date, key: key)
            return .body(json(groups[g].rows[i], g))
        }
        guard let i = groups[g].rows.firstIndex(where: { name.contains($0.id) }) else { fatalError("the server has no answer to \(name)") }
        // An answer to a date is kept beside it, so the date counts as unchanged and is not sent again.
        if name.hasSuffix("/unavailable") { return .body([String: Any]()) }
        let row = groups[g].rows[i]
        guard leads(g) || row.kind == .post && row.author == "anna" else { return .refused(403) }
        guard !row.gone else { return .refused(404) }
        change(i, in: g) {
            if name.hasPrefix("DELETE") {
                $0.gone = true
            } else if name.hasSuffix("/roles") {
                let user = (body["roles"] as! [[String: Any]]).first?["userID"] as? String
                $0.part = Self.people.first { $0.value == user }?.key
            } else {
                $0.words = (row.kind == .event ? body["title"] : body["place"]) as? String ?? $0.words
                $0.hour = hour ?? $0.hour
            }
        }
        return .body(json(groups[g].rows[i], g))
    }

    private func json(_ row: Row, _ g: Int) -> [String: Any] {
        var json: [String: Any] = ["id": row.id]
        switch row.kind {
        case .date:
            json.merge([
                "teamID": groups[g].team, "title": "", "serviceAt": Self.time(row.hour), "notes": "", "scriptNote": "", "place": row.words,
                "roles": row.part.map { [["userID": Self.people[$0]!, "roleName": "Keys"]] } ?? [],
                "songs": (0..<row.songs).map { n in
                    [
                        "id": "913C3D93-A2A2-43B3-A868-7169\(row.id.suffix(2))\(String(format: "%06d", n))", "songID": Self.songID(g), "position": n,
                        "key": "D",
                        "tempo": 92, "timeSignature": "4/4", "notes": "", "arrangement": [Any](), "links": [Any](),
                    ] as [String: Any]
                },
            ]) { $1 }
            if !row.draft { (json["publishedAt"], json["firstPublishedAt"]) = ("2026-10-30T10:56:00Z", "2026-10-30T10:56:00Z") }
        case .event: json.merge(["title": row.words, "startsAt": Self.time(row.hour), "place": "", "note": ""]) { $1 }
        case .post:
            json.merge([
                "teamID": groups[g].team, "kind": "prayer", "authorID": Self.people[row.author]!, "authorName": row.author, "body": row.words, "pinned": false,
                "createdAt": "2026-11-04T09:00:00Z",
            ]) { $1 }
        }
        if row.gone { json["deletedAt"] = "2026-10-30T10:57:00Z" }
        return json
    }
}

/// Carries the phone's requests to `GroupServer.now`; nothing leaves the Mac.
final class GroupServerLink: URLProtocol {
    @MainActor static var openGroup: () -> String? = { nil }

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
        let since = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "since" }?.value
            .flatMap { ISO8601DateFormatter().date(from: $0) }
        let sent = body
        let (status, data): (Int, Data?) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                switch GroupServer.now.answer(name, since: since, open: Self.openGroup(), sent) {
                case .body(let json): return (200, try! JSONSerialization.data(withJSONObject: json, options: .fragmentsAllowed))
                case .refused(let status): return (status, Data(#"{"error": true, "reason": "Your role cannot do this"}"#.utf8))
                case .lost: return (0, nil)
                }
            }
        }
        guard let data else {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
