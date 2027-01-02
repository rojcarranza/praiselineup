import Domain
import Foundation

/// What a group shares beside its songs and dates: the parts list, people without the app, who cannot make a date, reports, blocks, away days
/// and who leads a live set.
extension Server {
    /// The days an order marks away, by number.
    package nonisolated static let awayDays = ["2036-12-01", "2036-12-02", "2036-12-03"]

    // MARK: Reads

    /// Who asked for one of these; nil when the path names something else.
    func readShared(_ path: [String], _ g: Int, _ person: String, on phone: String) -> Answer? {
        let group = groups[g]
        switch path {
        // The phone asks this before it adds somebody, and takes no more of it than that one person.
        case ["people"]:
            return Answer(body: group.guests.filter { !$0.gone }.sorted { $0.name < $1.name }.map(json))
        case _ where path.count == 3 && path[0] == "sundays" && path[2] == "unavailable":
            guard group.leads(person) else { return .notALeader }
            guard let i = index(.date, path[1], g) else { return .refused(404) }
            reads(phone, g, "unavailable \(path[1])")
            return Answer(body: group.rows[i].cantMake.map { ["userID": Self.people[$0]!, "createdAt": Self.iso(group.rows[i].cantMakeChanged)] })
        case ["reports"]:
            guard group.leads(person) else { return .notALeader }
            reads(phone, g, "reports")
            return Answer(body: group.openReports.map(json))
        case ["away"]:
            guard group.leads(person) else { return .notALeader }
            reads(phone, g, "away")
            return Answer(
                body: group.members.flatMap { member in
                    (mine[member.name]?.away ?? []).sorted().map { ["userID": Self.people[member.name]!, "startsOn": $0, "endsOn": $0] }
                })
        default: return nil
        }
    }

    /// What of a group's shared things this phone has read since the last of them changed.
    package func isReadShared(_ what: String, in g: Int, on phone: String) -> Bool {
        let group = groups[g]
        guard let at = readAt(phone, g, what) else { return false }
        switch what {
        case "people": return at >= (group.guests.map(\.changed).max() ?? 0)
        case "reports": return at >= group.reportsChanged
        case "away": return at >= max(group.membersChanged, group.members.compactMap { mine[$0.name]?.awayChanged }.max() ?? 0)
        default: return at >= (group.rows.first { what == "unavailable \($0.id)" }?.cantMakeChanged ?? .max)
        }
    }

    private func json(_ post: Row, _ report: Report) -> [String: Any] {
        [
            "id": report.id, "postID": post.id, "postKind": post.words["kind"]!, "postBody": post.words["body"]!, "postRemoved": post.gone,
            "authorID": Self.people[post.author]!, "authorName": post.author, "reporterID": Self.people[report.by]!, "reason": "",
            "status": report.isOpen ? "open" : "resolved", "createdAt": Self.iso(report.changed),
        ]
    }

    func json(_ guest: Guest) -> [String: Any] {
        var json: [String: Any] = ["id": guest.id, "displayName": guest.name, "updatedAt": Self.iso(guest.changed)]
        json["userID"] = guest.member.map { Self.people[$0]! }
        if guest.gone { json["deletedAt"] = Self.iso(guest.changed) }
        return json
    }

    // MARK: A person's own

    /// The answer to a request about the person who asks, not a group: their away days and whom they blocked.
    func answerOwn(_ method: String, _ path: [String], _ person: String, on phone: String, _ body: [String: Any]) -> Answer? {
        switch (method, path.first, path.count) {
        case ("GET", "blocks", 1):
            return Answer(
                body: mine[person, default: Own()].blocked.sorted().map {
                    ["userID": Self.people[$0]!, "displayName": isSharing(person, $0) ? $0 : "Member"]
                })
        case ("PUT", "blocks", 2), ("DELETE", "blocks", 2):
            guard let who = Self.name(of: path[1]) else { return .refused(404) }
            if method == "PUT", who == person { return .refused(400, "You cannot block yourself") }
            if method == "PUT", !isSharing(person, who) { return .refused(404) }
            changeOwn(of: person) { if method == "PUT" { $0.blocked.insert(who) } else { $0.blocked.remove(who) } }
            for g in groups.indices { unread(phone, g, "post") }
            return .done
        case ("GET", "me", 2) where path[1] == "away":
            readOwn[phone, default: [:]]["away"] = changes
            awayAnswers.append((phone, person, mine[person]?.away ?? []))
            return Answer(body: awayJSON(of: person))
        case ("PUT", "me", 2) where path[1] == "away":
            func days(_ name: String) -> Set<String>? {
                (body[name] as? [[String: String]]).map { ranges in
                    Set(ranges.map { range -> String in
                        precondition(range["startsOn"] == range["endsOn"], "the pretend server knows away days, not ranges")
                        return range["startsOn"]!
                    })
                }
            }
            let sent = days("dates")!
            // With `from`, only what differs from it is added or taken off, as the server does (its TECH-SPEC, "Part saves").
            changeOwn(of: person) { own in own.away = days("from").map { own.away.subtracting($0.subtracting(sent)).union(sent.subtracting($0)) } ?? sent }
            readOwn[phone]?["away"] = nil
            return Answer(body: awayJSON(of: person))
        default: return nil
        }
    }

    private func isSharing(_ person: String, _ other: String) -> Bool {
        groups.contains { $0.member(person) != nil && $0.member(other) != nil }
    }

    private func awayJSON(of person: String) -> [[String: String]] {
        (mine[person]?.away ?? []).sorted().map { ["startsOn": $0, "endsOn": $0] }
    }

    /// A save of the person's own things, on a row of its own in what the server took.
    private func changeOwn(of person: String, _ edit: (inout Own) -> Void) {
        let before = mine[person, default: Own()]
        changes += 1
        edit(&mine[person, default: Own()])
        if mine[person]!.away != before.away { mine[person]!.awayChanged = changes }
        if mine[person]!.blocked != before.blocked { mine[person]!.blockedChanged = changes }
        note(
            Taken(
                person: person, group: 0, kind: .mine, row: person, key: nil, version: 1, before: before.register, after: mine[person]!.register, part: .words))
    }

    /// The person marks a day on another phone of theirs, which is online and has read the whole list.
    package func setAway(_ day: String, _ on: Bool, of person: String) -> Bool {
        guard mine[person, default: Own()].away.contains(day) != on else { return false }
        changes += 1
        if on { mine[person, default: Own()].away.insert(day) } else { mine[person]?.away.remove(day) }
        mine[person]!.awayChanged = changes
        note("away", person, with: ["dates": awayJSON(of: person)])
        return true
    }

    /// Whether the phone has read its person's own away days since they last changed there.
    package func isAwayRead(on phone: String, of person: String) -> Bool {
        readOwn[phone]?["away", default: -1] ?? -1 >= mine[person, default: Own()].awayChanged
    }

    // MARK: People without the app

    func saveGuest(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        guard groups[g].leads(person) else { return .notALeader }
        if method == "POST" {
            let key = body["clientID"] as? String
            let name = body["displayName"] as! String
            // An add sent again answers the person it made, as they are by now.
            if key != nil, let made = groups[g].guests.first(where: { $0.key == key && !$0.gone }) { return Answer(body: json(made)) }
            changes += 1
            groups[g].guests.append(Guest(id: nextID(), key: key, added: name, name: name, changed: changes))
            return Answer(body: json(groups[g].guests.last!))
        }
        guard let i = groups[g].guests.firstIndex(where: { $0.id == path[1] && !$0.gone }) else { return .refused(404) }
        let guest = groups[g].guests[i]
        switch (method, path.last!) {
        case ("PATCH", _): groups[g].guests[i].name = body["displayName"] as! String
        case ("DELETE", _): groups[g].guests[i].gone = true
        case ("PUT", "link"):
            guard let who = Self.name(of: body["userID"] as! String), groups[g].member(who) != nil else { return .refused(404) }
            guard guest.member == nil else { return .refused(409, "Already linked") }
            guard !groups[g].guests.contains(where: { $0.member == who && !$0.gone }) else { return .refused(409, "Conflict") }
            groups[g].guests[i].member = who
        default: fatalError("the pretend server has no answer to \(method) \(path)")
        }
        changes += 1
        groups[g].guests[i].changed = changes
        let now = groups[g].guests[i]
        // A person who goes has the server save every coming date again.
        for r in groups[g].rows.indices where groups[g].rows[r].kind == .date && (now.gone || groups[g].rows[r].roles.contains { $0.person == guest.id }) {
            var roles = groups[g].rows[r].roles
            for role in roles.indices.reversed() where roles[role].person == guest.id {
                let part = roles[role].part
                if now.gone || roles.contains(where: { $0.person == now.member && $0.part == part }) {
                    roles.remove(at: role)
                } else {
                    roles[role].person = now.member ?? guest.id
                }
            }
            groups[g].rows[r].roles = roles
            changes += 1
            groups[g].rows[r].changed = changes
        }
        return now.gone ? .done : Answer(body: json(now))
    }

    // MARK: The parts list, and reports

    package func add(parts: [String], in g: Int, by author: String) { add(.parts, [:], in: g, by: author) { $0.list(parts) } }

    func saveParts(_ g: Int, _ person: String, on phone: String, _ body: [String: Any]) -> Answer {
        guard groups[g].leads(person) else { return .notALeader }
        let i = groups[g].rows.firstIndex { $0.kind == .parts }!
        var parts = body["parts"] as! [String]
        // The server joins by the rule the app's `joinedNames` follows.
        if let from = body["from"] as? [String] { parts = parts.joinedNames(with: groups[g].rows[i].parts, from: from) }
        guard (1...20).contains(parts.count), parts.allSatisfy({ (1...40).contains($0.count) }), Set(parts.map { $0.lowercased() }).count == parts.count else {
            return .refused(400, "A group has 1 to 20 different parts of 1 to 40 characters")
        }
        isSkipped = isTakenBefore
        if !isTakenBefore { change(i, in: g, by: person) { $0.list(parts) } }
        return Answer(body: church(groups[g], for: person, on: phone))
    }

    func report(_ post: String, _ g: Int, _ person: String) -> Answer {
        guard let i = index(.post, post, g) else { return .refused(404) }
        guard groups[g].rows[i].author != person else { return .refused(400, "You cannot report your own post") }
        let id = nextID()
        change(i, in: g, by: person) {
            if !$0.reports.contains(where: { $0.by == person }) { $0.reports.append(Report(id: id, by: person, changed: changes)) }
        }
        groups[g].reportsChanged = changes
        return .done
    }

    func resolve(_ report: String, _ g: Int, _ person: String) -> Answer {
        guard groups[g].leads(person) else { return .notALeader }
        guard let i = groups[g].rows.firstIndex(where: { $0.reports.contains { $0.id == report } }) else { return .refused(404) }
        if groups[g].rows[i].reports.contains(where: { $0.id == report && $0.isOpen }) {
            change(i, in: g, by: person) { for r in $0.reports.indices where $0.reports[r].id == report { $0.reports[r].isOpen = false } }
            groups[g].reportsChanged = changes
        }
        return Answer(body: json(groups[g].rows[i], groups[g].rows[i].reports.first { $0.id == report }!))
    }

    /// Dana reads the reports on a post and keeps it.
    package func resolveAll(on post: String, in g: Int) {
        guard let i = index(.post, post, g) else { return }
        changes += 1
        for r in groups[g].rows[i].reports.indices { groups[g].rows[i].reports[r].isOpen = false }
        groups[g].reportsChanged = changes
        note("keep post", "dana", in: g, with: ["post": post])
    }

    // MARK: Can't make it, and the live set

    func saveCantMake(_ method: String, _ i: Int, _ g: Int, _ person: String) -> Answer {
        if method == "PUT", !groups[g].rows[i].seen { return .refused(409, "The date is not published yet") }
        guard groups[g].rows[i].cantMake.contains(person) != (method == "PUT") else { return .done }
        change(i, in: g, by: person) { if method == "PUT" { $0.cantMake.append(person) } else { $0.cantMake.removeAll { $0 == person } } }
        groups[g].rows[i].cantMakeChanged = changes
        return .done
    }

    /// The server of today does not read the run an end names, so the end of an earlier run ends whatever this sign-in leads now. One that
    /// `knowsRuns` ends only the run named.
    func saveLive(_ method: String, _ i: Int, _ g: Int, _ person: String, token: String, run: String?, _ body: [String: Any]) -> Answer {
        let live = groups[g].rows[i].live
        if method == "PUT" {
            guard groups[g].rows[i].seen else { return .refused(409, "The date is not published yet") }
            guard body["lead"] as? String == "tap" || live == nil || live!.signIn == token else { return .refused(412, "Someone else leads this date now") }
            groups[g].rows[i].live = Live(person: person, signIn: token, run: body["run"] as? String)
        } else if live?.signIn == token {
            guard !knowsRuns || run == nil || run == live?.run else {
                isSkipped = true
                return .done
            }
            groups[g].rows[i].live = nil
            endedRuns.append((person, asked: run, ended: live!.run))
        }
        return .done
    }

    // MARK: Who is in the group

    /// Dana takes a person out of the group; their phone hears so from the list of its groups. That ends the group's invites, and Dana makes a
    /// new one.
    package func remove(_ person: String, from g: Int) {
        letGo(person, g)
        groups[g].invites = []
        groups[g].code = makeInvite(role: "member", in: g).code
        note("remove", person, in: g, with: ["code": groups[g].code])
    }

    /// The app's owner blocks a group: its members keep it on their list and may leave it, and nothing else in it answers.
    package func setBlocked(_ blocked: Bool, _ g: Int) {
        guard groups[g].isBlocked != blocked else { return }
        changes += 1
        groups[g].isBlocked = blocked
        note("block", "the owner", in: g, with: ["blocked": blocked])
    }

    /// The groups the phone lists are the server's: it has read the list, or joined one, since the person last joined or left one.
    package func isGroupListRead(on phone: String, of person: String) -> Bool {
        readOwn[phone]?["groups", default: -1] ?? -1 >= mine[person, default: Own()].groupsChanged
    }

    package static func name(of id: String) -> String? { people.first { $0.value == id }?.key }
}

extension Row {
    fileprivate mutating func list(_ parts: [String]) {
        self.parts = parts
        for name in words.keys { words[name] = false }
        for part in parts { words["part:\(part.lowercased())"] = true }
    }
}
