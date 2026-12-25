import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-569, the captain's ask "introduce profile to edit their name"): a person changes their own name, and nothing this phone
/// saved about them is lost. After a rename a person must keep their parts, still be marked You, keep the teammates they blocked, and a
/// teammate's phone must keep the renamed person's parts after its next member list. Since PLS-587 the phone holds members by account,
/// so a rename moves no saved row: these show each still holds under the new name.
/// The server is replaced by canned answers in the shapes of the real one.
@MainActor
final class ProfileTests: XCTestCase {
    private var dir: URL!
    private let me = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let ruth = "5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A"
    private let sam = "6B6B6B6B-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-profile-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func key(_ id: String) -> PersonKey { .account(UUID(uuidString: id)!) }

    private func member(_ id: String, _ name: String) -> String {
        #"{"teamIDs":["\#(team)"],"role":"member","displayName":"\#(name)","userID":"\#(id)","part":null}"#
    }

    /// Signed in with the server's default name, in New Life with Ruth and Sam. `others` is the rest of the member list the server answers with.
    private func stubServer(myName: String = "Member", others: [(String, String)]? = nil) {
        let others = others ?? [(ruth, "Ruth Jansen"), (sam, "Sam Mulder")]
        let user = #"{"ageConfirmed16":true,"displayName":"\#(myName)","id":"\#(me)"}"#
        let list = ([(me, myName)] + others).map { member($0.0, $0.1) }.joined(separator: ",")
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, #"[{"name":"New Life","id":"\#(self.newLife)","role":"leader","country":"NL","kind":"church"}]"#) },
            "GET churches/\(newLife)": { _ in (200, #"{"name":"New Life","id":"\#(self.newLife)","role":"leader","country":"NL","kind":"church"}"#) },
            "GET churches/\(newLife)/members": { _ in (200, "[\(list)]") },
            "GET churches/\(newLife)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.team)"}]"#) },
            "GET churches/\(newLife)/invites": { _ in (200, "[]") },
            "POST churches/\(newLife)/invites": { _ in
                (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
            },
        ]
    }

    private func model() -> (AccountModel, Store) {
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store)
    }

    /// What the phone holds after some syncs: a date where I play keys, Ruth drums and Sam vocals, a post of mine and one of Ruth's, and Ruth blocked.
    private func seed(_ store: Store, myName: String) {
        var service = GroupDate(id: UUID().uuidString, date: Date().addingTimeInterval(86_400 * 3))
        service.assignments = ["Keys": key(me), "Drums": key(ruth), "Vocals": key(sam)]
        store.persist([service])
        store.mutate {
            $0.team = TeamState(
                posts: [
                    Post(id: UUID().uuidString, kind: .post, author: myName, authorKey: key(me), body: "Thank you", createdAt: .now),
                    Post(id: UUID().uuidString, kind: .post, author: "Ruth Jansen", authorKey: key(ruth), body: "Hello", createdAt: .now),
                ], blocked: [key(ruth)])
        }
    }

    /// Who plays each part of the first date, as the rota names them.
    private func names(_ store: Store) -> [String: String] {
        (store.services.first?.assignments ?? [:]).compactMapValues(store.name(of:))
    }

    func testRenamingMyselfSendsTheNameAndKeepsMyPartsPostsAndBlocks() async throws {
        stubServer()
        SyncStub.routes["PATCH me"] = { _ in (200, #"{"ageConfirmed16":true,"displayName":"Roj Carranza","id":"\#(self.me)"}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        XCTAssertTrue(store.needsName, "the server's default name is the one that asks for a name")
        seed(store, myName: "Member")
        store.setBlocked(true, key(sam))

        let saved = await account.rename(to: "Roj Carranza")

        XCTAssertTrue(saved, account.failure ?? "")
        let call = try XCTUnwrap(SyncStub.log.last { $0.key == "PATCH me" })
        XCTAssertEqual(try JSONSerialization.jsonObject(with: call.body) as? [String: String], ["displayName": "Roj Carranza"])
        XCTAssertEqual(store.me.name, "Roj Carranza")
        XCTAssertFalse(store.needsName)
        XCTAssertEqual(store.account?.members.first { $0.userID.uuidString == me }?.displayName, "Roj Carranza", "Members shows the new name")
        let service = try XCTUnwrap(store.services.first)
        XCTAssertEqual(store.myRoles(in: service), ["Keys"], "the person still holds their part and is still marked You")
        XCTAssertEqual(names(store), ["Keys": "Roj Carranza", "Drums": "Ruth Jansen", "Vocals": "Sam Mulder"], "the rota names them by the new name")
        XCTAssertEqual(store.team.posts.map(store.authorName(of:)), ["Roj Carranza", "Ruth Jansen"])
        XCTAssertTrue(store.isMine(store.team.posts[0]), "their own post is still theirs to delete")
        XCTAssertEqual(store.team.blocked, [key(ruth), key(sam)], "teammates blocked before stay blocked")
    }

    func testARefusedRenameKeepsTheOldNameAndSaysWhy() async {
        stubServer()
        SyncStub.routes["PATCH me"] = { _ in (400, #"{"error":true,"reason":"That name is not allowed"}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        seed(store, myName: "Member")

        let saved = await account.rename(to: "Roj")

        XCTAssertFalse(saved)
        XCTAssertNotNil(account.failure)
        XCTAssertEqual(store.me.name, "Member")
        XCTAssertEqual(names(store)["Keys"], "Member")
    }

    func testARenameWithNoConnectionChangesNothing() async {
        stubServer()
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        seed(store, myName: "Member")
        SyncStub.offline = true

        let saved = await account.rename(to: "Roj")

        XCTAssertFalse(saved)
        XCTAssertNotNil(account.failure, "a rename needs a connection and says so")
        XCTAssertEqual(store.me.name, "Member")
    }

    func testATeammatesNewNameInTheNextMemberListKeepsTheirPartsPostsAndBlock() async throws {
        stubServer(myName: "Roj")
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        seed(store, myName: "Roj")
        stubServer(myName: "Roj", others: [(ruth, "Ruth de Vries"), (sam, "Sam Mulder")])

        await account.refreshMembers()

        XCTAssertEqual(names(store), ["Keys": "Roj", "Drums": "Ruth de Vries", "Vocals": "Sam Mulder"])
        XCTAssertEqual(store.team.posts.map(store.authorName(of:)), ["Roj", "Ruth de Vries"])
        XCTAssertEqual(store.team.blocked, [key(ruth)], "a blocked teammate stays blocked under the new name")
        XCTAssertEqual(store.feed().map(\.body), ["Thank you"], "and their posts stay out of the feed")
    }

    func testAWaitingBlockStillNamesThePersonAfterTheirRename() async {
        stubServer()
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        await account.refresh()
        store.setBlocked(true, key(sam))
        XCTAssertTrue(store.state.queue.contains(.block(key(sam))))
        stubServer(myName: "Roj", others: [(ruth, "Ruth Jansen"), (sam, "Samuel Mulder")])

        await account.refreshMembers()

        XCTAssertTrue(store.state.queue.contains(.block(key(sam))), "the block still goes to Sam's account")
        XCTAssertEqual(store.name(of: key(sam)), "Samuel Mulder")
    }

    func testTwoPeopleWhoSwapNamesAreNotMergedIntoOne() async throws {
        stubServer()
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        seed(store, myName: "Roj")
        stubServer(myName: "Roj", others: [(ruth, "Sam Mulder"), (sam, "Ruth Jansen")])

        await account.refreshMembers()

        XCTAssertEqual(names(store)["Drums"], "Sam Mulder", "Ruth's part follows Ruth to her new name")
        XCTAssertEqual(names(store)["Vocals"], "Ruth Jansen", "Sam's part follows Sam to his new name")
    }

    func testTwoMembersNamedMemberMoveNobodysPartsWhenOneRenames() async throws {
        stubServer(myName: "Member", others: [(ruth, "Member"), (sam, "Sam Mulder")])
        SyncStub.routes["PATCH me"] = { _ in (200, #"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(self.me)"}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        var service = GroupDate(id: UUID().uuidString, date: Date().addingTimeInterval(86_400 * 3))
        service.assignments = ["Keys": key(ruth)]
        store.persist([service])

        let saved = await account.rename(to: "Roj")

        XCTAssertTrue(saved)
        XCTAssertEqual(names(store), ["Keys": "Member"], "the other Member keeps their part (PLS-587)")
        XCTAssertEqual(store.myRoles(in: try XCTUnwrap(store.services.first)), [], "and it is not mine")
        XCTAssertEqual(store.me.name, "Roj")
    }

    func testAGroupThatIsNotOpenFollowsARenameToo() throws {
        let (_, store) = model()
        let praise = UUID()
        var service = GroupDate(id: UUID().uuidString, date: Date().addingTimeInterval(86_400 * 3))
        service.assignments = ["Keys": key(me)]
        let church = GroupDTO(id: praise, name: "Praise Church", country: "NL", ccliLicenceNumber: nil, role: .member)
        let userID = UUID(uuidString: me)!
        store.setAccount(AccountSnapshot(user: UserDTO(id: userID, displayName: "Member", ageConfirmed16: true), church: nil, members: []))
        store.mutate {
            $0.parked = [
                praise.uuidString: ParkedGroup(
                    church: church, members: [MemberDTO(userID: userID, displayName: "Member", role: .member, teamIDs: [], part: nil)],
                    services: [service], team: TeamState(blocked: [self.key(self.ruth)]))
            ]
        }

        store.renameMe(UserDTO(id: userID, displayName: "Roj", ageConfirmed16: true))

        let group = try XCTUnwrap(store.state.parked[praise.uuidString])
        XCTAssertEqual(group.members.first?.displayName, "Roj", "the group's list names this person by the new name")
        XCTAssertEqual(group.services?.first?.assignments["Keys"], key(me), "and the part stays theirs")
        XCTAssertEqual(group.team?.blocked, [key(ruth)])
    }

    func testAParkedGroupWhereAnotherMemberSharesTheOldNameMovesNobodysParts() throws {
        let (_, store) = model()
        let praise = UUID()
        var service = GroupDate(id: UUID().uuidString, date: Date().addingTimeInterval(86_400 * 3))
        service.assignments = ["Keys": key(me), "Drums": key(ruth)]
        let church = GroupDTO(id: praise, name: "Praise Church", country: "NL", ccliLicenceNumber: nil, role: .member)
        let userID = UUID(uuidString: me)!
        let members = [
            MemberDTO(userID: userID, displayName: "Member", role: .member, teamIDs: [], part: nil),
            MemberDTO(userID: UUID(uuidString: ruth)!, displayName: "Member", role: .member, teamIDs: [], part: nil),
        ]
        store.setAccount(AccountSnapshot(user: UserDTO(id: userID, displayName: "Member", ageConfirmed16: true), church: nil, members: []))
        store.mutate {
            $0.parked = [praise.uuidString: ParkedGroup(church: church, members: members, services: [service], team: TeamState(blocked: [self.key(self.ruth)]))]
        }

        store.renameMe(UserDTO(id: userID, displayName: "Roj", ageConfirmed16: true))

        let group = try XCTUnwrap(store.state.parked[praise.uuidString])
        XCTAssertEqual(group.members.map(\.displayName), ["Roj", "Member"], "the teammate still named Member keeps the name")
        XCTAssertEqual(group.services?.first?.assignments, ["Keys": key(me), "Drums": key(ruth)], "each keeps their own part (PLS-587)")
        XCTAssertEqual(group.team?.blocked, [key(ruth)])
    }

    func testAParkedGroupThatOpensWithATeammatesNewNameKeepsTheirPartsAndBlock() throws {
        let (_, store) = model()
        let praise = UUID()
        var service = GroupDate(id: UUID().uuidString, date: Date().addingTimeInterval(86_400 * 3))
        service.assignments = ["Drums": key(ruth)]
        let church = GroupDTO(id: praise, name: "Praise Church", country: "NL", ccliLicenceNumber: nil, role: .member)
        let userID = UUID(uuidString: me)!
        let ruthID = UUID(uuidString: ruth)!
        let user = UserDTO(id: userID, displayName: "Roj", ageConfirmed16: true)
        let was = [
            MemberDTO(userID: userID, displayName: "Roj", role: .member, teamIDs: [], part: nil),
            MemberDTO(userID: ruthID, displayName: "Ruth Jansen", role: .member, teamIDs: [], part: nil),
        ]
        store.setAccount(AccountSnapshot(user: user, church: nil, members: []))
        store.mutate {
            $0.parked = [
                praise.uuidString: ParkedGroup(
                    church: church, members: was, services: [service], team: TeamState(blocked: [self.key(self.ruth)]), sync: SyncState(churchID: praise))
            ]
        }
        let now = [was[0], MemberDTO(userID: ruthID, displayName: "Ruth de Vries", role: .member, teamIDs: [], part: nil)]

        store.setAccount(AccountSnapshot(user: user, church: church, members: now))

        XCTAssertEqual(names(store), ["Drums": "Ruth de Vries"], "Ruth's part follows her to the name the group now gives her")
        XCTAssertEqual(store.team.blocked, [key(ruth)], "a blocked teammate stays blocked under the new name")
    }

    func testAMemberListSentBeforeTheRenameLandedDoesNotMoveMyNameBack() async throws {
        stubServer()
        SyncStub.routes["PATCH me"] = { _ in (200, #"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(self.me)"}"#) }
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        seed(store, myName: "Member")
        let stale = try XCTUnwrap(store.account?.members)
        let church = try XCTUnwrap(store.account?.church?.id)

        _ = await account.rename(to: "Roj")
        store.applyMembers(stale, to: church)
        await account.refresh()

        XCTAssertEqual(store.me.name, "Roj")
        XCTAssertFalse(store.needsName)
        XCTAssertEqual(store.account?.members.first { $0.userID.uuidString == me }?.displayName, "Roj")
        XCTAssertEqual(names(store)["Keys"], "Roj", "the person keeps their part under the new name")
        XCTAssertEqual(store.team.posts.map(store.authorName(of:)), ["Roj", "Ruth Jansen"])
    }

    // MARK: Add your name

    func testAPersonStillNamedMemberIsAskedOnceBeforeJoiningAndOthersAreNot() async {
        stubServer()
        let (account, store) = model()
        await account.signInForTest(id: "roj", name: nil)
        // Signed in and already in New Life: nothing is joined or made, so nobody is asked.
        let notAsked = await account.ensureName()
        XCTAssertTrue(notAsked)
        XCTAssertFalse(account.askingName)

        store.mutate { $0.account?.church = nil }
        XCTAssertTrue(store.needsName)
        async let answer = account.ensureName()
        await Task.yield()
        for _ in 0..<50 where !account.askingName { await Task.yield() }
        XCTAssertTrue(account.askingName, "a signed-in person with no name is asked")
        account.answerName(false)
        let left = await answer
        XCTAssertFalse(left, "leaving the question stops the join")
        XCTAssertFalse(account.askingName)

        store.mutate { $0.account?.user.displayName = "Roj" }
        let named = await account.ensureName()
        XCTAssertTrue(named, "a person who has a name is not asked")
        XCTAssertFalse(account.askingName)
    }

    func testTheNameRuleTrimsAndAWordTheFeedRefusesIsHeldBack() {
        XCTAssertEqual(ProfileName.clean("  Roj Carranza \n"), "Roj Carranza")
        XCTAssertEqual(ProfileName.clean("   "), "")
        XCTAssertTrue(WordFilter.isFiltered(ProfileName.clean(" what a bitch ")))
        XCTAssertFalse(WordFilter.isFiltered("Rocky Cassidy"))
    }
}
