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

    /// Intent (server PR #23): the app sends the nonce string and Apple's authorization code to POST /auth/apple, and the
    /// request to Apple carries the string's SHA-256 hex, which is what the server hashes and compares.
    func testAppleSignInSendsTheNonceAndAuthorizationCode() async throws {
        let user = #"{"ageConfirmed16":true,"displayName":"Anna Visser","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/apple"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        let (account, _, _) = model()
        let nonce = AppleSignIn.makeNonce()
        XCTAssertEqual(nonce.count, 64)
        XCTAssertNotEqual(nonce, AppleSignIn.makeNonce())
        XCTAssertEqual(AppleSignIn.hashedNonce("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        await account.signIn(identityToken: "jwt", displayName: "Anna", nonce: nonce, authorizationCode: "code1")
        XCTAssertNil(account.failure)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(StubServer.bodies["POST auth/apple"])) as? [String: Any])
        XCTAssertEqual(body["identityToken"] as? String, "jwt")
        XCTAssertEqual(body["nonce"] as? String, nonce)
        XCTAssertEqual(body["authorizationCode"] as? String, "code1")
    }

    /// Intent (PLS-172): a Google sign-in goes to POST /auth/google with Google's ID token and the nonce string, and Settings can
    /// say it was Google: this device keeps which sign-in it used through refreshes and relaunches, and forgets it on sign-out.
    /// The answer is the server's saved answer for the route (`auth-google.json`).
    func testGoogleSignInSendsTheTokenAndNonceAndTheDeviceKeepsThatItWasGoogle() async throws {
        stubLeaderServer()
        StubServer.routes["POST auth/google"] = (200, #"{"token":"session-token","user":{"ageConfirmed16":false,"displayName":"Anna Google","id":"\#(userID)","showStarterSongs":false}}"#)
        StubServer.routes["GET me"] = (200, #"{"ageConfirmed16":true,"displayName":"Anna Google","id":"\#(userID)"}"#)
        let (account, store, storage) = model()
        await account.signIn(google: GoogleSignIn.Credential(idToken: "google-jwt", nonce: "raw-nonce"))
        XCTAssertNil(account.failure)
        XCTAssertEqual(storage.token, "session-token")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(StubServer.bodies["POST auth/google"])) as? [String: Any])
        XCTAssertEqual(body["identityToken"] as? String, "google-jwt")
        XCTAssertEqual(body["nonce"] as? String, "raw-nonce")
        XCTAssertNil(StubServer.bodies["POST auth/apple"])
        XCTAssertEqual(store.account?.signedInWith, .google)
        XCTAssertEqual(store.churchName, "Riverside Church", "the church loads as after an Apple sign-in")

        await account.restore()
        XCTAssertEqual(store.account?.signedInWith, .google, "a refresh from the server keeps it")
        XCTAssertEqual(ChurchStore(directory: dir).account?.signedInWith, .google, "and so does a relaunch")

        account.signOut()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.account?.signedInWith, .apple, "the next sign-in says its own kind")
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
        store.post(.post, body: "private", id: "mine")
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

    // MARK: Rename and remove (PLS-47)

    /// Intent (PLS-47, the captain: "as an admin, I want to be able to ... rename church name ... for example i want to rename
    /// Praise Church into Praise"). The answer is the one a local server from play-skillfully-backend main gave on 4 November 2026.
    func testTheChurchAdminRenamesTheChurchAndEveryPlaceReadsTheNewName() async throws {
        stubLeaderServer()
        StubServer.routes["PATCH churches/\(churchID)"] = (200, #"{"id":"\#(churchID)","role":"church_admin","kind":"church","parts":["Leader","Acoustic guitar","Keys","Drums","Bass","Vocals"],"country":"NL","name":"Praise"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let renamed = await account.renameGroup(to: "Praise")
        XCTAssertTrue(renamed)
        let sent = try XCTUnwrap(StubServer.bodies["PATCH churches/\(churchID)"])
        XCTAssertEqual(try JSONSerialization.jsonObject(with: sent) as? [String: String], ["name": "Praise"])
        XCTAssertEqual(store.churchName, "Praise")
        XCTAssertEqual(store.groups.map(\.church.name), ["Praise"])
        XCTAssertEqual(store.teamName, "Sunday band", "a church's team keeps its own name")
        XCTAssertEqual(ChurchStore(directory: dir).churchName, "Praise", "the new name stays after a relaunch")
    }

    /// Intent (PLS-47): a refused rename says why in the server's words and keeps the name the server still has.
    func testARefusedRenameKeepsTheNameAndSaysWhy() async {
        stubLeaderServer()
        StubServer.routes["PATCH churches/\(churchID)"] = (403, #"{"reason":"Your role cannot do this","error":true}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let renamed = await account.renameGroup(to: "Praise")
        XCTAssertFalse(renamed)
        XCTAssertEqual(account.failure, "Your role cannot do this")
        XCTAssertEqual(store.churchName, "Riverside Church")
    }

    /// Intent (PLS-47): the server renames a band's one team with the band, so the app's Post to and Gigs lines follow it too.
    func testRenamingABandRenamesItsTeamWithIt() async {
        stubLeaderServer()
        StubServer.routes["GET churches"] = (200, #"[{"name":"The Wanderers","id":"\#(churchID)","role":"church_admin","country":"","kind":"band"}]"#)
        StubServer.routes["GET churches/\(churchID)/teams"] = (200, #"[{"name":"The Wanderers","archived":false,"memberIDs":["\#(userID)","\#(otherID)"],"id":"\#(teamID)"}]"#)
        StubServer.routes["PATCH churches/\(churchID)"] = (200, #"{"id":"\#(churchID)","role":"church_admin","kind":"band","parts":["Vocals","Guitar","Bass","Drums","Keys"],"country":"","name":"Wanderers"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "sam", name: "Anna Visser")
        XCTAssertEqual(store.teamName, "The Wanderers")
        let renamed = await account.renameGroup(to: "Wanderers")
        XCTAssertTrue(renamed)
        XCTAssertEqual(store.churchName, "Wanderers")
        XCTAssertEqual(store.teamName, "Wanderers")
    }

    /// Intent (PLS-47, the captain: "as an admin, I want to be able to delete person"): the church admin removes Daniel, the server is
    /// asked to, and Members lists only the people left.
    func testTheChurchAdminRemovesAPersonAndMembersListsOnlyThePeopleLeft() async {
        stubLeaderServer()
        StubServer.routes["DELETE churches/\(churchID)/members/\(otherID)"] = (204, "")
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let daniel = store.account!.members.first { $0.displayName == "Daniel Bakker" }!
        let removed = await account.remove(daniel)
        XCTAssertTrue(removed)
        XCTAssertTrue(StubServer.log.contains("DELETE churches/\(churchID)/members/\(otherID)"))
        XCTAssertEqual(store.people.map(\.name), ["Anna Visser"])
        XCTAssertEqual(ChurchStore(directory: dir).people.map(\.name), ["Anna Visser"], "the list stays right after a relaunch")
    }

    /// Intent (PLS-47): a refused removal says why in the server's words and keeps the person listed.
    func testARefusedRemovalKeepsThePersonAndSaysWhy() async {
        stubLeaderServer()
        StubServer.routes["DELETE churches/\(churchID)/members/\(otherID)"] = (403, #"{"error":true,"reason":"Your role cannot do this"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let daniel = store.account!.members.first { $0.displayName == "Daniel Bakker" }!
        let removed = await account.remove(daniel)
        XCTAssertFalse(removed)
        XCTAssertEqual(account.failure, "Your role cannot do this")
        XCTAssertEqual(store.people.map(\.name), ["Anna Visser", "Daniel Bakker"])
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
