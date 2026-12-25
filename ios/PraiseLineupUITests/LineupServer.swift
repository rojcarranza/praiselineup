import Foundation

/// `LineupServerGroupUITests`' own look at the server, apart from the app's. Every request that fails throws, so a fault of the test's
/// own connection ends the test under its own name. Read as an empty answer instead, a dropped sign-in has every later read refused, and
/// the wait blames the app for never saving a song the server may well have stored.
struct LineupServer {
    struct Failure: LocalizedError, CustomStringConvertible {
        let description: String
        var errorDescription: String? { description }
    }

    struct Answer {
        /// 0 when no answer came.
        var status = 0
        var body: Data?
        var error: Error?
    }

    /// What the server holds for one leader.
    struct Holdings: CustomStringConvertible {
        struct Line {
            var id = ""
            var songID = ""
            var title = ""
            var tempo: Int?
        }
        struct Setlist {
            var serviceAt = ""
            var titles: [String] = []
            var published = false
            var scriptNote = ""
            var songs: Int { titles.count }
        }

        var church = ""
        var songs: [String: String] = [:]
        var tempos: [String: Int] = [:]
        /// The first setlist's songs, in its order.
        var lineup: [Line] = []
        var published = false
        var sundayID = ""
        var sundays: [Setlist] = []

        var description: String {
            if church.isEmpty { return "no church for this account" }
            func named(_ title: String, _ tempo: Int?) -> String { tempo.map { "\(title) (\($0) BPM)" } ?? title }
            let held = songs.map { named($0.value, tempos[$0.key]) }.sorted()
            let setlists = sundays.map { sunday in
                "\(sunday.serviceAt) \(sunday.published ? "published" : "not published") \(sunday.titles)"
                    + (sunday.scriptNote.isEmpty ? "" : " note \"\(sunday.scriptNote)\"")
            }
            return "church songs: \(held); setlists: \(setlists); lineup: \(lineup.map { named($0.title, $0.tempo) })"
        }
    }

    let address: URL
    var send: (URLRequest) -> Answer = LineupServer.overTheNetwork

    static func overTheNetwork(_ request: URLRequest) -> Answer {
        let done = DispatchSemaphore(value: 0)
        var out = Answer()
        URLSession.shared.dataTask(with: request) { data, response, error in
            out = Answer(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data, error: error)
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    private func request(_ method: String, _ path: String, token: String?, body: Any?, as what: String) throws -> Any? {
        var request = URLRequest(url: URL(string: path, relativeTo: address)!, timeoutInterval: 30)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let answer = send(request)
        guard (200..<300).contains(answer.status), answer.error == nil else {
            let why = answer.error.map { "error \"\($0.localizedDescription)\", " } ?? ""
            throw Failure(description: "\(what) failed: \(method) \(path): \(why)status \(answer.status)")
        }
        return answer.body.flatMap { try? JSONSerialization.jsonObject(with: $0) }
    }

    func signIn(_ id: String, name: String) throws -> String {
        let what = "the test's own sign-in"
        let body = try request("POST", "auth/test", token: nil, body: ["appleUserID": id, "displayName": name], as: what)
        guard let token = (body as? [String: Any])?["token"] as? String else { throw Failure(description: "\(what) failed: the answer has no token") }
        return token
    }

    /// A change the test itself makes, such as the church one test starts from.
    @discardableResult
    func change(_ method: String, _ path: String, token: String, body: Any? = nil) throws -> Any? {
        try request(method, path, token: token, body: body, as: "the test's own change")
    }

    private func read<Body>(_ path: String, token: String, _: Body.Type) throws -> Body {
        let what = "the test's read"
        guard let body = try request("GET", path, token: token, body: nil, as: what) as? Body else {
            throw Failure(description: "\(what) failed: GET \(path): the answer is not the expected JSON")
        }
        return body
    }

    func readObject(_ path: String, token: String) throws -> [String: Any] { try read(path, token: token, [String: Any].self) }

    private func readList(_ path: String, token: String) throws -> [[String: Any]] { try read(path, token: token, [[String: Any]].self) }

    /// The church this leader made, its songs by id and its setlists as the server keeps them.
    func holdings(_ token: String) throws -> Holdings {
        var out = Holdings()
        let me = try readObject("me", token: token)
        let churches = try (me["churches"] as? [[String: Any]]) ?? readList("churches", token: token)
        guard let church = (churches.first?["id"] as? String) ?? ((churches.first?["church"] as? [String: Any])?["id"] as? String) else { return out }
        out.church = church
        for song in try readList("churches/\(church)/songs", token: token) {
            if let id = song["id"] as? String, let title = song["title"] as? String {
                out.songs[id] = title
                out.tempos[id] = song["tempo"] as? Int
            }
        }
        for (index, sunday) in try readList("churches/\(church)/sundays", token: token).enumerated() {
            let lines = ((sunday["songs"] as? [[String: Any]]) ?? []).sorted { ($0["position"] as? Int ?? 0) < ($1["position"] as? Int ?? 0) }
            let lineup = lines.map { line in
                let id = line["songID"] as? String ?? ""
                return Holdings.Line(id: line["id"] as? String ?? "", songID: id, title: out.songs[id] ?? "unknown song \(id)", tempo: line["tempo"] as? Int)
            }
            out.sundays.append(
                Holdings.Setlist(
                    serviceAt: sunday["serviceAt"] as? String ?? "", titles: lineup.map(\.title), published: sunday["publishedAt"] is String,
                    scriptNote: sunday["scriptNote"] as? String ?? ""))
            if index == 0 {
                out.lineup = lineup
                out.published = sunday["publishedAt"] is String
                out.sundayID = sunday["id"] as? String ?? ""
            }
        }
        return out
    }

    /// Polls until the server holds what `until` asks for. A failed read, `until`'s own included, ends the wait at once.
    func wait(
        _ token: String, _ what: String, timeout: TimeInterval = 60, pause: TimeInterval = 1, until: (Holdings) throws -> Bool
    ) throws {
        let end = Date.now.addingTimeInterval(timeout)
        while true {
            let held = try holdings(token)
            if try until(held) { return }
            guard Date.now < end else { throw Failure(description: "the server never had \(what); it holds \(held)") }
            Thread.sleep(forTimeInterval: pause)
        }
    }
}
