import Foundation

extension Server {
    package struct Answer {
        package var status = 200, body: Any = [String: Any]()
        static func refused(_ status: Int, _ reason: String = "Not Found") -> Answer {
            let codes = [400: "invalid", 401: "signedOut", 403: "notAllowed", 404: "notFound", 409: "conflict", 412: "invalid"]
            return Answer(status: status, body: ["error": true, "reason": reason, "code": codes[status]!])
        }
        static var notALeader: Answer { refused(403, "Your role cannot do this") }
        static var blocked: Answer { Answer(status: 403, body: ["error": true, "code": "groupBlocked", "reason": "church blocked"]) }
        static var done: Answer { Answer(status: 204) }
    }

    /// Whether a request saves or reads what an order plays, or leaves a group; nil for a sign-in, an invite or anything else.
    static func kind(of request: String) -> Request? {
        if request.hasSuffix("/leave") { return .leaving }
        if ["PUT blocks/", "DELETE blocks/", "PUT me/away", "PUT me/starter-prefs/"].contains(where: request.hasPrefix) { return .saving }
        guard request.contains("churches/"), !request.contains("/invites") else { return nil }
        if !request.hasPrefix("GET ") { return .saving }
        return ["/changes", "/posts", "/sundays", "/events"].contains { request.hasSuffix($0) } ? .reading : nil
    }

    /// The server's answer; nil when the request never reaches it.
    func hear(_ request: String, on phone: String, _ query: [String: String], saveKey: String?, token: String, _ body: [String: Any]) -> Answer? {
        guard !offline.contains(phone) else { return nil }
        isSkipped = false
        let answer = reach(request, on: phone, query, saveKey: saveKey, token: token, body)
        if let record = Self.record {
            var line: [String: Any] = [
                "request": request, "phone": phone, "token": token, "body": body, "status": answer.status, "answer": answer.body,
            ]
            line["since"] = query["since"]
            line["run"] = query["run"]
            line["saveKey"] = saveKey
            if isSkipped { line["skipped"] = true }
            record.add(line)
        }
        return answer
    }

    private func reach(
        _ request: String, on phone: String, _ query: [String: String], saveKey: String?, token: String, _ body: [String: Any]
    ) -> Answer {
        if request == "POST auth/test" {
            let name = body["appleUserID"] as! String
            switchHeard[phone] = changes
            return Answer(body: ["user": user(name), "token": signIn(name, on: phone)])
        }
        guard let person = person(of: token) else { return .refused(401, "Unauthorized") }
        return answer(request, on: phone, query, saveKey: saveKey, from: person, token: token, body)
    }

    private func answer(
        _ request: String, on phone: String, _ query: [String: String], saveKey: String?, from person: String, token: String, _ body: [String: Any]
    ) -> Answer {
        let path = request.split(separator: " ")[1].split(separator: "/").map(String.init)
        let method = String(request.prefix { $0 != " " })
        switch request {
        case "GET me", "PATCH me":
            if method == "PATCH", let on = body["showStarterSongs"] as? Bool { setShowsSongbook(on, of: person, on: phone) }
            switchHeard[phone] = changes
            return Answer(body: user(person))
        case "DELETE me/session":
            endSignIn(token)
            return .done
        case "GET churches":
            readOwn[phone, default: [:]]["groups"] = changes
            return Answer(
                body: groups.filter { $0.member(person) != nil }.sorted { $0.member(person)!.joined < $1.member(person)!.joined }.map {
                    church($0, for: person, on: phone)
                })
        default: break
        }
        if method == "POST", path.first == "invites", path.last == "accept" {
            guard let g = groups.firstIndex(where: { !$0.isBlocked && $0.invites.contains { $0.code == path[1] } }) else {
                return .refused(404, "Invite not found or expired")
            }
            // The answer brings the joined group alone, so the phone knows the whole list only if it did before.
            let wasRead = isGroupListRead(on: phone, of: person)
            takeIn(person, g, by: path[1])
            if wasRead { readOwn[phone, default: [:]]["groups"] = changes }
            return Answer(body: church(groups[g], for: person, on: phone))
        }
        if let own = answerOwn(method, path, person, on: phone, body) { return own }
        if method == "PUT", path.count == 3, path[1] == "starter-prefs" {
            for g in groups.indices { unread(phone, g, "own") }
            return Answer(body: save(body, onSong: path[2], of: person, on: phone))
        }
        guard path.first == "churches", path.count > 1 else {
            // The songs the owner licenses are left out: a server that does not know them answers so.
            if request == "GET catalog-songs" { return .refused(404) }
            precondition(method == "GET", "the pretend server has no answer to \(request)")
            return Answer(body: [Any]())
        }
        guard let g = groups.firstIndex(where: { $0.id == path[1] && $0.member(person) != nil }) else { return .refused(404) }
        let rest = Array(path.dropFirst(2))
        if groups[g].isBlocked, rest != ["leave"] { return .blocked }
        if method == "GET" { return readShared(rest, g, person, on: phone) ?? read(rest, g, since: query["since"], person, on: phone) }
        if rest.last == "live" {
            guard groups[g].leads(person) else { return .notALeader }
            guard let i = index(.date, rest[1], g) else { return .refused(404) }
            return saveLive(method, i, g, person, token: token, run: query["run"], body)
        }
        let key = saveKey.map { "\(person) \(g) \($0)" }
        isTakenBefore = key.map(saveKeys.contains) ?? false
        if rest.last == "prefs" || rest.contains("notes") {
            unread(phone, g, "own")
            let answer = saveOwn(method, rest, g, person, on: phone, body)
            // As for a row below: the phone owes a read after a refusal.
            if answer.status >= 400, answer.status != 404 || method != "DELETE" { reads(phone, g, "own") }
            return answer
        }
        let answer = save(method, rest, g, person, on: phone, body)
        if let key, answer.status < 400 { saveKeys.insert(key) }
        // A read counts only when it was asked for after the phone's own last save was answered.
        let kinds: [String: [String]] = [
            "songs": ["song"], "sundays": ["date", "ready"], "events": ["event"], "teams": ["post"], "posts": ["post", "reports"],
            "reports": ["post", "reports"], "people": ["people", "date"], "parts": ["parts"],
        ]
        for what in kinds[rest.first ?? ""] ?? [] {
            unread(phone, g, what)
            if ["song", "date", "ready", "event"].contains(what), isReadAfter(answer.status, method, rest) { reads(phone, g, what) }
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

    private func user(_ name: String) -> [String: Any] {
        [
            "id": Self.people[name]!, "displayName": name, "ageConfirmed16": true, "showStarterSongs": showsSongbook[name]?.on ?? false,
            "signIns": ["apple"], "libraryLooks": [Any](),
        ]
    }
    func church(_ group: Group, for person: String, on phone: String) -> [String: Any] {
        let member = group.member(person)!
        for g in groups.indices where groups[g].id == group.id { reads(phone, g, "parts") }
        return [
            "id": group.id, "name": group.name, "role": member.role, "country": "NL", "kind": "church", "icon": "church", "color": member.color,
            "blocked": group.isBlocked, "parts": group.parts,
        ]
    }

    // MARK: Reads

    private func read(_ path: [String], _ g: Int, since: String?, _ person: String, on phone: String) -> Answer {
        let group = groups[g]
        let open = openGroup(phone) == group.id
        switch path {
        case []: return Answer(body: church(group, for: person, on: phone))
        case ["invites"]: return group.member(person)!.leads ? Answer(body: group.invites.map { json($0, group) }) : .notALeader
        case ["members"]:
            reads(phone, g, "members")
            return Answer(
                body: group.members.map {
                    ["userID": Self.people[$0.name]!, "displayName": $0.name, "role": $0.role, "teamIDs": [group.team]] as [String: Any]
                })
        case ["teams"]:
            return Answer(
                body: [["id": group.team, "name": "Band", "archived": false, "memberIDs": group.members.map { Self.people[$0.name]! }] as [String: Any]])
        case ["changes"]:
            // A full round takes only the songs of a closed group from this answer, but asks for its events and dates right after. The ready
            // marks and the people without the app of a closed group, and a person's own things on its songs, are on no screen.
            for what in ["song", "date", "event"] + (open ? ["ready", "people", "own"] : []) { reads(phone, g, what) }
            return Answer(body: changed(since: since.flatMap { Self.count(at: $0) } ?? -1, g, for: person))
        case ["sundays"]:
            if !open { reads(phone, g, "date") }
            return Answer(
                body: group.held(.date, by: person).sorted { Self.time($0, "serviceAt") > Self.time($1, "serviceAt") }.map { json($0, g, for: person) })
        case ["events"]:
            // The open group's phone reads this list once more, for events an older app dropped: only `/changes` counts as its read.
            if !open { reads(phone, g, "event") }
            return Answer(
                body: group.held(.event, by: person).sorted { Self.time($0, "startsAt") < Self.time($1, "startsAt") }.map { json($0, g, for: person) })
        case ["teams", group.team, "posts"]:
            reads(phone, g, "post")
            let newest = feed(in: g, for: person).reversed().map { json($0, g, for: person) }
            return Answer(body: newest.filter { $0["pinned"] as! Bool } + newest.filter { !($0["pinned"] as! Bool) })
        case _ where path.count == 3 && path[2] == "notes": return Answer(body: notesJSON(of: person, in: g, on: path[1]))
        case _ where path.count == 2 && ["sundays", "songs"].contains(path[0]):
            let kind: Kind = path[0] == "songs" ? .song : .date
            guard let row = group.held(kind, by: person).first(where: { $0.id == path[1] }) else { return .refused(404) }
            return Answer(body: json(row, g, for: person))
        default: return Answer(body: [Any]())
        }
    }

    private static func time(_ row: Row, _ word: String) -> String { row.words[word] as! String }

    /// What changed after a count. A person whose role changed since, or who joined again, gets every date and mark once more, and the removal of
    /// each that only leaders read when they led until then.
    private func changed(since after: Int, _ g: Int, for person: String) -> [String: Any] {
        let group = groups[g]
        let member = group.member(person)!
        let isAnew = member.readsChanged.map { $0 > after } ?? false
        let hasLed = !member.leads && member.ledUntil.map { $0 > after } ?? false
        let readAfter = isAnew ? -1 : after
        func rows(_ kind: Kind, after: Int) -> [[String: Any]] {
            group.rows.filter { $0.kind == kind && $0.changed > after && (kind != .date || $0.seen || member.leads) }.map { json($0, g, for: person) }
        }
        let hidden: [[String: Any]] = group.rows.filter { $0.kind == .date && !$0.seen }.map { row in
            [
                "id": row.id, "teamID": group.team, "serviceAt": "1970-01-01T00:00:00Z", "title": "", "notes": "", "scriptNote": "",
                "kind": row.words["kind"]!.base, "place": "", "sets": [Any](), "songs": [Any](), "roles": [Any](), "updatedAt": Self.iso(row.changed),
                "deletedAt": Self.iso(row.changed),
            ]
        }
        func answer(_ mark: Mark, on: Bool) -> [String: Any] {
            ["lineupSongID": mark.song, "userID": Self.people[mark.person]!, "ready": on, "updatedAt": Self.iso(mark.changed)]
        }
        var read = group.ready.filter { $0.changed > readAfter }
        if !member.leads {
            let dates = group.rows.filter { $0.kind == .date }
            read.removeAll { mark in dates.contains { date in date.setlist.songs.contains { $0.id == mark.song } && date.hides(mark.song) } }
            read += group.kept.map(\.mark).filter { $0.changed > readAfter }
        }
        var marks = read.map { answer($0, on: $0.on) }
        if hasLed || isAnew && member.leads {
            marks += (group.ready + group.kept.map(\.mark)).filter { mark in !read.contains { $0.song == mark.song && $0.person == mark.person } }
                .map { answer($0, on: false) }
        }
        for (mark, reachedMembers) in group.erased where mark.changed > readAfter && (member.leads || hasLed || reachedMembers) {
            if !member.leads, !reachedMembers, read.contains(where: { $0.on && $0.song == mark.song && $0.person == mark.person }) { continue }
            marks.append(answer(mark, on: false))
        }
        return [
            "serverTime": Self.iso(changes), "songs": rows(.song, after: after), "sundays": rows(.date, after: readAfter) + (hasLed ? hidden : []),
            "events": rows(.event, after: after),
            "prefs": settingsJSON(of: person, after: after) { id in group.rows.contains { $0.kind == .song && $0.id == id } },
            "starterPrefs": settingsJSON(of: person, after: after) { UUID(uuidString: $0) == nil },
            "notes": notesJSON(of: person, in: g, after: readAfter), "people": group.guests.filter { $0.changed > after }.map(json), "readyMarks": marks,
        ]
    }

    private func json(_ invite: Invite, _ group: Group) -> [String: Any] {
        ["expiresAt": "2036-11-06T08:51:17Z", "code": invite.code, "role": invite.role, "usedCount": invite.used, "teamID": group.team]
    }

    /// The posts this person reads: none of somebody they blocked, and none they reported.
    package func feed(in g: Int, for person: String) -> [Row] {
        groups[g].held(.post, by: person).filter { post in
            mine[person]?.blocked.contains(post.author) != true && !post.reports.contains { $0.by == person }
        }
    }

    // MARK: Saves

    private func save(_ method: String, _ path: [String], _ g: Int, _ person: String, on phone: String, _ body: [String: Any]) -> Answer {
        switch path.first {
        case "invites":
            guard groups[g].member(person)!.leads else { return .notALeader }
            return Answer(body: json(makeInvite(role: body["role"] as? String ?? "member", in: g), groups[g]))
        case "leave":
            letGo(person, g)
            return .done
        case "songs": return saveSong(method, path, g, person, body)
        case "sundays": return saveDate(method, path, g, person, body)
        case "events": return saveEvent(method, path, g, person, body)
        case "posts" where path.last == "report": return report(path[1], g, person)
        case "teams", "posts": return savePost(method, path, g, person, body)
        case "parts": return saveParts(g, person, on: phone, body)
        case "people": return saveGuest(method, path, g, person, body)
        case "reports": return resolve(path[1], g, person)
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
            "artist": "", "writers": "", "publisher": "", "source": "church_licensed", "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true,
            "archived": false,
        ]
        for (name, value) in body where !["baseVersion", "clientID"].contains(name) { words[name] = value as? AnyHashable }
        return words
    }

    private func saveSong(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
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
        if isTakenBefore { isSkipped = true } else { change(i, in: g, by: person) { $0.words.merge(words) { $1 } } }
        return answer(i, g, for: person)
    }

    private func savePost(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        if method == "POST" {
            let kind = body["kind"] as! String
            guard kind != "announcement" || groups[g].leads(person) else { return .notALeader }
            if let i = made(.post, body, g) { return answer(i, g, for: person) }
            let key = body["clientID"] as? String
            guard key == nil || !groups.contains(where: { $0.rows.contains { $0.kind == .post && $0.key == key && $0.author == person && !$0.gone } }) else {
                return .refused(409, "This post was already sent to another group")
            }
            return answer(add(.post, ["kind": AnyHashable(kind), "body": body["body"] as! String], in: g, by: person, key: key), g, for: person)
        }
        precondition(method == "DELETE" && path.count == (path[0] == "posts" ? 2 : 4), "the pretend server has no answer to \(method) \(path)")
        guard let i = index(.post, path.last!, g) else { return .refused(404) }
        guard groups[g].leads(person) || groups[g].rows[i].author == person else {
            return .refused(403, "Only the author or a leader can remove this post")
        }
        change(i, in: g, by: person) {
            $0.gone = true
            $0.words["body"] = ""
            for r in $0.reports.indices { $0.reports[r].isOpen = false }
        }
        if !groups[g].rows[i].reports.isEmpty { groups[g].reportsChanged = changes }
        return .done
    }

    // MARK: Rows as JSON

    func json(_ row: Row, _ g: Int, for person: String) -> [String: Any] {
        var json: [String: Any] = row.words.mapValues(\.base)
        json["id"] = row.id
        json["updatedAt"] = Self.iso(row.changed)
        if row.gone { json["deletedAt"] = Self.iso(row.changed) }
        switch row.kind {
        case .song: json.merge(["version": row.version, "starter": false, "createdAt": Self.iso(0)]) { $1 }
        case .event: if row.gone { json.merge(["title": "", "place": "", "note": ""]) { $1 } }
        case .parts: json = ["id": row.id, "parts": row.parts]
        case .mine: fatalError("no answer lists \(row.kind)")
        case .post:
            json["updatedAt"] = nil
            json.merge([
                "teamID": groups[g].team, "authorID": Self.people[row.author]!, "authorName": row.author,
                "pinned": row.words["kind"] == AnyHashable("announcement"),
                "createdAt": "2026-11-04T09:00:00Z", "keep": false, "praying": 0, "prayingByMe": false,
            ]) { $1 }
        case .date:
            let setlist = reads(row, g, person)
            json.merge([
                "teamID": groups[g].team, "title": "", "scriptNote": setlist.scriptNote, "notes": setlist.link,
                "cantMake": row.cantMake.contains(person),
                "roles": row.roles.map { role -> [String: Any] in
                    guard let guest = groups[g].guests.first(where: { $0.id == role.person }) else {
                        return ["userID": Self.people[role.person]!, "roleName": role.part]
                    }
                    return ["personID": guest.id, "personName": guest.name, "roleName": role.part]
                },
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
