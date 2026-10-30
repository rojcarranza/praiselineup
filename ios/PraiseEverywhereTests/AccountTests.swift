import XCTest
@testable import PraiseEverywhere

/// Intent (captain's backend plan, piece 5): real sign-in, create church, join by code or link, members, hand-over and
/// Delete my account, against the server. The server is replaced by canned answers in the shapes the live test server
/// gave on 30 October 2026 (checked with curl); the live journeys are in `FirstRunUITests`.
@MainActor
final class AccountTests: XCTestCase {
    private var dir: URL!
    private var requests: [String] = []
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchID = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"
    private let teamID = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let otherID = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-account-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func model(token: String? = nil) -> (AccountModel, ChurchStore, MemorySessionStorage) {
        let store = ChurchStore(directory: dir)
        let storage = MemorySessionStorage(token: token)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(store: store, storage: storage, baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store, storage)
    }

    private func stubLeaderServer() {
        let user = #"{"ageConfirmed16":true,"displayName":"Anna Visser","id":"\#(userID)"}"#
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#),
            "GET churches": (200, #"[{"name":"Riverside Church","id":"\#(churchID)","role":"church_admin","country":"NL"}]"#),
            "GET churches/\(churchID)/members": (200, #"[{"teamIDs":["\#(teamID)"],"role":"church_admin","displayName":"Anna Visser","userID":"\#(userID)"},{"teamIDs":["\#(teamID)"],"role":"member","displayName":"Daniel Bakker","userID":"\#(otherID)"}]"#),
            "GET churches/\(churchID)/teams": (200, #"[{"name":"Sunday band","archived":false,"memberIDs":["\#(userID)","\#(otherID)"],"id":"\#(teamID)"}]"#),
            "GET churches/\(churchID)/invites": (200, #"[{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(teamID)"}]"#),
            "GET churches/\(churchID)": (200, #"{"name":"Riverside Church","id":"\#(churchID)","role":"leader","country":"NL"}"#),
            "POST churches/\(churchID)/transfer": (200, ""),
            "DELETE me": (204, ""),
        ]
    }

    func testSigningInLoadsTheChurchMembersAndInviteAndSurvivesARelaunch() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertNil(account.failure)
        XCTAssertEqual(storage.token, "tok")
        XCTAssertEqual(store.identity?.name, "Anna Visser")
        XCTAssertEqual(store.churchName, "Riverside Church")
        XCTAssertEqual(store.teamName, "Sunday band")
        XCTAssertEqual(store.me.roleLabel, "Leader")
        XCTAssertEqual(store.people.map(\.name), ["Anna Visser", "Daniel Bakker"])
        XCTAssertEqual(store.people.map(\.role), ["Leader · Church admin", "Member"])
        XCTAssertEqual(account.inviteLink?.absoluteString, "https://pe.test/join/RT4MWL")
        let again = ChurchStore(directory: dir)
        XCTAssertEqual(again.identity?.name, "Anna Visser", "the church shows offline after a relaunch")
    }

    func testAChurchlessPersonStaysOnFirstRunAndCreatingAChurchConfirmsAgeFirst() async {
        let user = #"{"ageConfirmed16":false,"displayName":"New","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["PATCH me"] = (200, #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#)
        StubServer.routes["POST churches"] = (200, #"{"name":"Riverside Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "new", name: "New")
        XCTAssertNil(store.identity, "signed in without a church still shows first run")
        XCTAssertTrue(account.snapshot != nil)
        let ok = await account.createChurch(name: "Riverside Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertTrue(ok)
        XCTAssertTrue(account.invitingAfterCreate)
        XCTAssertNotNil(store.identity)
        let calls = StubServer.log
        XCTAssertLessThan(calls.firstIndex(of: "PATCH me")!, calls.firstIndex(of: "POST churches")!, "age is confirmed before the church is made")
    }

    func testJoiningByCodeAndByLinkUsesTheSixCharacters() async {
        stubLeaderServer()
        StubServer.routes["GET invites/RT4MWL"] = (200, #"{"churchName":"Riverside Church","teamName":"Sunday band","role":"member"}"#)
        StubServer.routes["POST invites/RT4MWL/accept"] = (200, #"{"name":"Riverside Church","id":"\#(churchID)","role":"member","country":"NL"}"#)
        StubServer.routes["GET churches/\(churchID)/invites"] = (403, #"{"error":true,"reason":"Your role cannot do this"}"#)
        let (account, store, _) = model(token: "tok")
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Daniel Bakker", ageConfirmed16: true)))
        XCTAssertTrue(account.open(URL(string: "https://pe.test/join/rt4mwl")!), "an invite link is recognised")
        XCTAssertEqual(account.pendingInviteCode, "RT4-MWL")
        XCTAssertFalse(account.open(URL(string: "https://pe.test/other")!))
        let preview = await account.preview(code: "RT4-MWL")
        XCTAssertEqual(preview?.churchName, "Riverside Church")
        let ok = await account.join(code: "RT4-MWL")
        XCTAssertTrue(ok, account.failure ?? "")
        XCTAssertNil(account.pendingInviteCode)
        XCTAssertEqual(store.me.roleLabel, "Member")
        XCTAssertNil(account.inviteLink, "a member has no invite to share")
    }

    func testADeadCodeShowsNoPreviewAndJoinFailsInWords() async {
        stubLeaderServer()
        StubServer.routes["GET invites/ZZZZZZ"] = (404, #"{"error":true,"reason":"Invite not found or expired"}"#)
        StubServer.routes["POST invites/ZZZZZZ/accept"] = (404, #"{"error":true,"reason":"Invite not found or expired"}"#)
        let (account, _, _) = model(token: "tok")
        let preview = await account.preview(code: "ZZZ-ZZZ")
        XCTAssertNil(preview)
        let ok = await account.join(code: "ZZZ-ZZZ")
        XCTAssertFalse(ok)
        XCTAssertEqual(account.failure, "Invite not found or expired")
    }

    func testHandingOverRefreshesTheRoleAndDeletingClearsTheDevice() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let daniel = store.account!.members.first { $0.displayName == "Daniel Bakker" }!
        let handed = await account.handOver(to: daniel)
        XCTAssertTrue(handed)
        XCTAssertEqual(store.account?.church?.role, .leader, "the old admin is a leader now")
        store.post(.prayer, body: "private", id: "mine")
        let deleted = await account.deleteAccount()
        XCTAssertTrue(deleted)
        XCTAssertNil(storage.token)
        XCTAssertNil(store.identity)
        XCTAssertNil(store.post("mine"), "nothing of the person stays on the device")
    }

    func testDeletingIsRefusedForTheLastAdminWithTheServersWords() async {
        stubLeaderServer()
        StubServer.routes["DELETE me"] = (409, #"{"error":true,"reason":"Hand over your church before deleting your account"}"#)
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let deleted = await account.deleteAccount()
        XCTAssertFalse(deleted)
        XCTAssertEqual(account.failure, "Hand over your church before deleting your account")
        XCTAssertEqual(storage.token, "tok", "a refused deletion keeps the person signed in")
        XCTAssertNotNil(store.identity)
    }

    func testAnEndedSessionSignsThePersonOutOnRestore() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        StubServer.routes["GET me"] = (401, "")
        await account.restore()
        XCTAssertNil(storage.token)
        XCTAssertNil(store.account)
    }

    func testInviteLinksAreOnlyTheJoinPath() {
        XCTAssertEqual(ServerConfig.inviteCode(in: URL(string: "https://x.run.app/join/rt4mwl")!), "RT4-MWL")
        XCTAssertNil(ServerConfig.inviteCode(in: URL(string: "https://x.run.app/join/rt4")!))
        XCTAssertNil(ServerConfig.inviteCode(in: URL(string: "https://x.run.app/me")!))
    }
}

/// Answers every request from a table keyed "METHOD path".
final class StubServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var routes: [String: (Int, String)] = [:]
    nonisolated(unsafe) static var log: [String] = []
    /// The last body sent to each route, by the same key.
    nonisolated(unsafe) static var bodies: [String: Data] = [:]
    static func reset() { routes = [:]; log = []; bodies = [:] }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = String(request.url!.path.dropFirst())
        let key = "\(request.httpMethod ?? "GET") \(path)"
        Self.log.append(key)
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n) }
            stream.close()
            Self.bodies[key] = data
        }
        let (status, body) = Self.routes[key] ?? (404, #"{"error":true,"reason":"Not found"}"#)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
