// Also described together with `GoogleSignInTests`: see the comment at the top of `GoogleSignInTests.swift`.

import XCTest
import os

@testable import Domain
@testable import PraiseLineup

/// Intent (captain's backend plan, piece 5): real sign-in, create church, join by code or link, members, hand-over and
/// Delete my account, against the server. The server is replaced by canned answers in the shapes the live test server
/// gave on 30 October 2026 (checked with curl); the live journeys are in `FirstRunUITests`.
@MainActor
final class AccountTests: XCTestCase {
    private var dir: URL!
    private var requests: [String] = []
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchID = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"
    /// The church `stubLeaderServer` answers with. Tests that read it back compare with this, not a typed copy.
    private let churchName = "New Life Church"
    private let teamID = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let otherID = "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-account-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func model(token: String? = nil) -> (AccountModel, Store, MemorySessionStorage) {
        let store = Store(directory: dir)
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
            "GET churches": (200, #"[{"name":"\#(churchName)","id":"\#(churchID)","role":"church_admin","country":"NL"}]"#),
            "GET churches/\(churchID)/members": (
                200,
                #"[{"teamIDs":["\#(teamID)"],"role":"church_admin","displayName":"Anna Visser","userID":"\#(userID)"},{"teamIDs":["\#(teamID)"],"role":"member","displayName":"Daniel Bakker","userID":"\#(otherID)"}]"#
            ),
            "GET churches/\(churchID)/teams": (200, #"[{"name":"Sunday band","archived":false,"memberIDs":["\#(userID)","\#(otherID)"],"id":"\#(teamID)"}]"#),
            "GET churches/\(churchID)/invites": (
                200, #"[{"expiresAt":"2099-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(teamID)"}]"#
            ),
            "GET churches/\(churchID)": (200, #"{"name":"\#(churchName)","id":"\#(churchID)","role":"leader","country":"NL"}"#),
            "POST churches/\(churchID)/transfer": (200, ""),
            "DELETE me": (204, ""),
        ]
    }

    // Intent: PLS-265, "link Google and Apple in Settings": both sign-ins open one account, shown in Settings.
    func testLinkingAddsTheSignInToTheSameAccountAndKeepsTheChurch() async {
        stubLeaderServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser", provider: .google)
        XCTAssertEqual(store.account?.isLinked(.google), true, "an older server's answer falls back to the sign-in used")
        XCTAssertEqual(store.account?.isLinked(.apple), false)
        let linked = #"{"ageConfirmed16":true,"displayName":"Anna Visser","id":"\#(userID)","signIns":["apple","google"]}"#
        StubServer.routes["POST me/links/test"] = (200, linked)
        let linkedOK = await account.linkForTest(id: "anna-apple", provider: .apple)
        XCTAssertTrue(linkedOK)
        XCTAssertEqual(store.account?.isLinked(.apple), true)
        XCTAssertEqual(store.account?.user.signIns, ["apple", "google"])
        XCTAssertEqual(store.churchName, "New Life Church", "linking leaves the group and the person where they were")
    }

    func testASignInThatOpensAnotherAccountIsExplainedAndDoesNotSignThePersonOut() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        StubServer.routes["POST me/links/test"] = (409, #"{"error":true,"reason":"That Google sign-in already opens another account"}"#)
        let linkedOK = await account.linkForTest(id: "other", provider: .google)
        XCTAssertFalse(linkedOK)
        XCTAssertTrue(account.linkFailure?.contains("already opens another PraiseLineup account") == true, "which the alert reads")
        XCTAssertEqual(storage.token, "tok")
        XCTAssertEqual(store.account?.isLinked(.google), false)
    }

    func testSigningInLoadsTheChurchMembersAndInviteAndSurvivesARelaunch() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertNil(account.failure)
        XCTAssertEqual(storage.token, "tok")
        XCTAssertEqual(store.identity?.name, "Anna Visser")
        XCTAssertEqual(store.churchName, churchName)
        XCTAssertEqual(store.teamName, "Sunday band")
        XCTAssertEqual(store.me.roleLabel, "Leader")
        XCTAssertEqual(store.people.map(\.name), ["Anna Visser", "Daniel Bakker"])
        XCTAssertEqual(store.people.map(\.role), ["Leader · Church admin", "Member"])
        XCTAssertEqual(account.inviteLink?.absoluteString, "https://pe.test/join/RT4MWL")
        let again = Store(directory: dir)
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
        StubServer.routes["POST auth/google"] = (
            200, #"{"token":"session-token","user":{"ageConfirmed16":false,"displayName":"Anna Google","id":"\#(userID)","showStarterSongs":false}}"#
        )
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
        XCTAssertEqual(store.churchName, churchName, "the church loads as after an Apple sign-in")

        await account.restore()
        XCTAssertEqual(store.account?.signedInWith, .google, "a refresh from the server keeps it")
        XCTAssertEqual(Store(directory: dir).account?.signedInWith, .google, "and so does a relaunch")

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
        StubServer.routes["POST churches"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "new", name: "New")
        XCTAssertNil(store.identity, "signed in without a church still shows first run")
        XCTAssertTrue(account.snapshot != nil)
        let ok = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertTrue(ok)
        XCTAssertNil(account.madeGroup, "a group that loaded is not waiting for a retry")
        XCTAssertNotNil(store.identity)
        let calls = StubServer.log
        XCTAssertLessThan(calls.firstIndex(of: "PATCH me")!, calls.firstIndex(of: "POST churches")!, "age is confirmed before the church is made")
    }

    /// Intent (PLS-374, machine 4): "Create group succeeds and then loading it fails": the group is kept for a retry, the retry
    /// sends no second create request (the server has no repeat check), and the group then opens.
    func testAGroupMadeButNotLoadedIsKeptAndTryingAgainLoadsItWithoutMakingAnother() async {
        let (account, store, _) = model()
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST churches"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        let loadable = StubServer.routes["GET churches/\(churchID)/members"]!
        StubServer.routes["GET churches/\(churchID)/members"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        await account.signInForTest(id: "new", name: "New")

        let first = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertFalse(first, "the load failed")
        XCTAssertEqual(account.madeGroup?.id.uuidString, churchID, "the made group is kept for the retry")
        XCTAssertNil(store.identity)

        StubServer.routes["GET churches/\(churchID)/members"] = loadable
        let again = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertTrue(again, account.failure ?? "")
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 1, "tapping Create again does not make a second group")
        XCTAssertNil(account.madeGroup)
        XCTAssertEqual(store.churchName, churchName)
    }

    /// Intent (PLS-374, machine 4): a group kept from a failed load is reused only when the same request comes again; a different
    /// name or kind is a new group and is made. The server's copy of the name (here untrimmed) never decides it.
    func testOnlyTheSameRequestReusesAGroupMadeButNotLoaded() async {
        let (account, store, _) = model()
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        let bandID = "5B0C6E0A-6B57-4E43-9B0F-0D2B8C4F2A11"
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST churches"] = (200, #"{"name":"Youth Church ","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        StubServer.routes["GET churches/\(churchID)/members"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        await account.signInForTest(id: "new", name: "New")

        _ = await account.createGroup(name: "Youth Church ", country: "Netherlands", ccli: "", team: "Sunday band")
        _ = await account.createGroup(name: " Youth Church ", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 1, "the same request loads the kept group")
        XCTAssertEqual(account.madeGroup?.id.uuidString, churchID)

        _ = await account.createGroup(name: "Other Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 2, "a different name makes its own group")

        StubServer.routes["POST churches"] = (200, #"{"name":"The Wanderers","id":"\#(bandID)","role":"church_admin","country":"","kind":"band"}"#)
        StubServer.routes["GET churches/\(bandID)/members"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        _ = await account.createBand(name: "Other Church", part: "Drums")
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 3, "a different kind makes its own group")
        XCTAssertEqual(account.madeGroup?.id.uuidString, bandID, "the new group replaces the kept one")
        XCTAssertNil(store.identity)
    }

    /// Intent (PLS-374, machine 4): a restore that opens the new group while Create's own load is still waiting finishes the create:
    /// when Create's load then fails, the group is open, no failure shows and nothing is made again.
    func testARestoreThatOpensTheMadeGroupFinishesACreateWhoseOwnLoadFails() async {
        let (account, store, _) = model()
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        let made = #"{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#
        let members = "GET churches/\(churchID)/members"
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET me"] = (200, user)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST churches"] = (200, made)
        await account.signInForTest(id: "new", name: "New")

        StubServer.hold(members)
        let create = Task { await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band") }
        await StubServer.waitUntilHeld(members)
        StubServer.stopHolding(members)
        StubServer.routes["GET churches"] = (200, "[\(made)]")
        await account.restore()
        XCTAssertEqual(store.churchName, churchName, "the restore opened the new group")

        StubServer.routes[members] = (500, #"{"error":true,"reason":"Try again later"}"#)
        StubServer.release(members)
        let created = await create.value
        XCTAssertTrue(created, account.failure ?? "")
        XCTAssertNil(account.failure)
        XCTAssertNil(account.madeGroup)
        XCTAssertEqual(store.churchName, churchName)
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 1, "the group is made once")
    }

    func testTryAgainOnAMadeGroupLoadsItAndASignOutForgetsIt() async {
        let (account, store, _) = model()
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST churches"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        let loadable = StubServer.routes["GET churches/\(churchID)/members"]!
        StubServer.routes["GET churches/\(churchID)/members"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        await account.signInForTest(id: "new", name: "New")
        _ = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        let stillFailing = await account.loadMadeGroup()
        XCTAssertFalse(stillFailing)
        XCTAssertNotNil(account.madeGroup, "a failed retry keeps the group for the next one")

        StubServer.routes["GET churches/\(churchID)/members"] = loadable
        let loaded = await account.loadMadeGroup()
        XCTAssertTrue(loaded)
        XCTAssertEqual(store.churchName, churchName)
        XCTAssertNil(account.madeGroup)
        XCTAssertEqual(StubServer.log.filter { $0 == "POST churches" }.count, 1)

        StubServer.routes["GET churches/\(churchID)/members"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        account.signOut()
        await account.signInForTest(id: "other", name: "Other")
        _ = await account.createBand(name: "The Wanderers", part: "Drums")
        XCTAssertNotNil(account.madeGroup)
        account.signOut()
        XCTAssertNil(account.madeGroup, "a different person signing in is never handed this group")
    }

    func testJoiningByCodeAndByLinkUsesTheSixCharacters() async {
        stubLeaderServer()
        StubServer.routes["GET invites/RT4MWL"] = (200, #"{"churchName":"New Life Church","teamName":"Sunday band","role":"member"}"#)
        StubServer.routes["POST invites/RT4MWL/accept"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"member","country":"NL"}"#)
        StubServer.routes["GET churches/\(churchID)/invites"] = (403, #"{"error":true,"reason":"Your role cannot do this"}"#)
        let (account, store, _) = model(token: "tok")
        store.setAccount(AccountSnapshot(user: UserDTO(id: UUID(uuidString: userID)!, displayName: "Daniel Bakker", ageConfirmed16: true)))
        XCTAssertEqual(ServerConfig.inviteCode(in: URL(string: "https://pe.test/join/rt4mwl")!), "RT4-MWL", "an invite link is recognised")
        XCTAssertNil(ServerConfig.inviteCode(in: URL(string: "https://pe.test/other")!))
        let check = await account.checkInvite(code: "RT4-MWL")
        guard case .live(let preview) = check else { return XCTFail("the code is live: \(check)") }
        XCTAssertEqual(preview.churchName, "New Life Church")
        let ok = await account.join(code: "RT4-MWL")
        XCTAssertTrue(ok, account.failure ?? "")
        XCTAssertEqual(store.me.roleLabel, "Member")
        XCTAssertNil(account.inviteLink, "a member has no invite to share")
    }

    func testADeadCodeShowsNoPreviewAndJoinFailsInWords() async {
        stubLeaderServer()
        StubServer.routes["GET invites/ZZZZZZ"] = (404, #"{"error":true,"reason":"Invite not found or expired"}"#)
        StubServer.routes["POST invites/ZZZZZZ/accept"] = (404, #"{"error":true,"reason":"Invite not found or expired"}"#)
        let (account, _, _) = model(token: "tok")
        let check = await account.checkInvite(code: "ZZZ-ZZZ")
        XCTAssertEqual(check, .notLive)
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

    private func song(_ id: String, own: Bool) -> Song {
        var song = Song(id: id, title: id, artist: "A", key: "D", time: "4/4", bpm: 70, chordPro: "{title: \(id)}\n[D]La")
        song.own = own ? true : nil
        return song
    }

    /// Intent (PLS-265, "Their own songs, setlist and settings; every group's songs, dates and feed leave", and the server session ends):
    /// signing out keeping songs leaves the person's own songs, drops the group's rows, and tells the server.
    func testSigningOutKeepingSongsKeepsOwnSongsDropsTheGroupAndEndsTheServerSession() async {
        stubLeaderServer()
        StubServer.routes["DELETE me/session"] = (204, "")
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate { $0.customSongs += [song("mine", own: true), song("groups", own: false)] }
        await account.signOut(.keepSongs)
        XCTAssertNil(storage.token)
        XCTAssertNil(store.account)
        XCTAssertNil(store.identity, "a group member sees Welcome")
        XCTAssertEqual(store.state.customSongs.map(\.id), ["mine"], "own songs stay, the group's go")
        XCTAssertTrue(StubServer.log.contains("DELETE me/session"), "the server ends this sign-in")
        XCTAssertFalse(StubServer.log.contains("DELETE me"), "nothing is deleted")
    }

    /// Intent (PLS-265, "Sign out and erase this iPhone"): erasing leaves nothing of the person on the device.
    func testSigningOutAndErasingWipesTheDevice() async {
        stubLeaderServer()
        StubServer.routes["DELETE me/session"] = (204, "")
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate { $0.customSongs.append(song("mine", own: true)) }
        await account.signOut(.erase)
        XCTAssertTrue(store.state.customSongs.isEmpty)
    }

    /// Intent (PLS-265, "Delete but keep my songs here"): the account goes, the person's own songs stay.
    func testDeletingButKeepingSongsKeepsOwnSongsOnly() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate { $0.customSongs += [song("mine", own: true), song("groups", own: false)] }
        let deleted = await account.deleteAccount(.keepSongs)
        XCTAssertTrue(deleted)
        XCTAssertNil(storage.token)
        XCTAssertEqual(store.state.customSongs.map(\.id), ["mine"])
        XCTAssertNil(store.identity)
    }

    /// Intent (PLS-265 question 8, "Make nothing; say so"): "I already have an account" asks the server to make no account,
    /// and a sign-in it does not know ends with words and no account.
    func testAnUnknownSignInMakesNoAccountAndSaysSo() async {
        StubServer.routes = ["POST auth/test": (404, #"{"error":true,"reason":"No account"}"#)]
        let (account, store, storage) = model()
        await account.signInForTest(id: "nobody", name: nil, existingOnly: true)
        let sent = try? JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["POST auth/test"])) as? [String: Any]
        XCTAssertEqual(sent?["createAccount"] as? Bool, false)
        XCTAssertEqual(account.failure, "There is no PraiseLineup account for this sign-in. Try the other sign-in, or choose Get started.")
        XCTAssertNil(store.account)
        XCTAssertNil(storage.token)
    }

    func testDeletingIsRefusedForTheLastAdminWithTheServersWords() async {
        stubLeaderServer()
        StubServer.routes["DELETE me"] = (409, #"{"error":true,"reason":"Hand over your church before deleting your account"}"#)
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let deleted = await account.deleteAccount()
        XCTAssertFalse(deleted)
        XCTAssertEqual(account.failure, "Hand over your church before deleting your account")
        XCTAssertEqual(account.deleteFailure, "Hand over your church before deleting your account", "which the alert reads")
        XCTAssertEqual(storage.token, "tok", "a refused deletion keeps the person signed in")
        XCTAssertNotNil(store.identity)
    }

    // MARK: Rename and remove (PLS-47)

    /// Intent (PLS-47, the captain: "as an admin, I want to be able to ... rename church name ... for example i want to rename
    /// Praise Church into Praise"). The answer is the one a local server from praiselineup-backend main gave on 4 November 2026.
    func testTheChurchAdminRenamesTheChurchAndEveryPlaceReadsTheNewName() async throws {
        stubLeaderServer()
        StubServer.routes["PATCH churches/\(churchID)"] = (
            200,
            #"{"id":"\#(churchID)","role":"church_admin","kind":"church","parts":["Leader","Acoustic guitar","Keys","Drums","Bass","Vocals"],"country":"NL","name":"Praise"}"#
        )
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let renamed = await account.renameGroup(to: "Praise")
        XCTAssertTrue(renamed)
        let sent = try XCTUnwrap(StubServer.bodies["PATCH churches/\(churchID)"])
        XCTAssertEqual(try JSONSerialization.jsonObject(with: sent) as? [String: String], ["name": "Praise"])
        XCTAssertEqual(store.churchName, "Praise")
        XCTAssertEqual(store.groups.map(\.church.name), ["Praise"])
        XCTAssertEqual(store.teamName, "Sunday band", "a church's team keeps its own name")
        XCTAssertEqual(Store(directory: dir).churchName, "Praise", "the new name stays after a relaunch")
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
        XCTAssertEqual(store.churchName, churchName)
    }

    /// Intent (PLS-47): the server renames a band's one team with the band, so the app's Post to and Gigs lines follow it too.
    func testRenamingABandRenamesItsTeamWithIt() async {
        stubLeaderServer()
        StubServer.routes["GET churches"] = (200, #"[{"name":"The Wanderers","id":"\#(churchID)","role":"church_admin","country":"","kind":"band"}]"#)
        StubServer.routes["GET churches/\(churchID)/teams"] = (
            200, #"[{"name":"The Wanderers","archived":false,"memberIDs":["\#(userID)","\#(otherID)"],"id":"\#(teamID)"}]"#
        )
        StubServer.routes["PATCH churches/\(churchID)"] = (
            200, #"{"id":"\#(churchID)","role":"church_admin","kind":"band","parts":["Vocals","Guitar","Bass","Drums","Keys"],"country":"","name":"Wanderers"}"#
        )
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
        XCTAssertEqual(Store(directory: dir).people.map(\.name), ["Anna Visser"], "the list stays right after a relaunch")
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

    /// Intent (PLS-492, Launch fixes, "Invite code check answers late"): a lookup that could not be made says so, instead of
    /// reading as a code that is not live.
    func testALookupThatCouldNotBeMadeIsNotReadAsADeadCode() async {
        stubLeaderServer()
        StubServer.routes["GET invites/RT4MWL"] = (503, #"{"error":true,"reason":"Try again later"}"#)
        let (account, _, _) = model(token: "tok")
        let down = await account.checkInvite(code: "RT4-MWL")
        XCTAssertEqual(down, .unreachable, "a server error is not a dead code")
        StubServer.routes["GET invites/RT4MWL"] = (401, #"{"error":true,"reason":"Unauthorized"}"#)
        let refused = await account.checkInvite(code: "RT4-MWL")
        XCTAssertEqual(refused, .unreachable, "a refused session is not a dead code")
        StubServer.routes["GET invites/RT4MWL"] = nil
        StubServer.failsOffline = true
        let offline = await account.checkInvite(code: "RT4-MWL")
        StubServer.failsOffline = false
        XCTAssertEqual(offline, .unreachable, "offline is not a dead code")
    }

    /// Intent (PLS-492, Launch fixes, "Launch refresh undoes a group switch"): a group the person opens while the launch refresh waits
    /// stays open, and the refresh does not load the group it started with over it.
    func testALaunchRefreshDoesNotSwitchBackAGroupOpenedWhileItWaited() async throws {
        let otherID = "5B0C6E0A-6B57-4E43-9B0F-0D2B8C4F2A11"
        stubLeaderServer()
        let other = #"{"name":"Youth Band","id":"\#(otherID)","role":"church_admin","country":"NL"}"#
        // The refresh asks for the person first and stops when that fails, so without this answer it never reached the held group list.
        StubServer.routes["GET me"] = (200, #"{"ageConfirmed16":true,"displayName":"Anna Visser","id":"\#(userID)"}"#)
        StubServer.routes["GET churches"] = (200, #"[{"name":"\#(churchName)","id":"\#(churchID)","role":"church_admin","country":"NL"},"# + other + "]")
        StubServer.routes["GET churches/\(otherID)/members"] = (200, "[]")
        StubServer.routes["GET churches/\(otherID)/teams"] = (200, "[]")
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.account?.church?.id.uuidString, churchID)

        StubServer.hold("GET churches")
        let restoring = Task { await account.restore() }
        await StubServer.waitUntilHeld("GET churches")
        let youth = try JSONDecoder().decode(GroupDTO.self, from: Data(other.utf8))
        store.setAccount(AccountSnapshot(user: store.account!.user, church: youth))
        StubServer.release("GET churches")
        await restoring.value
        XCTAssertEqual(store.account?.church?.id.uuidString, otherID, "the group opened meanwhile stays open")
    }

    /// Intent (same): a group joined while the refresh's list is on its way is not in that list, and stays open.
    func testALaunchRefreshDoesNotDropAGroupJoinedWhileItWaited() async {
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET me"] = (200, user)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST invites/RT4MWL/accept"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"member","country":"NL"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "new", name: "New")
        XCTAssertNil(store.account?.church)

        StubServer.hold("GET churches")
        let restoring = Task { await account.restore() }
        await StubServer.waitUntilHeld("GET churches")
        let joined = await account.join(code: "RT4-MWL")
        XCTAssertTrue(joined, account.failure ?? "")
        StubServer.release("GET churches")
        await restoring.value
        XCTAssertEqual(store.account?.church?.id.uuidString, churchID, "the group joined meanwhile stays open")
    }

    /// Intent (same): signing out while the launch refresh waits leaves the person signed out.
    func testALaunchRefreshDoesNotSignAPersonBackInAfterTheySignedOut() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        StubServer.hold("GET me")
        let restoring = Task { await account.restore() }
        await StubServer.waitUntilHeld("GET me")
        account.signOut()
        StubServer.release("GET me")
        await restoring.value
        XCTAssertNil(storage.token)
        XCTAssertNil(store.account, "the old account is not written back")
    }

    /// Intent (same): the ended session's late refusal does not sign out the session that began after it.
    func testALaunchRefreshsLateRefusalDoesNotSignOutTheNextSession() async {
        stubLeaderServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        StubServer.hold("GET me")
        let restoring = Task { await account.restore() }
        await StubServer.waitUntilHeld("GET me")
        account.signOut()
        StubServer.routes["POST auth/test"] = (200, #"{"user":{"ageConfirmed16":true,"displayName":"Anna Visser","id":"\#(userID)"},"token":"tok2"}"#)
        await account.signInForTest(id: "anna", name: "Anna Visser")
        StubServer.routes["GET me"] = (401, "")
        StubServer.release("GET me")
        await restoring.value
        XCTAssertEqual(storage.token, "tok2", "the new session stays")
        XCTAssertNotNil(store.account)
    }

    /// Intent (PLS-492, Launch fixes, "group-create-join-repeat", app half): a create sends a client id that stays the same for a
    /// repeat of the same request and changes for the next group.
    func testCreatingAGroupSendsAClientIDThatRepeatsOnlyForTheSameRequest() async throws {
        let user = #"{"ageConfirmed16":true,"displayName":"New","id":"\#(userID)"}"#
        stubLeaderServer()
        StubServer.routes["POST auth/test"] = (200, #"{"user":\#(user),"token":"tok"}"#)
        StubServer.routes["GET churches"] = (200, "[]")
        StubServer.routes["POST churches"] = (500, #"{"error":true,"reason":"Try again later"}"#)
        let (account, _, _) = model()
        await account.signInForTest(id: "new", name: "New")
        func sentID() throws -> String {
            let body = try JSONSerialization.jsonObject(with: StubServer.bodies["POST churches"] ?? Data()) as? [String: Any]
            return try XCTUnwrap(body?["clientID"] as? String)
        }
        _ = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        let first = try sentID()
        _ = await account.createGroup(name: "New Life Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertEqual(try sentID(), first, "a repeat of a request that got no answer names the same group")
        _ = await account.createGroup(name: "Other Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertNotEqual(try sentID(), first, "another group is another request")

        StubServer.routes["POST churches"] = (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}"#)
        _ = await account.createGroup(name: "Other Church", country: "Netherlands", ccli: "", team: "Sunday band")
        let made = try sentID()
        account.signOut()
        await account.signInForTest(id: "new", name: "New")
        _ = await account.createGroup(name: "Other Church", country: "Netherlands", ccli: "", team: "Sunday band")
        XCTAssertNotEqual(try sentID(), made, "a group made and loaded is not asked for again under its id")
    }

    func testInviteLinksAreOnlyTheJoinPath() {
        XCTAssertEqual(ServerConfig.inviteCode(in: URL(string: "https://x.praiselineup.com/join/rt4mwl")!), "RT4-MWL")
        XCTAssertNil(ServerConfig.inviteCode(in: URL(string: "https://x.praiselineup.com/join/rt4")!))
        XCTAssertNil(ServerConfig.inviteCode(in: URL(string: "https://x.praiselineup.com/me")!))
    }

    // Intent: PLS-492 invite-life (app half): a leader shares the live invite that expires last, and a new one when it has under a day left.
    func testTheSharedInviteIsTheLiveOneThatExpiresLastAndIsRenewedUnderADay() {
        let team = UUID()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let early = InviteDTO(code: "EARLY1", teamID: team, role: .member, expiresAt: now.addingTimeInterval(72 * 3600), usedCount: 0)
        let late = InviteDTO(code: "LATE22", teamID: team, role: .member, expiresAt: now.addingTimeInterval(150 * 3600), usedCount: 0)
        XCTAssertEqual(InvitePick.of([early, late], team: team, now: now), .use(late), "the one that expires last, not the first in the list")
        let leaving = InviteDTO(code: "SOON33", teamID: team, role: .member, expiresAt: now.addingTimeInterval(23 * 3600), usedCount: 0)
        XCTAssertEqual(InvitePick.of([leaving], team: team, now: now), .make(keeping: leaving), "under a day left: make a new one")
        let expired = InviteDTO(code: "GONE44", teamID: team, role: .member, expiresAt: now.addingTimeInterval(-3600), usedCount: 0)
        XCTAssertEqual(InvitePick.of([expired], team: team, now: now), .make(keeping: nil), "an expired invite is not shared")
        let other = InviteDTO(code: "OTHER5", teamID: UUID(), role: .member, expiresAt: now.addingTimeInterval(150 * 3600), usedCount: 0)
        let leader = InviteDTO(code: "LEAD66", teamID: team, role: .leader, expiresAt: now.addingTimeInterval(150 * 3600), usedCount: 0)
        XCTAssertEqual(InvitePick.of([other, leader], team: team, now: now), .make(keeping: nil), "only this team's member invite is shared")
    }
}

/// Answers every request from a table keyed "METHOD path".
///
/// A test sets the table, holds and releases requests and reads what was sent on its own thread, while URL loading threads answer
/// the requests, so everything here sits behind one lock. Until November 2026 nothing ordered the two: the nightly's Thread Sanitizer
/// run caught `waitUntilHeld` reading the waiting requests while a loading thread wrote them.
final class StubServer: URLProtocol, @unchecked Sendable {
    private struct State {
        var routes: [String: (Int, String)] = [:]
        var log: [String] = []
        var bodies: [String: Data] = [:]
        var held: Set<String> = []
        var waiting: [String: StubServer] = [:]
        var failsOffline = false
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())

    static var routes: [String: (Int, String)] {
        get { state.withLock { $0.routes } }
        set { state.withLock { $0.routes = newValue } }
    }
    static var log: [String] {
        get { state.withLock { $0.log } }
        set { state.withLock { $0.log = newValue } }
    }
    /// The last body sent to each route, by the same key.
    static var bodies: [String: Data] { state.withLock { $0.bodies } }
    static var failsOffline: Bool {
        get { state.withLock { $0.failsOffline } }
        set { state.withLock { $0.failsOffline = newValue } }
    }
    static func reset() { state.withLock { $0 = State() } }

    /// Requests held until `release`: the answer is not given while a test changes things on the phone, to show a late answer.
    static func hold(_ key: String) { state.withLock { _ = $0.held.insert(key) } }
    /// Holds no further request for `key`; one already waiting keeps waiting for `release`.
    static func stopHolding(_ key: String) { state.withLock { _ = $0.held.remove(key) } }
    static func release(_ key: String) {
        let request = state.withLock { state -> StubServer? in
            state.held.remove(key)
            return state.waiting.removeValue(forKey: key)
        }
        request?.answer(key)
    }
    /// Returns once a held request for `key` waits for `release`. A test that went on without it would not show the late answer it is
    /// about, so after 30 seconds it fails the test instead.
    static func waitUntilHeld(_ key: String, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = ContinuousClock.now + .seconds(30)
        while state.withLock({ $0.waiting[key] == nil }) {
            guard ContinuousClock.now < deadline else { return XCTFail("no \(key) request came to hold", file: file, line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = String(request.url!.path.dropFirst())
        let key = "\(request.httpMethod ?? "GET") \(path)"
        let body = request.httpBodyStream.map { stream in
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            stream.close()
            return data
        }
        // One turn of the lock, so a `release` comes either before this request (it is answered now) or after it (it answers it).
        let next = Self.state.withLock { state -> Next in
            state.log.append(key)
            if let body { state.bodies[key] = body }
            if state.failsOffline { return .fail }
            if state.held.contains(key) {
                state.waiting[key] = self
                return .wait
            }
            return .answer
        }
        switch next {
        case .fail: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .wait: break
        case .answer: answer(key)
        }
    }
    private enum Next { case fail, wait, answer }

    fileprivate func answer(_ key: String) {
        let (status, body) = Self.state.withLock { $0.routes[key] } ?? (404, #"{"error":true,"reason":"Not found"}"#)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
