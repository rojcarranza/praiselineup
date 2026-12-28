import Domain
import Foundation

/// The server of one case: a church and a band, with the songs, posts and dates teammates put there. It answers as the backend does for what
/// one phone asks. What the real server does, and what it counts itself, is in its own repository and is not checked here.
@MainActor
final class WordsServer {
    static let groups = [
        "G": (id: "4A0DB1BB-1B66-40CF-BFFC-610ED1A59F03", kind: "church"), "V": (id: "4A0DB1BB-1B66-40CF-BFFC-620ED1A59F03", kind: "band"),
    ]
    static let people = [
        "R": (id: "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", groups: ["G", "V"]), "T": (id: "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11", groups: ["G", "V"]),
        "S": (id: "0B9F5B0C-7A0D-4C58-9E2E-2F6B8D1C4A77", groups: ["V"]), "N": (id: "C1D2A6E4-35B7-4E0B-8C1F-9A7E5D3B2F60", groups: []),
    ]
    static var now = WordsServer()

    var songs: [String: [String]] = [:]
    var posts: [String: [String]] = [:]
    /// Each group's dates, as days from today.
    var dates: [String: [Int]] = [:]
    private var names: [String: String] = [:]
    private var groupNames = ["G": "First church", "V": "First band"]
    /// The person behind each sign-in that is alive.
    private var alive: [String: String] = [:]

    func endSignIns() { alive = [:] }

    /// An id for the n-th thing of a kind in a group.
    private func id(_ kind: Int, _ n: Int, in group: String) -> String {
        String(format: "%@%d%04d%@", String(group.prefix(24)), kind, n, String(group.suffix(7)))
    }

    func answer(_ request: String, token: String, _ body: [String: Any]) -> (status: Int, body: Any) {
        if request == "POST auth/test" {
            let person = body["appleUserID"] as! String
            names[person] = body["displayName"] as? String
            let signIn = UUID().uuidString
            alive[signIn] = person
            return (200, ["user": user(person), "token": signIn])
        }
        guard let person = alive[token] else { return (401, ["reason": "This sign-in has ended."]) }
        if let value = value(request, for: person, body) { return (200, value) }
        return request.hasPrefix("GET ") ? (200, [Any]()) : (404, [String: Any]())
    }

    private func user(_ person: String) -> [String: Any] { ["id": Self.people[person]!.id, "displayName": names[person]!, "ageConfirmed16": true] }

    private func church(_ letter: String) -> [String: Any] {
        ["id": Self.groups[letter]!.id, "name": groupNames[letter]!, "role": "church_admin", "country": "NL", "kind": Self.groups[letter]!.kind]
    }

    private func value(_ request: String, for person: String, _ body: [String: Any]) -> Any? {
        let mine = Self.people[person]!.groups
        switch request {
        case "GET me", "PATCH me": return user(person)
        case "DELETE me/session": return [String: Any]()
        case "GET churches": return mine.map(church)
        default: break
        }
        guard let letter = mine.first(where: { request.contains("churches/\(Self.groups[$0]!.id)") }) else { return nil }
        let group = Self.groups[letter]!.id, path = "churches/\(group)", team = id(1, 0, in: group)
        let days = (dates[group] ?? []).enumerated().map { n, days in date(id(2, n, in: group), of: team, in: days) }
        switch request {
        case "GET \(path)": return church(letter)
        case "PATCH \(path)":
            groupNames[letter] = body["name"] as? String
            return church(letter)
        case "GET \(path)/members":
            return Self.people.filter { $1.groups.contains(letter) && names[$0] != nil }.map {
                ["userID": $1.id, "displayName": names[$0]!, "role": "church_admin", "teamIDs": [team]] as [String: Any]
            }
        case "GET \(path)/teams":
            return [["id": team, "name": "Team", "archived": false, "memberIDs": Self.people.values.map(\.id)] as [String: Any]]
        case "POST \(path)/invites":
            return ["expiresAt": "2036-11-06T08:51:17Z", "code": "RT4MWL", "role": "member", "usedCount": 0, "teamID": team] as [String: Any]
        case "GET \(path)/changes":
            let songs = (songs[group] ?? []).enumerated().map { n, title in
                [
                    "id": id(3, n, in: group), "title": title, "artist": "", "writers": "", "copyright": "Public domain", "publisher": "",
                    "source": "public_domain", "chordpro": "{start_of_verse: Verse 1}\n[D]\(title)\n{end_of_verse}", "key": "D", "tempo": 80,
                    "timeSignature": "4/4", "stageNote": "", "feel": "", "countIn": true, "starter": false, "archived": false, "version": 1,
                ] as [String: Any]
            }
            return [
                "serverTime": "2026-10-30T10:55:54Z", "songs": songs, "sundays": days, "prefs": [Any](), "notes": [Any](), "readyMarks": [Any](),
            ] as [String: Any]
        case "GET \(path)/sundays": return days
        case "GET \(path)/teams/\(team)/posts":
            return (posts[group] ?? []).enumerated().map { n, words in
                [
                    "id": id(4, n, in: group), "teamID": team, "kind": "post", "authorID": Self.people[person]!.id, "authorName": names[person]!,
                    "body": words, "pinned": false, "createdAt": "2026-11-04T09:00:00Z",
                ] as [String: Any]
            }
        default: return nil
        }
    }

    private func date(_ id: String, of team: String, in days: Int) -> [String: Any] {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: PLClock.testDay))!
        return [
            "id": id, "teamID": team, "title": "Harvest", "serviceAt": ISO8601DateFormatter().string(from: calendar.date(byAdding: .hour, value: 19, to: day)!),
            "publishedAt": "2026-10-30T10:56:00Z", "notes": "", "scriptNote": "", "roles": [Any](), "songs": [Any](),
        ]
    }
}

/// Carries the phone's requests to its case's server; nothing leaves the Mac.
final class WordsServerLink: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!, sent = request.wholeBody
        let name = "\(request.httpMethod!) \(url.path.dropFirst())"
        let token = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        let (status, data) = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let json = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                let answer = WordsServer.now.answer(name, token: token, json)
                return (answer.status, try! JSONSerialization.data(withJSONObject: answer.body))
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
