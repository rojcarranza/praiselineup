import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

/// One church's server with one date, written from the backend's own rules for a setlist (its technical specification, "an edited
/// setlist returns to draft"): what counts as an edit, the copy members read while one waits, and saves for the team that go into both.
/// It moves its clock one second for each change, so a phone that asks for what changed since its last read misses exactly what it holds.
@MainActor
final class SetlistServer {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    /// A second group, which has nothing in it.
    static let band = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
    static let date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    static let songs = [
        "Holy": "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", "Grace": "0B8E3D53-5C0B-4F0E-9E0B-0B0C7C3E8A11", "Worthy": "6F1D1F3E-93E7-4C5B-8B43-2F6F5E4A7C22",
    ]
    static let people = [
        "anna": (id: "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", role: "church_admin"), "ben": (id: "5D0C5F0A-7A44-4B8B-9A35-5E9E2B0E6F33", role: "leader"),
        "ruth": (id: "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", role: "member"),
    ]
    static var now = SetlistServer()

    struct Row: Equatable {
        var id: String, songID: String, set = 0, key = "G", tempo = 90, time = "4/4", notes = ""
        /// The chords the chart shows in that key, filled in only where a setlist is read.
        var chords = ""
    }
    /// What of a date an edit changes and a publish shows.
    struct Setlist: Equatable {
        var rows: [Row], scriptNote = "", link = "", sets: [[String: AnyHashable]] = []

        /// As it is played: the server holds a key as it was sent, B♭ or Bb, and counts one as a change of the other.
        var played: Setlist {
            var played = self
            for i in rows.indices { played.rows[i].key = KeyNames.normalized(rows[i].key) }
            return played
        }
    }

    /// The songs as a leader's edit in the library leaves them. No date is touched by it.
    private var library = SetlistServer.songs.mapValues {
        (id: $0, chart: "[G]la [C]la [D]la", key: "G", tempo: 90, time: "4/4", version: 1, changedAt: 1, deleted: false)
    }

    private(set) var setlist = Setlist(rows: [Row(id: UUID().uuidString, songID: songs["Holy"]!)])
    /// The setlist members read while an edit waits; nil while it is published.
    private(set) var copy: Setlist?
    private var ready: [(row: String, user: String, on: Bool, at: Int)] = []
    private(set) var place = ""
    /// Whether a leader ever published the date; members do not see one that never was.
    private var seen: Bool
    private var clock = 1, dateChangedAt = 1
    var bandMembers: Set<String> = []
    /// People the server refuses a leader's change of, as after they lost the role.
    var refuses: Set<String> = []
    /// People a leader took out of the church: the server has no such group for them.
    var out: Set<String> = []
    /// The next request whose name ends so is refused for what it says, as a note that is too long is.
    var refusesNext: String?

    /// The keys of the changes to the date the server took.
    private var saveKeys: Set<String> = []

    /// Whether Holy is a song of the licensed catalog, which no answer about the group carries and only the owner changes.
    private let catalog: Bool
    /// How far each correction moved the name of the catalog song's key, by the version of the song it made.
    private var corrections: [(version: Int, steps: Int)] = []
    /// Each person's own settings on a song, as their phones sent them.
    private var prefs: [String: (songID: String, body: [String: Any], at: Int)] = [:]

    init(published: Bool = true, catalog: Bool = false) {
        seen = published
        self.catalog = catalog
    }

    /// The owner gives the catalog song's key another name ("keyname"), or another key with its chords ("songkey"). A corrected name goes to
    /// every key that counts from it in the same save: the date's, the one in the copy members read, and each person's own.
    func ownerSaves(_ change: [String]) {
        guard catalog, let old = library["Holy"] else { fatalError("the owner changes only a catalog song") }
        clock += 1
        library["Holy"]!.key = change[1]
        library["Holy"]!.changedAt = clock
        library["Holy"]!.version += 1
        let steps = KeyNames.index(of: change[1]) - KeyNames.index(of: old.key)
        guard change[0] == "keyname" else {
            let moved = Transposition(from: KeyNames.note(old.key), to: KeyNames.note(change[1]))
            library["Holy"]!.chart = ChordPro.write(ChordPro.transposed(ChordPro.parse(old.chart), by: moved))
            return
        }
        corrections.append((library["Holy"]!.version, steps))
        func corrected(_ key: String) -> String { KeyNames.chordPro(KeyNames.corrected(key, by: steps, in: change[1])) }
        for i in setlist.rows.indices where setlist.rows[i].songID == old.id { setlist.rows[i].key = corrected(setlist.rows[i].key) }
        for i in (copy?.rows ?? []).indices where copy!.rows[i].songID == old.id { copy!.rows[i].key = corrected(copy!.rows[i].key) }
        for (person, pref) in prefs where pref.songID == old.id {
            guard let key = pref.body["viewKey"] as? String else { continue }
            prefs[person]!.body["viewKey"] = corrected(key)
            prefs[person]!.at = clock
        }
        if (setlist.rows + (copy?.rows ?? [])).contains(where: { $0.songID == old.id }) { dateChangedAt = clock }
    }

    /// A sent key as the server keeps it: one that says which version of the catalog song it counts from is moved by every correction since.
    private func taken(_ key: String, on songID: String, from version: Int?) -> String {
        guard catalog, let version, songID == library["Holy"]!.id else { return key }
        let since = corrections.filter { $0.version > version }
        return since.isEmpty ? key : KeyNames.chordPro(KeyNames.corrected(key, by: since.map(\.steps).reduce(0, +), in: library["Holy"]!.key))
    }

    /// The key a person chose for themselves on Holy and the chords it makes of the chart; nil when they chose none.
    func own(of person: String) -> String? {
        guard let key = prefs[person]?.body["viewKey"] as? String else { return nil }
        let song = library["Holy"]!
        return Self.own(key, on: song.chart, in: song.key)
    }

    static func own(_ key: String, on chart: String, in songKey: String) -> String {
        let moved = Transposition(from: KeyNames.note(songKey), to: KeyNames.note(key))
        return "\(KeyNames.chordPro(key)) plays \(chords(ChordPro.write(ChordPro.transposed(ChordPro.parse(chart), by: moved))))"
    }

    /// The setlist this person reads; nil when the server shows them no such date.
    func reads(_ person: String) -> Setlist? {
        guard Self.people[person]!.role == "member" else { return shown(setlist) }
        return seen ? shown(copy ?? setlist) : nil
    }

    /// The setlist with each song's chart moved from the song's key to the date's. A key of the other mode reads as a phone names it, in the
    /// song's; any other stays as the server holds it, which a sent "B♭" must reach as "Bb".
    private func shown(_ setlist: Setlist) -> Setlist {
        var shown = setlist
        for i in shown.rows.indices {
            let song = library.values.first { $0.id == shown.rows[i].songID }!
            if KeyNames.isMinor(song.key) != KeyNames.isMinor(shown.rows[i].key) { shown.rows[i].key = KeyNames.inMode(shown.rows[i].key, of: song.key) }
            let moved = Transposition(from: KeyNames.note(song.key), to: KeyNames.note(shown.rows[i].key))
            shown.rows[i].chords = Self.chords(ChordPro.write(ChordPro.transposed(ChordPro.parse(song.chart), by: moved)))
        }
        return shown
    }

    /// The chords of a chart in the order it writes them.
    static func chords(_ chart: String) -> String {
        chart.matches(of: /\[([^\]]+)\]/).map { String($0.output.1) }.joined(separator: " ")
    }

    /// How far the setlist is, for this person.
    func phase(for person: String) -> SetlistPhase {
        if seen, copy == nil || Self.people[person]!.role == "member" { return .published }
        return seen ? .editWaiting : setlist.rows.isEmpty ? .none : .draft
    }

    private static func iso(_ second: Int) -> String { APIClient.iso(Date(timeIntervalSince1970: 1_793_357_760 + Double(second))) }

    /// A leader changed the setlist: members go on reading it as it was last published. One never published has no such copy.
    private func edited() { if seen { copy = copy ?? setlist } }

    private func touch() {
        clock += 1
        dateChangedAt = clock
    }

    private func dto(_ row: Row, at position: Int) -> [String: Any] {
        [
            "id": row.id, "songID": row.songID, "position": position, "setIndex": row.set, "key": row.key, "tempo": row.tempo, "timeSignature": row.time,
            "notes": row.notes, "links": [String](), "arrangement": [String](),
        ]
    }

    private func dateDTO(for person: String) -> [String: Any]? {
        guard let reads = reads(person) else { return nil }
        var dto: [String: Any] = [
            "id": Self.date, "teamID": Self.team, "title": "", "serviceAt": "2036-11-08T09:00:00Z",
            "notes": reads.link, "scriptNote": reads.scriptNote, "kind": "gig", "place": place, "sets": reads.sets, "roles": [Any](),
            "songs": reads.rows.enumerated().map { dto($1, at: $0) }, "updatedAt": Self.iso(dateChangedAt),
        ]
        if seen { dto["firstPublishedAt"] = "2026-10-30T10:56:00Z" }
        if phase(for: person) == .published { dto["publishedAt"] = "2026-10-30T10:56:00Z" }
        return dto
    }

    private func songDTO(_ title: String) -> [String: Any] {
        let song = library[title]!
        var dto: [String: Any] = [
            "id": song.id, "title": title, "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
            "chordpro": song.chart, "key": song.key, "tempo": song.tempo, "timeSignature": song.time, "stageNote": "", "feel": "",
            "countIn": true, "starter": false, "archived": false, "version": song.version,
        ]
        if catalog, title == "Holy" { dto["licensor"] = "PraiseCharts" }
        if song.deleted { dto["deletedAt"] = "2026-10-30T10:57:00Z" }
        return dto
    }

    private func own(_ songID: String) -> (key: String, tempo: Int, time: String) {
        let song = library.values.first { $0.id == songID }!
        return (song.key, song.tempo, song.time)
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!.id, "displayName": name, "ageConfirmed16": true] }

    /// The status and answer of one request of `person`'s phone. A change of the date that the server took before, by its key, changes nothing
    /// and is answered with what the date says now, whatever it names. A refused one is not known.
    func answer(_ request: String, since: String?, saveKey: String?, from person: String, _ body: [String: Any]) -> (Int, Any) {
        if out.contains(person), request.contains(Self.church) { return (404, ["reason": "Not Found"]) }
        let words = request.split(separator: "/").map(String.init)
        let changesDate = !request.hasPrefix("GET ") && request.contains("/sundays/\(Self.date)") && !request.contains("/ready")
        guard changesDate, !refuses.contains(person) else { return take(request, since: since, from: person, body) }
        guard let saveKey else { fatalError("\(request) says no key") }
        if saveKeys.contains(saveKey) {
            guard ["tempo", "key"].contains(words.last!) else { return (200, dateDTO(for: person)!) }
            return setlist.rows.firstIndex { $0.id == words[5] }.map { (200, dto(setlist.rows[$0], at: $0)) } ?? (404, [:])
        }
        let answer = take(request, since: since, from: person, body)
        if answer.0 == 200 { saveKeys.insert(saveKey) }
        return answer
    }

    private func take(_ request: String, since: String?, from person: String, _ body: [String: Any]) -> (Int, Any) {
        let church = "churches/\(Self.church)"
        let date = "\(church)/sundays/\(Self.date)"
        let leaderOnly = !request.hasPrefix("GET ") && !request.contains("/ready") && !request.hasPrefix("POST auth") && !request.contains("/prefs")
        if refuses.contains(person), leaderOnly { return (403, ["reason": "Only leaders can do this"]) }
        if let refused = refusesNext, request.hasSuffix(refused) {
            refusesNext = nil
            return (422, ["reason": "Not like this"])
        }
        let words = request.split(separator: "/").map(String.init)
        switch request {
        case "POST auth/test": return (200, ["user": user(body["appleUserID"] as! String), "token": body["appleUserID"]!])
        case "GET me": return (200, user(person))
        case "GET churches":
            let church = ["id": Self.church, "name": "Church", "role": Self.people[person]!.role, "country": "NL"]
            let band = ["id": Self.band, "name": "Band", "role": "member", "country": "", "kind": "band"]
            return (200, (out.contains(person) ? [] : [church]) + (bandMembers.contains(person) ? [band] : []))
        case "GET churches/\(Self.band)/changes":
            return (200, ["serverTime": Self.iso(clock), "songs": [Any](), "sundays": [Any](), "prefs": [Any](), "readyMarks": [Any]()] as [String: Any])
        case "GET churches/\(Self.band)/members", "GET churches/\(Self.band)/teams", "GET churches/\(Self.band)/sundays": return (200, [Any]())
        case "GET \(church)/members":
            return (200, Self.people.map { ["userID": $1.id, "displayName": $0, "role": $1.role, "teamIDs": [Self.team]] as [String: Any] })
        case "GET \(church)/teams":
            return (200, [["id": Self.team, "name": "Band", "archived": false, "memberIDs": Self.people.values.map(\.id)] as [String: Any]])
        case "GET \(church)/changes":
            func changed(_ at: Int) -> Bool { since.map { Self.iso(at) > $0 } ?? true }
            let songs = library.keys.sorted().filter { changed(library[$0]!.changedAt) && !(catalog && $0 == "Holy") }.map(songDTO)
            let settings = prefs[person].flatMap { changed($0.at) ? [$0.body] : nil } ?? []
            let marks = ready.filter { changed($0.at) }.map { ["lineupSongID": $0.row, "userID": $0.user, "ready": $0.on] as [String: Any] }
            return (
                200,
                [
                    "serverTime": Self.iso(clock), "songs": songs, "sundays": changed(dateChangedAt) ? [dateDTO(for: person)].compactMap(\.self) : [],
                    "prefs": settings, "notes": [Any](), "readyMarks": marks,
                ] as [String: Any]
            )
        case _ where request.hasPrefix("DELETE \(church)/songs/") && words.count == 4:
            guard let title = library.first(where: { $0.value.id == words[3] && !$0.value.deleted })?.key else { return (404, [:]) }
            guard !(setlist.rows + (copy?.rows ?? [])).contains(where: { $0.songID == words[3] }) else {
                return (409, ["reason": "This song is in a lineup"])
            }
            clock += 1
            library[title]!.deleted = true
            library[title]!.changedAt = clock
            return (204, [:])
        case _ where request.hasPrefix("GET \(church)/songs/") && words.count == 4:
            guard let title = library.first(where: { $0.value.id == words[3] && !$0.value.deleted })?.key else { return (404, [:]) }
            return (200, songDTO(title))
        case _ where request.hasPrefix("PUT \(church)/songs/") && words.count == 4:
            guard let title = library.first(where: { $0.value.id == words[3] })?.key else { return (404, [:]) }
            guard body["baseVersion"] as? Int == library[title]!.version else {
                return (409, ["message": "The song changed on the server", "server": songDTO(title)])
            }
            clock += 1
            library[title]!.chart = body["chordpro"] as! String
            library[title]!.key = body["key"] as! String
            library[title]!.tempo = body["tempo"] as! Int
            library[title]!.time = body["timeSignature"] as! String
            library[title]!.version += 1
            library[title]!.changedAt = clock
            return (200, songDTO(title))
        case _ where request.hasSuffix("/prefs"):
            clock += 1
            var body = body
            body["viewKey"] = (body["viewKey"] as? String).map { taken($0, on: words[3], from: body["songVersion"] as? Int) }
            let settings = ["capo": 0, "lyricsOnly": false, "fitOn": true, "columns": "auto", "showNotes": true, "songID": words[3]].merging(body) { $1 }
            prefs[person] = (words[3], settings, clock)
            return (200, settings)
        case "GET \(church)/catalog-songs" where catalog: return (200, [songDTO("Holy")])
        case "GET \(church)/sundays": return (200, [dateDTO(for: person)].compactMap(\.self))
        case "GET \(date)": return dateDTO(for: person).map { (200, $0) } ?? (404, [:])
        case "PATCH \(date)":
            let note = body["scriptNote"] as? String ?? setlist.scriptNote
            let link = body["notes"] as? String ?? setlist.link
            if note != setlist.scriptNote || link != setlist.link { edited() }
            (setlist.scriptNote, setlist.link) = (note, link)
            if let sets = body["sets"] as? [[String: AnyHashable]] { setlist.sets = sets }
            place = body["place"] as? String ?? place
            for i in setlist.rows.indices { setlist.rows[i].set = min(setlist.rows[i].set, max(setlist.sets.count, 1) - 1) }
            touch()
            return (200, dateDTO(for: person)!)
        case "PUT \(date)/songs":
            let sent = body["songs"] as! [[String: Any]]
            guard sent.allSatisfy({ row in library.values.contains { $0.id == row["songID"] as? String && !$0.deleted } }) else { return (404, [:]) }
            guard sent.allSatisfy({ row in (row["id"] as? String).map { id in setlist.rows.contains { $0.id == id } } ?? true }) else { return (404, [:]) }
            guard sent.allSatisfy({ ($0["setIndex"] as? Int ?? 0) < max(setlist.sets.count, 1) }) else {
                return (400, ["reason": "A song's set is one of the date's sets"])
            }
            let rows = sent.map { row in
                Row(
                    id: row["id"] as? String ?? UUID().uuidString, songID: row["songID"] as! String, set: row["setIndex"] as? Int ?? 0,
                    key: (row["key"] as? String).map { taken($0, on: row["songID"] as! String, from: row["songVersion"] as? Int) }
                        ?? own(row["songID"] as! String).key,
                    tempo: row["tempo"] as? Int ?? own(row["songID"] as! String).tempo,
                    time: row["timeSignature"] as? String ?? own(row["songID"] as! String).time, notes: row["notes"] as? String ?? "")
            }
            if rows != setlist.rows, body["keepPublished"] as? Bool != true { edited() }
            setlist.rows = rows
            touch()
            return (200, dateDTO(for: person)!)
        case "POST \(date)/publish":
            copy = nil
            seen = true
            touch()
            return (200, dateDTO(for: person)!)
        case _ where request.hasPrefix("PUT \(date)/songs/") && ["tempo", "key"].contains(words.last!):
            if let key = body["key"] as? String, key.wholeMatch(of: /[A-G][#b]?m?/) == nil {
                return (400, ["reason": "Give the key as a note name, like E or Bbm"])
            }
            func save(_ rows: inout [Row]) {
                for i in rows.indices where rows[i].id == words[5] {
                    if words.last == "tempo" {
                        rows[i].tempo = body["tempo"] as! Int
                    } else {
                        let key = (body["key"] as? String).map { taken($0, on: rows[i].songID, from: body["songVersion"] as? Int) }
                        rows[i].key = key ?? own(rows[i].songID).key
                    }
                }
            }
            save(&setlist.rows)
            if copy != nil { save(&copy!.rows) }
            guard let at = setlist.rows.firstIndex(where: { $0.id == words[5] }) else { return (404, [:]) }
            touch()
            return (200, dto(setlist.rows[at], at: at))
        case _ where request.contains("/ready"):
            let row = words.last == "ready" ? words[5] : words.last!
            guard setlist.rows.contains(where: { $0.id == row }) else { return (404, [:]) }
            clock += 1
            ready.append((row, Self.people[person]!.id, request.hasPrefix("PUT"), clock))
            return (204, [:])
        case "POST \(church)/invites":
            return (200, ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any])
        case "GET \(church)/invites", "GET \(church)/teams/\(Self.team)/posts", "GET \(church)/events", "GET starter-songs", "GET blocks":
            return (200, [Any]())
        default:
            // A change with no answer here would be dropped by the phone, and its case would check nothing.
            guard request.hasPrefix("GET ") else { fatalError("no answer for \(request)") }
            return (404, [:])
        }
    }
}

/// Carries the phones' requests to `SetlistServer.now`; nothing leaves the Mac. A case can cut a phone off, lose one answer, or change
/// something on a phone after the server took a request and before the phone hears so.
final class SetlistServerLink: URLProtocol {
    @MainActor static var offline: Set<String> = []
    /// The next request whose name ends so gets no answer, though the server took it, or runs its step before its answer.
    @MainActor static var loses: String?
    @MainActor static var during: [(request: String, step: @MainActor () -> Void)] = []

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
        let url = request.url!
        let name = "\(request.httpMethod!) \(url.path.dropFirst())"
        let since = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "since" }?.value
        let person = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let saveKey = request.value(forHTTPHeaderField: "X-Save-Key")
        let answer: (status: Int, data: Data)? = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                guard !Self.offline.contains(person) else { return nil }
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                let (status, value) = SetlistServer.now.answer(name, since: since, saveKey: saveKey, from: person, sent)
                if let i = Self.during.firstIndex(where: { name.hasSuffix($0.request) }) { Self.during.remove(at: i).step() }
                if let request = Self.loses, name.hasSuffix(request) {
                    Self.loses = nil
                    return nil
                }
                return (status, try! JSONSerialization.data(withJSONObject: value))
            }
        }
        guard let answer else {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer.data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
