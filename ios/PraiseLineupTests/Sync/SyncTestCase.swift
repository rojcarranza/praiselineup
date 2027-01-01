import PencilKit
import XCTest
import os

@testable import Domain
@testable import PraiseLineup

/// Shared setup for the sync test classes: a scratch directory, the ids the canned server answers use, the canned server
/// answers, and the helpers that sign a phone in against them. The test classes are `SyncTests`, `SyncSaveTests` and `SyncDrawingTests`.
@MainActor
class SyncTestCase: XCTestCase {
    var dir: URL!
    /// The clock every engine here runs on, one for each test. Only `loop` moves it, so an engine's pause before sending an edit never
    /// ends by itself: no engine sends a round after its test has finished (PLS-357: on the real clock, one test's edit round went out
    /// 1.5 seconds later and landed in another test's count).
    let clock = ManualClock()
    let me = "EC277D58-82DD-4585-A5C4-BBCAE641B7B6"
    let other = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"
    /// A member as the phone holds them on a date, a block or a post: by account (PLS-587).
    func key(_ id: String) -> PersonKey { .account(UUID(uuidString: id)!) }
    let church = "E880D9ED-9385-4F35-9923-A58B20F4C554"
    let team = "43E725AC-5216-4FA2-8EBD-2C5382BEFE75"
    let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    let sunday = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    let lineupSong = "913C3D93-A2A2-43B3-A868-71696569F56C"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-sync-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: Canned answers

    var songJSON: String {
        #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(song)","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","updatedAt":"2026-10-30T10:55:55Z","copyright":"Public domain","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"{title: Holy}\n[D]Holy","title":"Holy","archived":false}"#
    }
    func sundayJSON(published: Bool = true) -> String {
        #"{"notes":"https:\/\/x.org","updatedAt":"2026-10-30T10:55:56Z","roles":[{"userID":"\#(other)","roleName":"Keys"}],"teamID":"\#(team)","id":"\#(sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"Pray first",\#(published ? #""publishedAt":"2026-10-30T10:56:00Z","# : "")"songs":[{"notes":"","tempo":80,"songID":"\#(song)","id":"\#(lineupSong)","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"}]}"#
    }
    func changesJSON(ready: [(String, Bool)] = []) -> String {
        let marks = ready.map { #"{"lineupSongID":"\#(lineupSong)","userID":"\#($0.0)","ready":\#($0.1),"updatedAt":"2026-10-30T10:55:56Z"}"# }.joined(
            separator: ",")
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sundayJSON())],"readyMarks":[\#(marks)],"songs":[\#(songJSON)]}"#
    }

    func stubChurch(role: String = "church_admin", changes: String? = nil) {
        let user = #"{"ageConfirmed16":true,"displayName":"Anna Probe","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, #"[{"name":"Probe Church","id":"\#(self.church)","role":"\#(role)","country":"NL"}]"#) },
            "GET churches/\(church)/members": { _ in
                (
                    200,
                    #"[{"teamIDs":["\#(self.team)"],"role":"\#(role)","displayName":"Anna Probe","userID":"\#(self.me)"},{"teamIDs":["\#(self.team)"],"role":"member","displayName":"Daniel Bakker","userID":"\#(self.other)"}]"#
                )
            },
            "GET churches/\(church)/teams": { _ in
                (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)","\#(self.other)"],"id":"\#(self.team)"}]"#)
            },
            "GET churches/\(church)/invites": { _ in (200, "[]") },
            "POST churches/\(church)/invites": { _ in
                (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
            },
            "GET me": { _ in (200, user) },
            "GET starter-songs": { _ in (200, "[]") },
            "GET churches/\(church)/changes": { _ in (200, changes ?? self.changesJSON()) },
            "GET churches/\(church)/teams/\(team)/posts": { _ in (200, "[]") },
            "GET blocks": { _ in (200, "[]") },
        ]
    }

    func signedIn(role: String = "church_admin", changes: String? = nil) async -> (Store, AccountModel, SyncEngine) {
        stubChurch(role: role, changes: changes)
        return await device(at: dir)
    }

    /// The owner blocks the church, as `BlockedGroupTests` has it: the list of groups says so, and the routes under the church refuse.
    func blockChurch(role: String = "church_admin") {
        let groups = #"[{"name":"Probe Church","id":"\#(church)","role":"\#(role)","country":"NL","blocked":true}]"#
        SyncStub.routes["GET churches"] = { _ in (200, groups) }
        for path in ["members", "teams", "changes", "invites", "away"] {
            SyncStub.routes["GET churches/\(church)/\(path)"] = { _ in (403, #"{"error":true,"reason":"church blocked","code":"groupBlocked"}"#) }
        }
    }

    /// One more phone of the same person, against the routes as they stand.
    func device(at directory: URL) async -> (Store, AccountModel, SyncEngine) {
        let store = Store(directory: directory)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        await account.signInForTest(id: "anna", name: "Anna Probe")
        let engine = SyncEngine(store: store, account: account, clock: clock)
        return (store, account, engine)
    }

    let maya = "5E1B7A3C-0000-4000-8000-0000000000A1"

    let sam = "5E1B7A3C-0000-4000-8000-0000000000A2"

    /// An answer of `/changes` with nothing in it.
    var nothingNew: String { #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"# }

    /// This person joins a band as well and opens it, which leaves the church as it was last read.
    func openABand(_ store: Store, _ account: AccountModel) async throws {
        let band = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
        SyncStub.routes["GET churches"] = { _ in
            (
                200,
                #"[{"name":"Probe Church","id":"\#(self.church)","role":"church_admin","country":"NL"},{"name":"The Wanderers","id":"\#(band)","role":"member","country":"","kind":"band"}]"#
            )
        }
        for (list, answer) in ["members": "[]", "teams": "[]", "changes": nothingNew] {
            SyncStub.routes["GET churches/\(band)/\(list)"] = { _ in (200, answer) }
        }
        try await account.refreshGroupList()
        store.open(group: band)
        XCTAssertEqual(store.state.account?.church?.id, band)
    }

    /// The date of `changesWithPeople`, with Drums on Daniel and Keys on whom the server holds for it, if anybody.
    func dateWithPeople(keys: (id: String, name: String)?) -> String {
        let keysRole = keys.map { #"{"personID":"\#($0.id)","personName":"\#($0.name)","roleName":"Keys"},"# } ?? ""
        return
            #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[\#(keysRole){"userID":"\#(other)","roleName":"Drums"}],"teamID":"\#(team)","id":"\#(self.sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"","songs":[]}"#
    }

    func changesWithPeople() -> String {
        let sunday = dateWithPeople(keys: (maya, "Maya Keys"))
        let people =
            #"[{"id":"\#(maya)","displayName":"Maya Keys","updatedAt":"2026-10-30T10:55:56Z"},{"id":"\#(sam)","displayName":"Sam Drums","updatedAt":"2026-10-30T10:55:56Z"}]"#
        return #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sunday)],"readyMarks":[],"songs":[],"people":\#(people)}"#
    }

    func requests(_ engineStep: () async -> Void) async -> [String] {
        SyncStub.log.removeAll()
        await engineStep()
        return SyncStub.log.map(\.key)
    }

    /// Runs the foreground loop for `rounds` rounds, moving `clock` on by the loop's interval between them, and returns how many times
    /// it asked for changes and how many of its rounds were full. The test decides when each round starts; no real time is waited on.
    func loop(_ engine: SyncEngine, rounds: Int) async -> (changes: Int, fulls: Int) {
        XCTAssertEqual(clock.sleeping, 0, "the loop is the only thing waiting on the clock, so each wait below is the loop's own")
        SyncStub.log.removeAll()
        let loop = Task { await engine.run() }
        for round in 1...rounds {
            await clock.untilSleeping()
            if round < rounds { clock.advance(by: engine.interval) }
        }
        loop.cancel()
        await loop.value
        let keys = SyncStub.log.map(\.key)
        return (keys.filter { $0 == "GET churches/\(church)/changes" }.count, keys.filter { $0 == "GET blocks" }.count)
    }

    /// A server that keeps one new Sunday: it makes a church song for each save and answers `/changes` with the lineup it last saved.
    /// `duringSave` runs on the main actor while the given numbered lineup save is on its way, before the server answers it.
    func stubNewSunday(duringSave: [Int: @MainActor () -> Void] = [:]) -> (sunday: String, saves: () -> [[String]]) {
        let newSunday = "AAAAAAAA-0000-4000-8000-000000000001"
        nonisolated(unsafe) var created = 0
        nonisolated(unsafe) var saves: [[String]] = []
        let answer = { [team] (songs: [String]) -> String in
            let rows = songs.enumerated().map { i, id in
                #"{"notes":"","tempo":72,"songID":"\#(id)","id":"CCCCCCCC-0000-4000-8000-00000000000\#(i)","links":[],"key":"G","arrangement":[],"position":\#(i),"timeSignature":"3\/4"}"#
            }.joined(separator: ",")
            return
                #"{"roles":[],"scriptNote":"","serviceAt":"2036-11-08T09:00:00Z","title":"","notes":"","id":"\#(newSunday)","teamID":"\#(team)","songs":[\#(rows)]}"#
        }
        SyncStub.routes["POST churches/\(church)/sundays"] = { _ in (200, answer([])) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(newSunday)"] = { _ in (200, answer(saves.last ?? [])) }
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            created += 1
            return (200, storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(created)"))
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(newSunday)/songs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let songs = (json["songs"] as! [[String: Any]]).map { $0["songID"] as! String }
            saves.append(songs)
            if let edit = duringSave[saves.count] { edit() }
            return (200, answer(songs))
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(answer(saves.last ?? []))],"readyMarks":[],"songs":[]}"#)
        }
        return (newSunday, { saves })
    }

}

/// The server's answer to a song's save, in the live server's shape: the body it was sent, stored under its own id.
func storedSong(from body: Data, id: String, version: Int = 1) -> String {
    var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    json["id"] = id
    json["version"] = version
    json["starter"] = false
    json["archived"] = json["archived"] ?? false
    json["publisher"] = json["publisher"] ?? ""
    return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
}

/// The server's answer to a change of a Sunday it holds, as the backend's `updateSunday` stores it: a word the body leaves out stays as it was.
func changedSunday(_ stored: String, by body: Data) -> String {
    let held = try! JSONSerialization.jsonObject(with: Data(stored.utf8)) as! [String: Any]
    let change = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    return String(decoding: try! JSONSerialization.data(withJSONObject: held.merging(change) { $1 }), as: UTF8.self)
}

/// The server's answer to a new Sunday's save, in the live server's shape: the body it was sent, stored under its own id.
func storedSunday(from body: Data, id: String, teamID: String? = nil) -> String {
    var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    json["id"] = id
    json["teamID"] = teamID ?? json["teamID"]
    json["title"] = ""
    json["songs"] = [Any]()
    json["roles"] = [Any]()
    json["clientID"] = nil
    return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
}

/// A server for sync tests: answers from a table of closures keyed "METHOD path", keeps each request, and can drop off the network. A group's
/// whole date list (`GET churches/<id>/sundays`), which every full round reads, needs no route: it holds the dates the other answers gave.
///
/// A test sets the table and reads the log on the main actor while URL loading threads answer requests, so everything here sits behind
/// one lock. A request that a test left running can still start after the next test's `reset`; until November 2026 nothing ordered the
/// two, and the nightly's Thread Sanitizer run caught it reading `offline` while the next test wrote it. A route or `duringPicture` runs
/// outside the lock, on the main actor, where it may change the stub itself.
final class SyncStub: URLProtocol {
    struct Call {
        var key: String
        var query: String?
        var body: Data
        var appVersion: String? = nil
        var saveKey: String? = nil
    }
    private struct State {
        var routes: [String: (Data) -> (Int, String)] = [:]
        var log: [Call] = []
        var offline = false
        var lostAnswers: Set<String> = []
        var pictures: [String: Data] = [:]
        var duringPicture: (@MainActor () -> Void)?
        /// Each group's dates by id, as the answers so far gave them.
        var dates: [String: [String: Any]] = [:]
    }
    // The routes are the tests' main-actor closures, which are not Sendable: the lock only hands them to a loading thread, which runs
    // each on the main actor.
    private static let state = OSAllocatedUnfairLock(uncheckedState: State())

    static var routes: [String: (Data) -> (Int, String)] {
        get { state.withLockUnchecked { $0.routes } }
        set { state.withLockUnchecked { $0.routes = newValue } }
    }
    static var log: [Call] {
        get { state.withLockUnchecked { $0.log } }
        set { state.withLockUnchecked { $0.log = newValue } }
    }
    static var offline: Bool {
        get { state.withLockUnchecked { $0.offline } }
        set { state.withLockUnchecked { $0.offline = newValue } }
    }
    /// Requests the server handles once while the phone never gets the answer, as when the app's timeout ends the request.
    static var lostAnswers: Set<String> {
        get { state.withLockUnchecked { $0.lostAnswers } }
        set { state.withLockUnchecked { $0.lostAnswers = newValue } }
    }
    /// Routes that answer with picture bytes (a profile photo), which a text answer cannot carry.
    static var pictures: [String: Data] {
        get { state.withLockUnchecked { $0.pictures } }
        set { state.withLockUnchecked { $0.pictures = newValue } }
    }
    /// Runs on the main actor while a picture is being sent, before the phone gets it.
    static var duringPicture: (@MainActor () -> Void)? {
        get { state.withLockUnchecked { $0.duringPicture } }
        set { state.withLockUnchecked { $0.duringPicture = newValue } }
    }
    static func reset() { state.withLockUnchecked { $0 = State() } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                body.append(buffer, count: n)
            }
            stream.close()
        }
        let key = "\(request.httpMethod ?? "GET") \(request.url!.path.dropFirst())"
        let call = Call(
            key: key, query: request.url!.query, body: body, appVersion: request.value(forHTTPHeaderField: "X-App-Version"),
            saveKey: request.value(forHTTPHeaderField: "X-Save-Key"))
        let found = Self.state.withLockUnchecked { state -> (picture: Data?, during: (@MainActor () -> Void)?, route: ((Data) -> (Int, String))?)? in
            if state.offline { return nil }
            state.log.append(call)
            return (state.pictures[key], state.duringPicture, state.routes[key])
        }
        guard let found else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        if let picture = found.picture {
            if let during = found.during { DispatchQueue.main.sync { MainActor.assumeIsolated { during() } } }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "image/jpeg"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: picture)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        // The routes are closures of the tests' main-actor classes, so each runs on the main actor while this loading thread waits for it.
        let route = found.route
        let (status, text) =
            DispatchQueue.main.sync { MainActor.assumeIsolated { route?(body) } } ?? Self.dateList(key) ?? (404, #"{"error":true,"reason":"Not found"}"#)
        if status == 200 || status == 204 { Self.noteDates(key, text) }
        if Self.state.withLockUnchecked({ $0.lostAnswers.remove(key) != nil }) {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    /// Keeps the dates an answer carries, so a group's whole date list agrees with what `/changes` and the saves said.
    private static func noteDates(_ key: String, _ text: String) {
        let parts = key.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0].hasSuffix(" churches"), parts[2] == "changes" || parts[2] == "sundays" else { return }
        let json = try? JSONSerialization.jsonObject(with: Data(text.utf8))
        let answer = json as? [String: Any]
        let rows = answer?["sundays"] as? [[String: Any]] ?? [answer].compactMap { $0?["serviceAt"] == nil ? nil : $0 }
        state.withLockUnchecked { state in
            if key.hasPrefix("DELETE "), parts.count == 4 { state.dates[parts[1]]?[parts[3]] = nil }
            for row in rows { state.dates[parts[1], default: [:]][row["id"] as! String] = row["deletedAt"] == nil ? row : nil }
        }
    }

    /// The answer to a group's whole date list where a test routes none.
    private static func dateList(_ key: String) -> (Int, String)? {
        let parts = key.split(separator: "/").map(String.init)
        guard parts.count == 3, parts[0] == "GET churches", parts[2] == "sundays" else { return nil }
        let rows = state.withLockUnchecked { ($0.dates[parts[1]] ?? [:]).sorted { $0.key < $1.key }.map(\.value) }
        return (200, String(decoding: try! JSONSerialization.data(withJSONObject: rows), as: UTF8.self))
    }
}
