import Foundation

/// A person's settings on one song: what the server holds of each, by its name in a save, and the count at which one last changed.
package struct Settings {
    package var values: [String: AnyHashable] = [:]
    /// Whether the person ever turned lyrics only on or off.
    var choseLyricsOnly = false
    package var changed = 0
}

/// A typed note or a drawing on a group's song. The orders share none: what the team reads of a shared one is rule R19's (../R19Cases).
package struct Note {
    package let id: String, group: Int, song: String, author: String, section: Int, line: Int
    /// The song's place in a setlist, while the note stands on one.
    package var place: String?
    /// The place a waiting edit took from it: a member finds the note there until the edit is published or its date goes.
    var kept: String?
    package var body: String, gone = false, changed: Int
}

/// A save the server took of one thing a person keeps for themselves, with what it held before and after.
package struct OwnSave {
    package let phone: String, person: String, song: String, thing: Thing, before: AnyHashable?, after: AnyHashable?
    /// Whether its phone heard the answer.
    package internal(set) var isHeard = false

    package enum Thing: Hashable {
        case setting(String)
        case note(section: Int, line: Int)
        /// In one key and capo, as the drawing's body names them.
        case drawing(key: String, capo: Int)
        case songbook
    }
}

extension Note {
    package var thing: OwnSave.Thing {
        let drawing = (try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])?["ink"] as? [String: Any]
        return drawing.map { .drawing(key: $0["key"] as! String, capo: $0["capo"] as! Int) } ?? .note(section: section, line: line)
    }
}

/// What the backend does with these (its `SongPrefRoutes.swift` and the notes of `ChurchDataRoutes.swift`).
extension Server {
    private static let untouched: [String: AnyHashable] = [
        "capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "showDiagrams": false,
        "chordMarks": [AnyHashable](), "addedChords": [AnyHashable](),
    ]

    func setShowsSongbook(_ on: Bool, of person: String, on phone: String) {
        ownTaken.append(OwnSave(phone: phone, person: person, song: "", thing: .songbook, before: showsSongbook[person]?.on, after: on))
        if showsSongbook[person]?.on != on { showsSongbook[person] = (on, counted()) }
    }

    /// One row for each person and song. A save changes the settings it names and no other; one it names without a value takes its default.
    func save(_ body: [String: Any], onSong song: String, of person: String, on phone: String) -> [String: Any] {
        var row = settings[person]?[song] ?? Settings(values: Self.untouched)
        let names = body["changed"] as! [String]
        for name in names {
            // A cleared progress mark is kept as empty, so it reaches the person's other phones; one never sent is left out.
            let value = body[name] as? AnyHashable ?? (name == "progress" ? "" : Self.untouched[name])
            ownTaken.append(OwnSave(phone: phone, person: person, song: song, thing: .setting(name), before: row.values[name], after: value))
            row.values[name] = value
            if name == "lyricsOnly" { row.choseLyricsOnly = body[name] != nil }
        }
        if !names.isEmpty || settings[person]?[song] == nil {
            row.changed = counted()
            settings[person, default: [:]][song] = row
        }
        return json(row, of: song)
    }

    private func json(_ row: Settings, of song: String) -> [String: Any] {
        let isOn = row.values["lyricsOnly"] == AnyHashable(true)
        let rest: [String: Any] = ["songID": song, "lyricsOnlyChosen": isOn || row.choseLyricsOnly, "updatedAt": Self.iso(row.changed)]
        return row.values.mapValues(\.base).merging(rest) { $1 }
    }

    func settingsJSON(of person: String, after: Int, where isAsked: (String) -> Bool) -> [[String: Any]] {
        (settings[person] ?? [:]).filter { $0.value.changed > after && isAsked($0.key) }.sorted { $0.key < $1.key }.map { json($0.value, of: $0.key) }
    }

    func saveOwn(_ method: String, _ path: [String], _ g: Int, _ person: String, on phone: String, _ body: [String: Any]) -> Answer {
        func take(_ note: Note, from before: String?, to after: String?) {
            ownTaken.append(OwnSave(phone: phone, person: person, song: note.song, thing: note.thing, before: before, after: after))
        }
        precondition(body["shared"] as? Bool != true, "no order shares a note")
        if path[0] == "notes" {
            guard let i = notes.firstIndex(where: { $0.id == path[1] && $0.author == person && $0.group == g && !$0.gone }) else { return .refused(404) }
            let before = notes[i].body
            notes[i].changed = counted()
            if method == "DELETE" {
                notes[i].gone = true
                take(notes[i], from: before, to: nil)
                return .done
            }
            notes[i].body = body["body"] as? String ?? before
            take(notes[i], from: before, to: notes[i].body)
            return Answer(body: json(notes[i], for: person))
        }
        let song = path[1]
        guard index(.song, song, g) != nil else {
            if !groups[g].rows.contains(where: { $0.id == song }) { strays.append("\(method) \(path.joined(separator: "/")) in \(groups[g].name)") }
            return .refused(404)
        }
        if path.last == "prefs" { return Answer(body: save(body, onSong: song, of: person, on: phone)) }
        let place = body["lineupSongID"] as? String
        if let place {
            // A leader's note may stand on a song members do not read yet; a member's only where they read it and the song still is.
            let isThere = groups[g].rows.contains { row in
                !row.gone && row.setlist.songs.contains { $0.id == place && $0.songID == song }
                    && (groups[g].leads(person) || row.seen && reads(row, g, person).songs.contains { $0.id == place })
            }
            guard isThere else { return .refused(404) }
        }
        let note = Note(
            id: nextID(), group: g, song: song, author: person, section: body["sectionIndex"] as? Int ?? 0, line: body["lineIndex"] as? Int ?? 0,
            place: place, body: body["body"] as! String, changed: counted())
        notes.append(note)
        take(note, from: nil, to: note.body)
        return Answer(body: json(note, for: person))
    }

    /// The notes on the songs a save took off the setlist go to the song alone, at the time of the save. A place that has another song by now
    /// is one of those. Members find theirs where they were while they read the copy.
    func detachNotes(offSongsOf before: Row, _ i: Int, _ g: Int) {
        let row = groups[g].rows[i]
        for song in before.setlist.songs where !row.setlist.songs.contains(where: { $0.id == song.id && $0.songID == song.songID }) {
            for n in notes.indices where notes[n].place == song.id {
                if row.copy?.songs.contains(where: { $0.id == song.id }) == true { notes[n].kept = song.id }
                (notes[n].place, notes[n].changed) = (nil, changes)
            }
        }
    }

    /// Everybody reads their own notes, and a removal without its words.
    func notesJSON(of person: String, in g: Int, after: Int) -> [[String: Any]] {
        notes.filter { $0.author == person && $0.group == g && $0.changed > after }.map { json($0, for: person) }
    }
    func notesJSON(of person: String, in g: Int, on song: String) -> [[String: Any]] {
        notes.filter { $0.author == person && $0.group == g && $0.song == song && !$0.gone }.map { json($0, for: person) }
    }
    private func json(_ note: Note, for reader: String) -> [String: Any] {
        var json: [String: Any] = [
            "id": note.id, "songID": note.song, "sectionIndex": note.section, "lineIndex": note.line, "body": note.gone ? "" : note.body, "shared": false,
            "updatedAt": Self.iso(note.changed),
        ]
        json["lineupSongID"] = note.gone || groups[note.group].leads(reader) ? note.place : note.kept ?? note.place
        if note.gone { json["deletedAt"] = Self.iso(note.changed) } else { json["authorID"] = Self.people[note.author] }
        return json
    }
}
