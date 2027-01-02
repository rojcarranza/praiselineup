import XCTest

@testable import Domain
@testable import PraiseLineup

/// A shared phone: an answer to a request one person's sign-in asked arrives after that sign-in left it (#1356, #1357, and the rules
/// OnlyTheirOwn and SignInStays of `proofs/tla/SessionGroups.tla`). It is not written under the next person and signs nobody out.
@MainActor
final class LateAnswerSignInTests: XCTestCase {
    private var dir: URL!
    private var session: URLSession!
    private let anna = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let ben = "5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let praise = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let song = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    private var changes: String { "GET churches/\(newLife)/changes" }
    private let refused = (401, #"{"error":true,"reason":"Unauthorized"}"#)
    private let empty = #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-late-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func group(_ id: String, _ name: String, role: String) -> String {
        #"{"name":"\#(name)","id":"\#(id)","role":"\#(role)","country":"NL","kind":"church"}"#
    }

    /// What the server answers this person: who they are, their groups, and each group's members, team and changes.
    private func answers(for person: String, name: String, groups: [(id: String, name: String, role: String)]) {
        StubServer.routes["POST auth/test"] = (200, #"{"user":{"ageConfirmed16":true,"displayName":"\#(name)","id":"\#(person)"},"token":"\#(name)"}"#)
        StubServer.routes["GET churches"] = (200, "[\(groups.map { group($0.id, $0.name, role: $0.role) }.joined(separator: ","))]")
        for g in groups {
            StubServer.routes["GET churches/\(g.id)/members"] = (
                200, #"[{"teamIDs":["\#(team)"],"role":"\#(g.role)","displayName":"\#(name)","userID":"\#(person)","part":"Keys"}]"#
            )
            StubServer.routes["GET churches/\(g.id)/teams"] = (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(person)"],"id":"\#(team)"}]"#)
            StubServer.routes["GET churches/\(g.id)/invites"] = (200, "[]")
            StubServer.routes["POST churches/\(g.id)/invites"] = (
                200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(team)"}"#
            )
            StubServer.routes["GET churches/\(g.id)/changes"] = (200, empty)
            StubServer.routes["GET churches/\(g.id)/teams/\(team)/posts"] = (200, "[]")
        }
        StubServer.routes["GET churches/\(newLife)/sundays"] = (200, "[]")
        StubServer.routes["GET starter-songs"] = (200, "[]")
        StubServer.routes["GET blocks"] = (200, "[]")
        StubServer.routes["DELETE me/session"] = (204, "")
    }

    private func phone() -> (AccountModel, Store, SyncEngine) {
        let store = Store(directory: dir)
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: session)
        return (account, store, SyncEngine(store: store, account: account, clock: ManualClock()))
    }

    /// Anna, the leader of New Life and of the other groups given, is signed in.
    private func signInAnna(_ account: AccountModel, others: [(id: String, name: String, role: String)] = []) async {
        answers(for: anna, name: "Anna", groups: [(newLife, "New Life", "church_admin")] + others)
        await account.signInForTest(id: "anna", name: "Anna")
    }

    /// Starts `work` and returns once its request for `key` waits for `StubServer.release`.
    private func holding(_ key: String, _ work: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
        StubServer.hold(key)
        let task = Task { await work() }
        await StubServer.waitUntilHeld(key)
        StubServer.stopHolding(key)
        return task
    }

    /// Anna signs out by tapping Sign out, and Ben, a member of the same church, signs in.
    private func handOverToBen(_ account: AccountModel, _ store: Store, others: [(id: String, name: String, role: String)] = []) async {
        await account.signOut(.keepSongs)
        answers(for: ben, name: "Ben", groups: [(newLife, "New Life", "member")] + others)
        await account.signInForTest(id: "ben", name: "Ben")
        XCTAssertEqual(store.account?.user.displayName, "Ben")
        XCTAssertEqual(store.account?.church?.role, .member)
    }

    /// SessionGroups, OnlyTheirOwn (#1356): "A phone shows a person only what the server answered that person."
    func testAListOfGroupsAskedForByTheLastPersonDoesNotChangeTheNextPersonsGroups() async {
        let (account, store, _) = phone()
        await signInAnna(account, others: [(praise, "Praise Church", "church_admin")])
        XCTAssertEqual(store.groups.count, 2)
        let annasList = StubServer.routes["GET churches"]
        let refresh = await holding("GET churches") { await account.refreshGroups() }

        await handOverToBen(account, store)
        StubServer.routes["GET churches"] = annasList
        StubServer.release("GET churches")
        await refresh.value
        XCTAssertEqual(store.account?.church?.role, .member, "Ben is a member, not the admin Anna is")
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life"], "and Anna's other church is not his")
    }

    /// #1356 for a round of sync: what `/changes` answers holds the asking person's own song settings.
    func testChangesAskedForByTheLastPersonDoNotReachTheNextPersonsSongs() async {
        let holy =
            #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(song)","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","updatedAt":"2026-10-30T10:55:55Z","copyright":"","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"[D]Holy","title":"Holy","archived":false}"#
        let annasPrefs = #"{"songID":"\#(song)","capo":3,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#
        let answer = { (prefs: String) in
            #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[\#(prefs)],"sundays":[],"readyMarks":[],"songs":[\#(holy)]}"#
        }
        let (account, store, engine) = phone()
        await signInAnna(account)
        StubServer.routes[changes] = (200, answer(annasPrefs))
        let round = await holding(changes) { await engine.syncNow() }

        await handOverToBen(account, store)
        StubServer.routes[changes] = (200, answer(annasPrefs))
        StubServer.release(changes)
        await round.value
        StubServer.routes[changes] = (200, answer(""))
        await engine.syncNow()
        XCTAssertEqual(store.song(song)?.title, "Holy")
        XCTAssertEqual(store.prefs(song).capo, 0, "Ben never set a capo: that one is Anna's")
    }

    /// #1356 where the sign-in changes after the round's `/changes` was answered, while it waits for a later request it can do without:
    /// the answers the round already holds are not written either, and Ben's next round still asks for every change.
    func testARoundThatOutlivesItsSignInWritesNothingItAlreadyHeard() async {
        let post =
            #"{"id":"B0B0B0B0-4019-42AF-B2B2-5CA463ED2D9A","teamID":"\#(team)","kind":"prayer","authorID":"\#(anna)","authorName":"Anna","body":"Pray for my exam","pinned":false,"createdAt":"2026-11-04T09:00:00Z"}"#
        let (account, store, engine) = phone()
        await signInAnna(account)
        StubServer.routes["GET churches/\(newLife)/teams/\(team)/posts"] = (200, "[\(post)]")
        let round = await holding("GET blocks") { await engine.syncNow() }

        await handOverToBen(account, store)
        StubServer.release("GET blocks")
        await round.value
        XCTAssertFalse(store.team.posts.contains { $0.body == "Pray for my exam" }, "Anna's read of the feed is not Ben's")
        XCTAssertNil(store.since, "Ben has read no changes yet, so none may be skipped")
    }

    /// #1356 for Home: the dates of a group that is not open name the part of the person who is signed in.
    func testALateReadOfAnotherGroupKeepsTheNextPersonsPartOnItsDates() async {
        let date = { (person: String, part: String) in
            #"[{"id":"D0D0D0D0-4019-42AF-B2B2-5CA463ED2D9A","teamID":"\#(self.team)","serviceAt":"2026-11-08T09:00:00Z","title":"","notes":"","scriptNote":"","kind":"service","place":"","sets":[],"songs":[],"roles":[{"userID":"\#(person)","roleName":"\#(part)"}]}]"#
        }
        let sundays = "GET churches/\(praise)/sundays"
        let members = "GET churches/\(praise)/members"
        let (account, store, _) = phone()
        await signInAnna(account, others: [(praise, "Praise Church", "church_admin")])
        let refresh = await holding(members) { await account.refreshGroups() }

        StubServer.routes[sundays] = (200, date(ben, "Drums"))
        await handOverToBen(account, store, others: [(praise, "Praise Church", "member")])
        StubServer.release(members)
        await refresh.value
        XCTAssertEqual(store.state.parked[praise]?.dates.map(\.myPart), ["Drums"])
    }

    /// SessionGroups, SignInStays (#1357): "A person stays signed in until they sign out or the server ends their own sign-in."
    func testARefusalOfTheLastPersonsSignInDoesNotSignTheNextPersonOut() async {
        let (account, store, engine) = phone()
        await signInAnna(account)
        let round = await holding(changes) { await engine.syncNow() }

        await handOverToBen(account, store)
        // The server ended Anna's sign-in as she signed out, so her late request is refused.
        StubServer.routes[changes] = (401, #"{"error":true,"reason":"Unauthorized"}"#)
        StubServer.release(changes)
        await round.value
        XCTAssertTrue(account.isSignedIn, "Ben's own sign-in was never refused")
        XCTAssertEqual(store.account?.user.displayName, "Ben")
    }

    /// Delete my account still erases the phone when another of this person's requests is refused while the server deletes them.
    func testDeletingTheAccountStillErasesWhenASyncEndsTheSignInMeanwhile() async {
        let (account, store, engine) = phone()
        await signInAnna(account)
        StubServer.routes["DELETE me"] = (204, "")
        var deleted = false
        let delete = await holding("DELETE me") { deleted = await account.deleteAccount(.erase) }

        StubServer.routes[changes] = (401, #"{"error":true,"reason":"Unauthorized"}"#)
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        StubServer.release("DELETE me")
        await delete.value
        XCTAssertTrue(deleted)
        XCTAssertTrue(store.groups.isEmpty, "erasing leaves no group of theirs on the phone")
        XCTAssertNil(store.state.session.user)
    }

    /// Intent: "When Delete my account fails because the server has already ended the sign-in, the person is told ... that the account was not
    /// deleted", also when a sync round heard first that the sign-in had ended.
    func testADeletionRefusedAfterASyncEndedTheSignInIsStillTold() async {
        let (account, store, engine) = phone()
        await signInAnna(account)
        StubServer.routes["DELETE me"] = refused
        let delete = await holding("DELETE me") { await account.deleteAccount(.erase) }

        StubServer.routes[changes] = refused
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        StubServer.release("DELETE me")
        await delete.value
        XCTAssertEqual(account.deleteFailure, "Your sign-in has ended. Sign in again.")
        XCTAssertNotNil(store.state.session.person, "and nothing of theirs is erased")
    }

    func testADeletionRefusedAfterTheNextPersonSignedInIsNotToldThem() async {
        let (account, store, _) = phone()
        await signInAnna(account)
        let delete = await holding("DELETE me") { await account.deleteAccount(.erase) }

        await handOverToBen(account, store)
        StubServer.routes["DELETE me"] = refused
        StubServer.release("DELETE me")
        await delete.value
        XCTAssertNil(account.deleteFailure, "it was Anna who asked")
        XCTAssertTrue(account.isSignedIn, "and Ben's own sign-in was never refused")
    }

    /// Intent: "On the Settings page, linking a sign-in that is refused because the sign-in has ended shows a message instead of nothing",
    /// also when a sync round heard first that the sign-in had ended.
    func testALinkRefusedAfterASyncEndedTheSignInIsStillTold() async {
        let (account, _, engine) = phone()
        await signInAnna(account)
        StubServer.routes["POST me/links/test"] = refused
        let link = await holding("POST me/links/test") { await account.linkForTest(id: "anna-google", provider: .google) }

        StubServer.routes[changes] = refused
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        StubServer.release("POST me/links/test")
        await link.value
        XCTAssertEqual(account.linkFailure, "Your sign-in has ended. Sign in again.")
    }

    func testALinkAnsweredAfterTheNextPersonSignedInIsNotTheirs() async {
        for answer in [refused, (200, #"{"ageConfirmed16":true,"displayName":"Anna","id":"\#(anna)","signIns":["apple","google"]}"#)] {
            let (account, store, _) = phone()
            await signInAnna(account)
            let link = await holding("POST me/links/test") { await account.linkForTest(id: "anna-google", provider: .google) }

            await handOverToBen(account, store)
            StubServer.routes["POST me/links/test"] = answer
            StubServer.release("POST me/links/test")
            await link.value
            XCTAssertNil(account.linkFailure, "it was Anna who asked")
            XCTAssertTrue(account.isSignedIn, "and Ben's own sign-in was never refused")
            XCTAssertEqual(store.account?.user.displayName, "Ben")
        }
    }

    /// "A request refused because the sign-in has ended shows that refusal instead of nothing": each request asked from a page or a sheet
    /// that closes with the sign-in names itself for the root view.
    func testARequestRefusedAsTheSignInEndedIsTold() async {
        let church = "churches/\(newLife)"
        let requests: [(route: String, told: AccountModel.EndedRequest, ask: @MainActor (AccountModel) async -> Void)] = [
            ("PATCH me", .saveName, { await $0.rename(to: "Anna Visser") }),
            ("DELETE me/photo", .removePhoto, { await $0.removePhoto() }),
            ("POST \(church)/leave", .leave, { await $0.leaveChurch() }),
            ("POST \(church)/calendar-link", .calendarLink, { _ = await $0.makeCalendarLink() }),
            ("DELETE \(church)/calendar-link", .calendarLink, { _ = await $0.turnOffCalendarLink() }),
            ("POST invites/RT4MWL/accept", .join, { await $0.join(code: "RT4MWL") }),
            ("POST churches", .create, { await $0.createGroup(name: "Praise", country: "NL", ccli: "", team: "Band") }),
            ("POST churches", .create, { await $0.createBand(name: "Praise", part: "Keys") }),
        ]
        for request in requests {
            let (account, _, _) = phone()
            await signInAnna(account)
            StubServer.routes[request.route] = refused
            await request.ask(account)
            XCTAssertFalse(account.isSignedIn, request.route)
            XCTAssertEqual(account.endedRequest, request.told, request.route)
        }
    }

    /// Both of first run's Try again buttons: after a sign-in that could not read the groups, and after a made group that did not load.
    func testATryAgainRefusedAsTheSignInEndedIsTold() async {
        let (account, _, _) = phone()
        answers(for: anna, name: "Anna", groups: [])
        StubServer.routes["GET churches"] = (500, "")
        await account.signInForTest(id: "anna", name: "Anna")
        StubServer.routes["GET churches"] = refused
        await account.loadGroups()
        XCTAssertEqual(account.endedRequest, .openGroup)

        StubServer.reset()
        let (second, _, _) = phone()
        answers(for: anna, name: "Anna", groups: [])
        await second.signInForTest(id: "anna", name: "Anna")
        StubServer.routes["POST churches"] = (200, group(praise, "Praise", role: "church_admin"))
        StubServer.routes["GET churches/\(praise)/members"] = (500, "")
        StubServer.routes["GET churches/\(praise)/teams"] = (500, "")
        await second.createBand(name: "Praise", part: "Keys")
        XCTAssertNotNil(second.madeGroup, "the group is made and did not load")
        StubServer.routes["GET churches/\(praise)/members"] = refused
        StubServer.routes["GET churches/\(praise)/teams"] = refused
        await second.loadMadeGroup()
        XCTAssertEqual(second.endedRequest, .openGroup)
    }

    func testARequestRefusedAfterASyncEndedTheSignInIsStillTold() async {
        let (account, _, engine) = phone()
        await signInAnna(account)
        StubServer.routes["PATCH me"] = refused
        let rename = await holding("PATCH me") { await account.rename(to: "Anna Visser") }

        StubServer.routes[changes] = refused
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        StubServer.release("PATCH me")
        await rename.value
        XCTAssertEqual(account.endedRequest, .saveName)
    }

    func testARequestRefusedAfterTheNextPersonSignedInIsNotToldThem() async {
        let (account, store, _) = phone()
        await signInAnna(account)
        let rename = await holding("PATCH me") { await account.rename(to: "Anna Visser") }

        await handOverToBen(account, store)
        StubServer.routes["PATCH me"] = refused
        StubServer.release("PATCH me")
        await rename.value
        XCTAssertNil(account.endedRequest, "it was Anna who asked")
        XCTAssertTrue(account.isSignedIn, "and Ben's own sign-in was never refused")
    }

    /// The same rule for Plus: the last person's own songs are not merged into the phone, and the next person is told of no failure.
    func testOwnSongsAnsweredForTheLastPersonAreNotMergedOrReported() async {
        let payments = Payments.enabled
        Payments.enabled = false
        defer { Payments.enabled = payments }
        let annasSong = #"""
            [{"id":"mine-1","body":"{\"id\":\"mine-1\",\"title\":\"Still Waters\",\"artist\":\"Anna\",\"key\":\"G\",\"time\":\"4/4\",\"bpm\":90,\"chordPro\":\"[G]La\"}","updatedAt":"2026-11-03T10:00:00Z","deleted":false}]
            """#
        let (account, store, _) = phone()
        await signInAnna(account)
        StubServer.routes["PUT plus/songs"] = (200, annasSong)
        let plus = PlusModel(store: store, account: account)
        let sync = await holding("PUT plus/songs") { await plus.syncSongs() }

        await handOverToBen(account, store)
        StubServer.release("PUT plus/songs")
        await sync.value
        XCTAssertNil(store.song("mine-1"), "Anna's song")
        XCTAssertNil(plus.syncProblem)
    }
}
