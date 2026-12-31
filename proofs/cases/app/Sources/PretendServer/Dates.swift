import Foundation

/// Saves of a date, its setlist, its parts and the ready marks on it.
extension Server {
    func saveDate(_ method: String, _ path: [String], _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        let leads = groups[g].leads(person)
        // PUT sundays/{date}/songs/{song}/tempo and the ready marks are everybody's; the rest is a leader's.
        let verb = path.count > 2 ? path.last! : ""
        let isReady = verb == "ready" || path.count > 3 && path[2] == "ready"
        guard leads || verb == "tempo" || isReady else { return .notALeader }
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
        let isOneSong = verb == "tempo" || verb == "key"
        if isTakenBefore, !isOneSong { return answer(i, g, for: person) }
        switch (method, verb) {
        case ("DELETE", ""):
            change(i, in: g, by: person) {
                $0.gone = true
                ($0.setlist, $0.copy, $0.roles) = (Setlist(), nil, [])
            }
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
                (Self.people.first { $0.value == role["userID"] as? String }?.key ?? "", role["roleName"] as! String)
            }
            guard roles.allSatisfy({ groups[g].member($0.0) != nil }) else { return .refused(404, "Someone on this list is not in the group") }
            change(i, in: g, by: person) { $0.roles = roles }
        case ("POST", "publish"):
            change(i, in: g, by: person, part: .publish) { ($0.copy, $0.seen) = (nil, true) }
        case ("PUT", "tempo"), ("PUT", "key"):
            guard reads(row, g, person).songs.contains(where: { $0.id == path[3] }) else { return .refused(404) }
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
            let songs = reads(groups[g].rows[i], g, person).songs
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

    private func saveSetlist(_ i: Int, _ g: Int, _ person: String, _ body: [String: Any]) -> Answer {
        let old = groups[g].rows[i].setlist.songs
        var songs: [SetSong] = []
        for sent in body["songs"] as! [[String: Any]] {
            guard let at = index(.song, sent["songID"] as! String, g) else { return .refused(404) }
            let id = sent["id"] as? String
            guard id == nil || old.contains(where: { $0.id == id }) && !songs.contains(where: { $0.id == id }) else { return .refused(404) }
            let words = groups[g].rows[at].words
            songs.append(
                SetSong(
                    id: id ?? nextID(), songID: groups[g].rows[at].id, set: sent["setIndex"] as? Int ?? 0,
                    key: sent["key"] as? String ?? words["key"] as! String,
                    tempo: sent["tempo"] as? Int ?? words["tempo"] as? Int, time: sent["timeSignature"] as? String ?? words["timeSignature"] as! String,
                    notes: sent["notes"] as? String ?? ""))
        }
        change(i, in: g, by: person, part: .songs) {
            var edited = $0.setlist
            edited.songs = songs
            if body["keepPublished"] as? Bool == true { $0.setlist = edited } else { $0.edit(to: edited) }
        }
        return answer(i, g, for: person)
    }
}

extension Row {
    /// A leader changed the setlist: members go on reading it as it was last published. One never published has no such copy.
    fileprivate mutating func edit(to edited: Setlist) {
        if edited != setlist, seen { copy = copy ?? setlist }
        setlist = edited
    }
}
