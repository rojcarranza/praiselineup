import Foundation

extension Server {
    package struct Answer {
        package var status = 200, body: Any = [String: Any]()
        static func refused(_ status: Int, _ reason: String = "Not found") -> Answer { Answer(status: status, body: ["error": true, "reason": reason]) }
        static var notALeader: Answer { refused(403, "Your role cannot do this") }
        static var done: Answer { Answer(status: 204) }
    }

    /// Whether a request saves or reads a group's rows; nil for a sign-in, an invite or anything else.
    static func kind(of request: String) -> Request? {
        guard request.contains("churches/"), !request.contains("/invites"), !request.hasSuffix("/leave") else { return nil }
        if !request.hasPrefix("GET ") { return .saving }
        return ["/changes", "/posts", "/sundays", "/events"].contains { request.hasSuffix($0) } ? .reading : nil
    }

    /// The person who asks and the server's answer; nil when the request never reaches it.
    func hear(_ request: String, since: String?, token: String, _ body: [String: Any]) -> (String, Answer)? {
        if request == "POST auth/test" {
            let name = body["appleUserID"] as! String
            guard !offline.contains(name) else { return nil }
            return (name, Answer(body: ["user": user(name), "token": signIn(name)]))
        }
        guard let person = person(of: token) else { return ("", .refused(401, "Sign in again")) }
        guard !offline.contains(person) else { return nil }
        if Self.kind(of: request) == .saving {
            saving = "\(person) \(request) " + String(decoding: try! JSONSerialization.data(withJSONObject: body, options: .sortedKeys), as: UTF8.self)
            isRepeat = unheard.remove(saving) != nil || refusedRepeats.remove("\(person) \(request)") != nil
        }
        defer { isRepeat = false }
        let answer = answer(request, since: since, from: person, token: token, body)
        if isRepeat, answer.status >= 400 { refusedRepeats.insert("\(person) \(request)") }
        return (person, answer)
    }

    private func answer(_ request: String, since: String?, from person: String, token: String, _ body: [String: Any]) -> Answer {
        let path = request.split(separator: " ")[1].split(separator: "/").map(String.init)
        let method = String(request.prefix { $0 != " " })
        switch request {
        case "GET me": return Answer(body: user(person))
        case "PATCH me": return Answer(body: user(person))
        case "DELETE me/session":
            endSignIn(token)
            return .done
        case "GET churches": return Answer(body: groups.filter { $0.member(person) != nil }.map { church($0, for: person) })
        default: break
        }
        if method == "POST", path.first == "invites", path.last == "accept" {
            guard let g = groups.firstIndex(where: { $0.code == path[1] }) else { return .refused(404) }
            join(person, in: g)
            return Answer(body: church(groups[g], for: person))
        }
        guard path.first == "churches", path.count > 1 else {
            // The songs the owner licenses are left out: a server that does not know them answers so.
            if request == "GET catalog-songs" { return .refused(404) }
            precondition(method == "GET", "the pretend server has no answer to \(request)")
            return Answer(body: [Any]())
        }
        guard let g = groups.firstIndex(where: { $0.id == path[1] && $0.member(person) != nil }) else { return .refused(404) }
        let rest = Array(path.dropFirst(2))
        if method == "GET" { return read(rest, g, since: since, person) }
        let answer = save(method, rest, g, person, body)
        // A read counts only when it was asked for after the phone's own last save was answered.
        let kinds: [String: [String]] = ["songs": ["song"], "sundays": ["date", "ready"], "events": ["event"], "teams": ["post"], "posts": ["post"]]
        for what in kinds[rest.first ?? ""] ?? [] {
            unread(person, g, what)
            if what != "post", isReadAfter(answer.status, method, rest) { reads(person, g, what) }
        }
        return answer
    }

    /// Whether the phone owes a read of the group in this same round, open or not, since the server refused its change: so what it refused
    /// counts as read, and a phone that goes on showing it breaks a fact. The feed is read by a full round alone. A row that is gone needs no
    /// removal any more, and an event that is gone leaves the phone with its edit, so neither owes a read.
    private func isReadAfter(_ status: Int, _ method: String, _ path: [String]) -> Bool {
        switch status {
        case 400, 403: true
        case 404: method != "DELETE" && path.first != "events"
        default: false
        }
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true] }
    private func church(_ group: Group, for person: String) -> [String: Any] {
        ["id": group.id, "name": group.name, "role": group.member(person)!.role, "country": "NL", "kind": "church"]
    }

    // MARK: Reads

    private func read(_ path: [String], _ g: Int, since: String?, _ person: String) -> Answer {
        let group = groups[g]
        let open = openGroup(person) == group.id
        switch path {
        case []: return Answer(body: church(group, for: person))
        case ["members"]:
            reads(person, g, "members")
            return Answer(
                body: group.members.map {
                    ["userID": Self.people[$0.name]!, "displayName": $0.name, "role": $0.role, "teamIDs": [group.team]] as [String: Any]
                })
        case ["teams"]:
            return Answer(
                body: [["id": group.team, "name": "Band", "archived": false, "memberIDs": group.members.map { Self.people[$0.name]! }] as [String: Any]])
        case ["changes"]:
            // A full round takes only the songs of a closed group from this answer, but asks for its events and dates right after. The ready
            // marks of a closed group are on no screen.
            for what in ["song", "date", "event"] + (open ? ["ready"] : []) { reads(person, g, what) }
            let after = since.flatMap { Self.count(at: $0) } ?? -1
            func rows(_ kind: Kind) -> [[String: Any]] {
                group.rows.filter { $0.kind == kind && $0.changed > after && (kind != .date || $0.seen || group.leads(person)) }.map {
                    json($0, g, for: person)
                }
            }
            return Answer(
                body: [
                    "serverTime": Self.iso(changes), "songs": rows(.song), "sundays": rows(.date), "events": rows(.event), "prefs": [Any](), "notes": [Any](),
                    "readyMarks": group.ready.filter { $0.changed > after }.map {
                        ["lineupSongID": $0.song, "userID": Self.people[$0.person]!, "ready": $0.on] as [String: Any]
                    },
                ] as [String: Any])
        case ["sundays"]:
            if !open { reads(person, g, "date") }
            return Answer(body: group.held(.date, by: person).map { json($0, g, for: person) })
        case ["events"]:
            // The open group's phone reads this list once more, for events an older app dropped: only `/changes` counts as its read.
            if !open { reads(person, g, "event") }
            return Answer(body: group.held(.event, by: person).map { json($0, g, for: person) })
        case ["teams", group.team, "posts"]:
            reads(person, g, "post")
            return Answer(body: group.held(.post, by: person).map { json($0, g, for: person) })
        case _ where path.count == 2 && ["sundays", "songs"].contains(path[0]):
            let kind: Kind = path[0] == "songs" ? .song : .date
            guard let row = group.held(kind, by: person).first(where: { $0.id == path[1] }) else { return .refused(404) }
            return Answer(body: json(row, g, for: person))
        default: return Answer(body: [Any]())
        }
    }

    // MARK: Saves

    private func save(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        switch path.first {
        case "invites":
            return Answer(
                body: ["expiresAt": "2036-11-06T08:51:17Z", "code": groups[g].code, "role": "member", "usedCount": 0, "teamID": groups[g].team] as [String: Any]
            )
        case "leave":
            leave(person, in: g)
            return .done
        case "songs": return saveSong(method, path, g, person, body)
        case "sundays": return saveDate(method, path, g, person, body)
        case "events": return saveEvent(method, path, g, person, body)
        case "teams", "posts": return savePost(method, path, g, person, body)
        default: fatalError("the pretend server has no answer to \(method) \(path)")
        }
    }

    /// The row a request names, if it is still there.
    func index(_ kind: Kind, _ id: String, _ g: Int) -> Int? { groups[g].rows.firstIndex { $0.kind == kind && $0.id == id && !$0.gone } }
    /// The row a first save sent again already made.
    func made(_ kind: Kind, _ body: [String: Any], _ g: Int) -> Int? {
        guard let key = body["clientID"] as? String else { return nil }
        return groups[g].rows.firstIndex { $0.kind == kind && $0.key == key && !$0.gone }
    }
    func answer(_ i: Int, _ g: Int, for person: String) -> Answer { Answer(body: json(groups[g].rows[i], g, for: person)) }

    /// A song as the server keeps it: it fills in what a body leaves out.
    private static func song(_ body: [String: Any]) -> Words {
        var words: Words = [
            "artist": "", "writers": "", "publisher": "", "source": "public_domain", "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true,
            "archived": false,
        ]
        for (name, value) in body where !["baseVersion", "clientID"].contains(name) { words[name] = value as? AnyHashable }
        return words
    }

    private func saveSong(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        // A person's own settings on the song. The server keeps them apart from it.
        if path.last == "prefs" {
            let blank: [String: Any] = ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "songID": path[1]]
            return Answer(body: blank.merging(body) { $1 })
        }
        guard groups[g].leads(person) else { return .notALeader }
        if method == "POST" {
            let i = made(.song, body, g) ?? add(.song, Self.song(body), in: g, by: person, key: body["clientID"] as? String)
            return answer(i, g, for: person)
        }
        guard let i = index(.song, path[1], g) else { return .refused(404) }
        if method == "DELETE" {
            let played = groups[g].rows.contains { row in !row.gone && (row.setlist.songs + (row.copy?.songs ?? [])).contains { $0.songID == path[1] } }
            guard !played else { return .refused(409, "This song is in a lineup") }
            change(i, in: g, by: person) { $0.gone = true }
            return .done
        }
        guard body["baseVersion"] as? Int == groups[g].rows[i].version else {
            return Answer(status: 409, body: ["message": "The song changed on the server", "server": json(groups[g].rows[i], g, for: person)])
        }
        change(i, in: g, by: person) {
            $0.words = Self.song(body)
            $0.version += 1
        }
        return answer(i, g, for: person)
    }

    private func saveEvent(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        guard groups[g].leads(person) else { return .notALeader }
        let words = ["title", "startsAt", "endsAt", "place", "note"].reduce(into: Words()) { $0[$1] = body[$1] as? AnyHashable }
        if method == "POST" {
            return answer(made(.event, body, g) ?? add(.event, words, in: g, by: person, key: body["clientID"] as? String), g, for: person)
        }
        guard let i = index(.event, path[1], g) else { return .refused(404) }
        guard method == "PATCH" else {
            change(i, in: g, by: person) { $0.gone = true }
            return .done
        }
        change(i, in: g, by: person) { $0.words.merge(words) { $1 } }
        return answer(i, g, for: person)
    }

    private func savePost(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        if method == "POST" {
            let kind = body["kind"] as! String
            guard kind != "announcement" || groups[g].leads(person) else { return .notALeader }
            if let i = made(.post, body, g) { return answer(i, g, for: person) }
            let key = body["clientID"] as? String
            guard key == nil || !groups.contains(where: { $0.rows.contains { $0.kind == .post && $0.key == key } }) else {
                return .refused(409, "This post was already sent to another group")
            }
            return answer(add(.post, ["kind": AnyHashable(kind), "body": body["body"] as! String], in: g, by: person, key: key), g, for: person)
        }
        precondition(method == "DELETE" && path.count == (path[0] == "posts" ? 2 : 4), "the pretend server has no answer to \(method) \(path)")
        guard let i = index(.post, path.last!, g) else { return .refused(404) }
        guard groups[g].leads(person) || groups[g].rows[i].author == person else { return .notALeader }
        change(i, in: g, by: person) { $0.gone = true }
        return .done
    }

    // MARK: Rows as JSON

    func json(_ row: Row, _ g: Int, for person: String) -> [String: Any] {
        var json: [String: Any] = row.words.mapValues(\.base)
        json["id"] = row.id
        json["updatedAt"] = Self.iso(row.changed)
        if row.gone { json["deletedAt"] = Self.iso(row.changed) }
        switch row.kind {
        case .song: json.merge(["version": row.version, "starter": false]) { $1 }
        case .event: break
        case .post:
            json.merge([
                "teamID": groups[g].team, "authorID": Self.people[row.author]!, "authorName": row.author,
                "pinned": row.words["kind"] == AnyHashable("announcement"),
                "createdAt": "2026-11-04T09:00:00Z",
            ]) { $1 }
        case .date:
            let setlist = reads(row, g, person)
            json.merge([
                "teamID": groups[g].team, "title": "", "scriptNote": setlist.scriptNote, "notes": setlist.link,
                "roles": row.roles.map { ["userID": Self.people[$0.person]!, "roleName": $0.part] },
                "songs": setlist.songs.enumerated().map { songJSON($1, at: $0) },
            ]) { $1 }
            if row.seen { json["firstPublishedAt"] = "2026-10-30T10:56:00Z" }
            if row.seen, row.copy == nil || !groups[g].leads(person) { json["publishedAt"] = "2026-10-30T10:56:00Z" }
        }
        return json
    }

    /// The setlist this person reads: members go on reading the published one while a leader's edit waits.
    package func reads(_ row: Row, _ g: Int, _ person: String) -> Setlist { groups[g].leads(person) ? row.setlist : row.copy ?? row.setlist }

    func songJSON(_ song: SetSong, at position: Int) -> [String: Any] {
        var json: [String: Any] = [
            "id": song.id, "songID": song.songID, "position": position, "setIndex": song.set, "key": song.key, "timeSignature": song.time, "notes": song.notes,
            "links": [String](), "arrangement": [String](),
        ]
        json["tempo"] = song.tempo
        return json
    }
}
