import Domain
import Foundation

@testable import PraiseLineup

/// One church's server with one song, one date and one event, shared by two leaders. A can also lead a second church, Hope, which starts with
/// no songs. It answers as the backend does: a save of the song made on
/// an older version is refused with the song it holds (409), and a save of a date, a setlist, roles or an event is taken as it comes, once: sent
/// again with the key it had, it changes nothing and is answered with what the server holds. What the real server does with a request is in its
/// own repository and is not checked here.
@MainActor
final class ChurchServer {
    static let church = "E880D9ED-9385-4F35-9923-A58B20F4C554", team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    static let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", other = "5B1EC2CC-2C77-41D0-8000-747FE2B60A14"
    static let date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E", event = "6C2FD3DD-3D88-42E1-9111-8580F3C71B25"
    static let hope = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A", hopeTeam = "7E0481C8-C4FA-45E4-A5F3-32083E14130E"
    static let people = ["A": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "B": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"]
    static var now = ChurchServer()

    private(set) var songs: [String: [String: Any]] = [:]
    private(set) var date: [String: Any]
    private(set) var event: [String: Any]
    /// The roles the church fills on every date.
    private(set) var parts = ["Keys", "Drums"]
    private(set) var gone = false
    /// Hope's songs; nil until A leads it.
    private(set) var hopeSongs: [[String: Any]]?
    /// Counts every change. A phone asks only for what changed after the last one it read, so a change it read past is not sent again.
    private(set) var changes = 1
    private(set) var readUpTo: [String: Int] = [:]
    private var changed: [String: Int] = [:]
    /// Every save of the song the server took: who sent it, and the words before and after.
    private(set) var taken: [(who: String, before: Words, after: Words)] = []

    /// Every save of the song refused because the song is gone.
    private(set) var refused: [(who: String, words: Words)] = []

    /// The keys of the saves taken as they came.
    private var saveKeys: Set<String> = []

    /// Whose next answer to a save never arrives, though the server did what it asked.
    var losesAnswerOf: String?
    /// What a person does while their next request of a kind is on its way: the server has answered, the phone has not heard it yet.
    var meanwhile: [String: () -> Void] = [:]
    var offline: Set<String> = []

    init() {
        for (id, title) in [(Self.song, "Holy"), (Self.other, "Grace")] {
            songs[id] = [
                "id": id, "title": title, "artist": "", "writers": "", "copyright": "Public domain", "publisher": "", "source": "public_domain",
                // The app writes a song's credits into its chart, so a chart without them would not be the one a phone holds.
                "chordpro":
                    "{title: \(title)}\n{copyright: Public domain}\n{start_of_verse: Verse 1}\n[D]Holy [G]holy\n{end_of_verse}\n{start_of_chorus: Chorus}\n[A]Lord\n{end_of_chorus}",
                "key": "D", "tempo": 80, "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false, "archived": false,
                "version": 1,
            ]
        }
        date = [
            "id": Self.date, "teamID": Self.team, "title": "", "serviceAt": "2036-11-08T09:00:00Z", "publishedAt": "2026-10-30T10:56:00Z", "notes": "",
            "scriptNote": "", "roles": [Any](), "songs": [Any](),
        ]
        event = ["id": Self.event, "title": "Picnic", "startsAt": "2036-11-09T12:00:00Z", "place": "Park", "note": "", "updatedAt": "2026-10-30T10:55:56Z"]
    }

    /// The song as the team's library has it; nil once it is deleted, or archived for the setlists that play it.
    var held: Words? { gone || songs[Self.song]!["archived"] as! Bool ? nil : Words(songs[Self.song]!) }
    /// The songs the phones added.
    var added: [Words] { songs.filter { $0.key != Self.song && $0.key != Self.other }.map { Words($0.value) } }
    var eventTitle: String { event["title"] as! String }
    var place: String { date["place"] as? String ?? "" }
    var hour: String { String((date["serviceAt"] as! String).dropFirst(11).prefix(2)) }
    var roles: [String] {
        (date["roles"] as! [[String: Any]]).map { role in
            "\(role["roleName"]!)>\(Self.people.first { $0.value == role["userID"] as! String }!.key)"
        }.sorted()
    }
    var setlist: [String] { (date["songs"] as! [[String: Any]]).map { $0["songID"] as! String } }

    func startHope() { hopeSongs = [] }

    /// The words of a church's songs that the phones added.
    func added(to church: String) -> [Words] { church == Self.hope ? (hopeSongs ?? []).map { Words($0) } : added }

    func delete() {
        gone = true
        note(Self.song)
    }

    private func note(_ id: String) {
        changes += 1
        changed[id] = changes
    }

    private static let start = Date(timeIntervalSince1970: 1_793_357_754)

    enum Answer {
        case body(Any)
        case refused(Int, Any)
        case lost
    }

    func answer(_ request: String, since: Date?, saveKey: String?, from person: String, _ body: [String: Any]) -> Answer {
        if offline.contains(person) { return .lost }
        let church = "churches/\(Self.church)"
        let date = "\(church)/sundays/\(Self.date)"
        let record: [String: Any] = ["id": Self.church, "name": "Church", "role": "church_admin", "country": "NL", "parts": parts]
        func take(_ row: String?, _ change: () -> Void) {
            guard let saveKey else { fatalError("\(request) says no key") }
            guard saveKeys.insert(saveKey).inserted else { return }
            change()
            if let row { note(row) }
        }
        switch request {
        case "POST auth/test": return .body(["user": user(body["appleUserID"] as! String), "token": body["appleUserID"]!])
        case "GET me": return .body(user(person))
        case "GET churches":
            let hope = hopeSongs != nil && person == "A" ? [["id": Self.hope, "name": "Hope", "role": "church_admin", "country": "NL"]] : []
            return .body([record] + hope)
        case "GET \(church)": return .body(record)
        case "GET churches/\(Self.hope)/members":
            return .body([["userID": Self.people["A"]!, "displayName": "A", "role": "church_admin", "teamIDs": [Self.hopeTeam]] as [String: Any]])
        case "GET churches/\(Self.hope)/teams":
            return .body([["id": Self.hopeTeam, "name": "Band", "archived": false, "memberIDs": [Self.people["A"]!]] as [String: Any]])
        case "GET churches/\(Self.hope)/changes":
            return .body([
                "serverTime": APIClient.iso(Self.start), "songs": hopeSongs!, "sundays": [Any](), "events": [Any](), "prefs": [Any](), "notes": [Any](),
                "readyMarks": [Any](),
            ])
        case "POST churches/\(Self.hope)/songs":
            hopeSongs!.append(Self.stored(body))
            return .body(hopeSongs!.last!)
        case "GET \(church)/members":
            return .body(Self.people.map { ["userID": $1, "displayName": $0, "role": "church_admin", "teamIDs": [Self.team]] as [String: Any] })
        case "GET \(church)/teams":
            return .body([["id": Self.team, "name": "Band", "archived": false, "memberIDs": Array(Self.people.values)] as [String: Any]])
        case "GET \(church)/changes":
            func unread(_ row: [String: Any]) -> Bool {
                guard let since else { return true }
                return Double(changed[row["id"] as! String] ?? 1) > since.timeIntervalSince(Self.start)
            }
            var rows = Array(songs.values)
            if gone { rows = rows.map { $0["id"] as! String == Self.song ? $0.merging(["deletedAt": "2026-10-30T10:57:00Z"]) { $1 } : $0 } }
            readUpTo[person] = changes
            let answer: [String: Any] = [
                "serverTime": APIClient.iso(Self.start.addingTimeInterval(Double(changes))), "songs": rows.filter(unread),
                "sundays": [self.date].filter(unread),
                "events": [event].filter(unread), "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
            ]
            meanwhile.removeValue(forKey: "\(person) pull")?()
            return .body(answer)
        case "GET \(church)/sundays": return .body([self.date])
        case "GET \(church)/events": return .body([event])
        case "POST \(church)/invites", "POST churches/\(Self.hope)/invites":
            return .body(["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": Self.team] as [String: Any])
        case "POST \(church)/songs":
            let song = Self.stored(body)
            let id = song["id"] as! String
            songs[id] = song
            note(id)
            return .body(song)
        case "PUT \(church)/songs/\(Self.song)": return save(body, from: person)
        case "DELETE \(church)/songs/\(Self.song)":
            // A song a setlist plays is not deleted; the phone then saves it as archived.
            if setlist.contains(Self.song) { return .refused(409, ["error": true, "reason": "A setlist plays it"]) }
            delete()
            return .body([String: Any]())
        case "PATCH \(date)":
            take(Self.date) { self.date.merge(body) { $1 } }
            return deliver(.body(self.date), to: person)
        case "PUT \(date)/songs":
            take(Self.date) {
                self.date["songs"] = (body["songs"] as! [[String: Any]]).enumerated().map { i, row in
                    [
                        "id": row["id"] ?? UUID().uuidString, "songID": row["songID"]!, "position": i, "key": "D", "tempo": 80, "timeSignature": "4/4",
                        "notes": "", "links": [String](), "arrangement": [String](),
                    ] as [String: Any]
                }
            }
            return deliver(.body(self.date), to: person)
        case "PUT \(date)/roles":
            take(Self.date) { self.date["roles"] = body["roles"]! }
            return deliver(.body(self.date), to: person)
        case "PUT \(church)/parts":
            take(nil) { parts = body["parts"] as! [String] }
            return deliver(.body(["parts": parts]), to: person)
        case "PATCH \(church)/events/\(Self.event)":
            take(Self.event) { event.merge(body) { $1 } }
            return deliver(.body(event), to: person)
        default:
            // A change with no answer above would end as a refusal the case never meant.
            precondition(request.hasPrefix("GET ") || request.hasSuffix("/prefs"), "the server has no answer to \(request)")
            return request.hasPrefix("GET ") ? .body([Any]()) : .refused(404, [String: Any]())
        }
    }

    /// A new song as the server keeps it. What a body leaves out is filled in, as the phone's reading of the answer needs every field.
    private static func stored(_ body: [String: Any]) -> [String: Any] {
        let blank: [String: Any] = [
            "artist": "", "writers": "", "publisher": "", "stageNote": "", "feel": "", "timeSignature": "4/4", "countIn": true, "archived": false,
        ]
        return blank.merging(body) { $1 }.merging(["id": UUID().uuidString, "version": 1, "starter": false]) { $1 }
    }

    private func save(_ body: [String: Any], from person: String) -> Answer {
        let old = songs[Self.song]!
        let answer: Answer
        if gone {
            answer = .refused(404, ["error": true, "reason": "Not found"])
            refused.append((person, Words(old.merging(body) { $1 })))
        } else if body["baseVersion"] as? Int != old["version"] as? Int {
            answer = .refused(409, ["message": "The song changed", "server": old])
        } else {
            var new = old.merging(body.filter { $0.key != "baseVersion" }) { $1 }
            new["version"] = (old["version"] as! Int) + 1
            songs[Self.song] = new
            note(Self.song)
            taken.append((person, Words(old), Words(new)))
            answer = .body(new)
        }
        return deliver(answer, to: person)
    }

    /// The answer to a save, once what its phone's person does meanwhile is done.
    private func deliver(_ answer: Answer, to person: String) -> Answer {
        let lost = losesAnswerOf == person
        if lost { losesAnswerOf = nil }
        meanwhile.removeValue(forKey: "\(person) save")?()
        return lost ? .lost : answer
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true] }
}

/// What a teammate can have changed in the song, as a rule compares it. `Phone` and `ChurchServer` each fill it from their own copy. The
/// artist and credits are left out: the app keeps them in another form than it sends, so the two copies would never compare equal.
struct Words: Hashable, CustomStringConvertible {
    var title: String, tempo: Int, key: String, note: String, feel: String, chart: String, meter: String, countIn: Bool

    init(_ song: Song) {
        (title, tempo, key, note, feel, chart) = (song.title, song.bpm, song.key, song.stageNote ?? "", song.feel ?? "", song.chordPro)
        (meter, countIn) = (song.time, song.countInBars > 0)
    }
    init(_ row: [String: Any]) {
        (title, tempo, key) = (row["title"] as! String, row["tempo"] as! Int, row["key"] as! String)
        (note, feel, chart) = (row["stageNote"] as! String, row["feel"] as! String, row["chordpro"] as! String)
        (meter, countIn) = (row["timeSignature"] as! String, row["countIn"] as! Bool)
    }
    var description: String {
        let chords = chart.matches(of: /\[([^\]]+)\]/).map { String($0.1) }.joined(separator: ",")
        let order = chart.firstMatch(of: /\{x_order: ([^}]+)\}/).map { " as " + $0.1.replacing("; ", with: "+").replacing(" ", with: "_") }
        return "\(title) \(tempo) \(chords)\(order ?? "")"
    }
}

/// Carries a phone's requests to `ChurchServer.now`; nothing leaves the Mac.
final class ChurchServerLink: URLProtocol {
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
        let person = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let saveKey = request.value(forHTTPHeaderField: "X-Save-Key")
        let (status, data): (Int, Data?) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                switch ChurchServer.now.answer(name, since: since, saveKey: saveKey, from: person, sent) {
                case .body(let value): return (200, try! JSONSerialization.data(withJSONObject: value))
                case .refused(let status, let value): return (status, try! JSONSerialization.data(withJSONObject: value))
                case .lost: return (0, nil)
                }
            }
        }
        guard let data else {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
