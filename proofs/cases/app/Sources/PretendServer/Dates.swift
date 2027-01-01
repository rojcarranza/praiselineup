import Foundation

/// Saves of a date, its setlist, its parts and the ready marks on it.
extension Server {
    func saveDate(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        let leads = groups[g].leads(person)
        // PUT sundays/{date}/songs/{song}/tempo, the ready marks and can't make it are everybody's; the rest is a leader's.
        let verb = path.count > 2 ? path.last! : ""
        let isReady = verb == "ready" || path.count > 3 && path[2] == "ready"
        guard leads || verb == "tempo" || verb == "unavailable" || isReady else { return .notALeader }
        if method == "POST", path.count == 1 {
            var words: Words = ["place": "", "kind": "service", "sets": [AnyHashable]()]
            for name in ["serviceAt", "place", "kind", "sets"] { if let value = body[name] as? AnyHashable { words[name] = value } }
            let i =
                made(.date, body, g)
                ?? add(.date, words, in: g, by: person, key: body["clientID"] as? String) {
                    $0.setlist = Setlist(scriptNote: body["scriptNote"] as? String ?? "", link: body["notes"] as? String ?? "")
                }
            return answer(i, g, for: person)
        }
        guard let i = index(.date, path[1], g), leads || groups[g].rows[i].seen else { return .refused(404) }
        let row = groups[g].rows[i]
        if verb == "unavailable" { return saveCantMake(method, i, g, person) }
        let isOneSong = verb == "tempo" || verb == "key"
        isSkipped = isTakenBefore
        if isTakenBefore, !isOneSong { return answer(i, g, for: person) }
        switch (method, verb) {
        case ("DELETE", ""):
            change(i, in: g, by: person) {
                $0.gone = true
                ($0.setlist.songs, $0.roles) = ([], [])
            }
            takeMarks(offSongsOf: row, i, g)
            detachNotes(offSongsOf: row, i, g)
            releaseKept(row, g)
            return .done
        case ("PATCH", ""):
            change(i, in: g, by: person) {
                for name in ["serviceAt", "place", "kind", "sets"] { if let value = body[name] as? AnyHashable { $0.words[name] = value } }
                var edited = $0.setlist
                edited.scriptNote = body["scriptNote"] as? String ?? edited.scriptNote
                edited.link = body["notes"] as? String ?? edited.link
                $0.edit(to: edited)
                let sets = ($0.words["sets"] as? [AnyHashable])?.count ?? 0
                for s in $0.setlist.songs.indices { $0.setlist.songs[s].set = min($0.setlist.songs[s].set, max(sets, 1) - 1) }
            }
        case ("PUT", "songs"): return saveSetlist(i, g, person, body)
        case ("PUT", "roles"):
            let roles = (body["roles"] as! [[String: Any]]).map { role in
                ((role["userID"] as? String).map { Self.name(of: $0) ?? "" } ?? role["personID"] as? String ?? "", role["roleName"] as! String)
            }
            guard !groups[g].guests.contains(where: { guest in guest.member != nil && !guest.gone && roles.contains { $0.0 == guest.id } }) else {
                return .refused(400, "That person is linked to a member; assign the member")
            }
            guard roles.allSatisfy({ groups[g].serves($0.0) }) else { return .refused(404, "Someone on this list is not in the group") }
            change(i, in: g, by: person) { $0.roles = roles }
        case ("POST", "publish"):
            change(i, in: g, by: person, part: .publish) { ($0.copy, $0.seen) = (nil, true) }
            showMarks(on: row, g)
            releaseKept(row, g)
        case ("PUT", "tempo"), ("PUT", "key"):
            // A leader still changes a song that a waiting edit took out: members go on reading it.
            let readable = leads ? row.setlist.songs + (row.copy?.songs ?? []) : reads(row, g, person).songs
            guard readable.contains(where: { $0.id == path[3] }) else { return .refused(404) }
            // It goes to the team at once: into the setlist and into the copy members read, and publishes nothing.
            func saved(_ songs: inout [SetSong]) {
                for s in songs.indices where songs[s].id == path[3] {
                    if verb == "tempo" { songs[s].tempo = (body["tempo"] as! Int) } else { songs[s].key = body["key"] as! String }
                }
            }
            if !isTakenBefore {
                change(i, in: g, by: person) {
                    saved(&$0.setlist.songs)
                    if $0.copy != nil { saved(&$0.copy!.songs) }
                }
            }
            let now = groups[g].rows[i]
            let setlists = [reads(now, g, person).songs, now.setlist.songs, now.copy?.songs ?? []]
            let songs = setlists.first { $0.contains { $0.id == path[3] } }!
            let at = songs.firstIndex { $0.id == path[3] }!
            return Answer(body: songJSON(songs[at], at: at))
        case (_, _) where isReady:
            let song = verb == "ready" ? path[3] : verb
            guard row.setlist.songs.contains(where: { $0.id == song }), reads(row, g, person).songs.contains(where: { $0.id == song }) else {
                return .refused(404)
            }
            markReady(method == "PUT", song, of: person, in: g)
            return .done
        default: fatalError("the pretend server has no answer to \(method) \(path)")
        }
        return answer(i, g, for: person)
    }

    /// Half steps above C, and "m" in a minor key; nil for text that names no key.
    private static func sound(_ key: String) -> String? {
        guard let name = key.wholeMatch(of: /([A-G])([#♯b♭]?)(m?)/) else { return nil }
        let naturals: [Substring: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        let mark = name.2.isEmpty ? 0 : "#♯".contains(name.2) ? 1 : -1
        return "\((naturals[name.1]! + mark + 12) % 12)\(name.3)"
    }

    private func saveSetlist(_ i: Int, _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        let old = groups[g].rows[i].setlist.songs
        var songs: [SetSong] = []
        for sent in body["songs"] as! [[String: Any]] {
            guard let at = index(.song, sent["songID"] as! String, g) else { return .refused(404) }
            let id = sent["id"] as? String
            guard id == nil || old.contains(where: { $0.id == id }) && !songs.contains(where: { $0.id == id }) else { return .refused(404) }
            let words = groups[g].rows[at].words
            var key = sent["key"] as? String ?? words["key"] as! String
            // A key sent under another of its names, such as E♭ for Eb, is no change.
            if let stored = old.first(where: { $0.id == id })?.key, let was = Self.sound(stored), was == Self.sound(key) { key = stored }
            songs.append(
                SetSong(
                    id: id ?? nextID(), songID: groups[g].rows[at].id, set: sent["setIndex"] as? Int ?? 0, key: key,
                    tempo: sent["tempo"] as? Int ?? words["tempo"] as? Int, time: sent["timeSignature"] as? String ?? words["timeSignature"] as! String,
                    notes: sent["notes"] as? String ?? ""))
        }
        let sets = (groups[g].rows[i].words["sets"] as? [AnyHashable])?.count ?? 0
        guard songs.allSatisfy({ (0..<max(sets, 1)).contains($0.set) }) else { return .refused(400, "A song's set is one of the date's sets") }
        let before = groups[g].rows[i]
        change(i, in: g, by: person, part: .songs) {
            var edited = $0.setlist
            edited.songs = songs
            if body["keepPublished"] as? Bool == true { $0.setlist = edited } else { $0.edit(to: edited) }
        }
        takeMarks(offSongsOf: before, i, g)
        detachNotes(offSongsOf: before, i, g)
        return answer(i, g, for: person)
    }
}

extension Row {
    /// Whether members have not been shown this song of the setlist yet.
    func hides(_ song: String) -> Bool { !seen || copy.map { !$0.songs.contains { $0.id == song } } ?? false }

    /// A leader changed the setlist: members go on reading it as it was last published. One never published has no such copy.
    fileprivate mutating func edit(to edited: Setlist) {
        if edited != setlist, seen { copy = copy ?? setlist }
        setlist = edited
    }
}
