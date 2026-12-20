import XCTest

@testable import PraiseLineup

/// Intent (PLS-41, the captain's words: "i removed my app in my phone, then reinstalled fresh then I tried to login using my existing account
/// but I can't see login yet so i created a new one ... now i have multiple tabs" and "in groups i have 3 new life church and without the
/// ability to remove or get out"): signing in on a fresh install brings the existing groups back and makes no new one; the last person in a
/// group can leave it (the server then deletes it); Groups counts the people and Library lists the songs of groups the phone has not opened;
/// an answer for one group never lands in another. The server is replaced by canned answers in the shapes of the real one.
@MainActor
final class ExistingAccountTests: XCTestCase {
    private var dir: URL!
    private let me = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let newLife = "A70D0099-4019-42AF-B2B2-5CA463ED2D9A"
    private let praise = "FFEB3B19-4019-42AF-B2B2-5CA463ED2D9A"
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let praiseTeam = "7E0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let newLifeSong = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    private let praiseSong = "913C3D93-A2A2-43B3-A868-71696569F56C"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-existing-\(UUID().uuidString)", isDirectory: true)
        SyncStub.reset()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func churchJSON(_ id: String, _ name: String) -> String {
        #"{"name":"\#(name)","id":"\#(id)","role":"church_admin","country":"NL","kind":"church"}"#
    }
    private func songJSON(_ id: String, _ title: String) -> String {
        #"{"publisher":"","tempo":92,"timeSignature":"4\/4","id":"\#(id)","artist":"","stageNote":"","starter":false,"countIn":true,"key":"D","updatedAt":"2026-10-30T10:55:55Z","copyright":"","feel":"","version":1,"source":"public_domain","writers":"","chordpro":"[D]Line","title":"\#(title)","archived":false}"#
    }
    private func changes(_ songs: [String]) -> String {
        #"{"notes":[],"serverTime":"2026-11-04T10:00:00Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }
    private func members(_ team: String) -> String {
        #"[{"teamIDs":["\#(team)"],"role":"church_admin","displayName":"Roj","userID":"\#(me)","part":"Keys"}]"#
    }

    /// The captain's account: New Life (open on sign-in) and Praise Church, each with one person (the captain) and one song.
    private func stubServer() {
        let user = #"{"ageConfirmed16":true,"displayName":"Roj","id":"\#(me)"}"#
        SyncStub.routes = [
            "POST auth/test": { _ in (200, #"{"user":\#(user),"token":"tok"}"#) },
            "GET churches": { _ in (200, "[\(self.churchJSON(self.newLife, "New Life")),\(self.churchJSON(self.praise, "Praise Church"))]") },
            "GET churches/\(newLife)/members": { _ in (200, self.members(self.team)) },
            "GET churches/\(praise)/members": { _ in (200, self.members(self.praiseTeam)) },
            "GET churches/\(newLife)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.team)"}]"#) },
            "GET churches/\(praise)/teams": { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.praiseTeam)"}]"#) },
            "GET churches/\(newLife)/invites": { _ in (200, "[]") },
            "POST churches/\(newLife)/invites": { _ in
                (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
            },
            "GET churches/\(newLife)/changes": { _ in (200, self.changes([self.songJSON(self.newLifeSong, "Alleluia")])) },
            "GET churches/\(praise)/changes": { _ in (200, self.changes([self.songJSON(self.praiseSong, "Draw Me Close")])) },
            "GET churches/\(newLife)/sundays": { _ in (200, "[]") },
            "GET churches/\(praise)/sundays": { _ in (200, "[]") },
            "GET starter-songs": { _ in (200, "[]") },
            "GET churches/\(newLife)/teams/\(team)/posts": { _ in (200, "[]") },
            "GET blocks": { _ in (200, "[]") },
        ]
    }

    private func model() -> (AccountModel, ChurchStore, SyncEngine) {
        let store = ChurchStore(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store, SyncEngine(store: store, account: account))
    }

    // MARK: Sign-in on a fresh install

    func testCreatingAChurchRightAfterASignInThatFoundGroupsMakesNoNewGroup() async {
        stubServer()
        SyncStub.routes["POST churches"] = { _ in (200, self.churchJSON("DE38B3CF-4019-42AF-B2B2-5CA463ED2D9A", "New Life")) }
        let (account, store, _) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        XCTAssertTrue(account.hasChurch, "signing in brought the groups back")
        let made = await account.createChurch(name: "New Life", country: "NL", ccli: "", team: "Band", freshSignIn: true)
        XCTAssertFalse(made)
        XCTAssertNil(account.failure)
        XCTAssertFalse(SyncStub.log.contains { $0.key == "POST churches" }, "nothing was created on the server")
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life", "Praise Church"])
        let band = await account.createBand(name: "The Wanderers", part: "Drums", freshSignIn: true)
        XCTAssertFalse(band)
        XCTAssertFalse(SyncStub.log.contains { $0.key == "POST churches" })
    }

    func testSomeoneAlreadySignedInWhoCreatesAnotherGroupStillCreatesIt() async {
        stubServer()
        let made = "DE38B3CF-4019-42AF-B2B2-5CA463ED2D9A"
        SyncStub.routes["POST churches"] = { _ in (200, self.churchJSON(made, "Second Church")) }
        SyncStub.routes["GET churches/\(made)/members"] = { _ in (200, self.members(self.team)) }
        SyncStub.routes["GET churches/\(made)/teams"] = { _ in (200, #"[{"name":"Band","archived":false,"memberIDs":["\#(self.me)"],"id":"\#(self.team)"}]"#) }
        SyncStub.routes["GET churches/\(made)/invites"] = { _ in (200, "[]") }
        SyncStub.routes["POST churches/\(made)/invites"] = { _ in
            (200, #"{"expiresAt":"2026-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(self.team)"}"#)
        }
        let (account, _, _) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        let created = await account.createChurch(name: "Second Church", country: "NL", ccli: "", team: "Band", freshSignIn: false)
        XCTAssertTrue(created, account.failure ?? "")
        XCTAssertTrue(SyncStub.log.contains { $0.key == "POST churches" })
    }

    // MARK: Groups and Library for a group not opened yet

    func testAGroupThePhoneHasNotOpenedShowsItsPeopleAndItsSongsInLibrary() async {
        stubServer()
        let (account, store, engine) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        await engine.syncNow()
        XCTAssertEqual(store.churchName, "New Life")
        let praiseInfo = store.groups.first { $0.church.name == "Praise Church" }
        XCTAssertEqual(praiseInfo?.members, 1)
        XCTAssertEqual(praiseInfo?.summary, "Church · 1 person · keys")
        let titles = store.librarySongs.filter { $0.owner != .starter }.map { "\($0.song.title)|\($0.owner.tag ?? "")" }.sorted()
        XCTAssertEqual(titles, ["Alleluia|New Life", "Draw Me Close|Praise Church"], "each group's songs once, none doubled")
        // Opening the group keeps what was read.
        await account.open(group: UUID(uuidString: praise)!)
        XCTAssertEqual(store.songs.map(\.title).filter { $0 == "Draw Me Close" }.count, 1)
    }

    func testAGroupWhoseMembersAreNotReadYetShowsNoCountInsteadOfZeroPeople() {
        let info = GroupInfo(
            church: ChurchDTO(id: UUID(), name: "Praise Church", country: "NL", ccliLicenceNumber: nil, role: .churchAdmin), members: 0, myPart: nil,
            isOpen: false)
        XCTAssertEqual(info.summary, "Church")
    }

    // MARK: An answer for one group stays with it

    func testAnAnswerForTheGroupThatWasOpenIsNotPutIntoTheGroupOpenedWhileItWasAway() async {
        stubServer()
        let (account, store, engine) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        let other = UUID(uuidString: praise)!
        // The person opens Praise Church while New Life's answer is still on its way.
        let original = SyncStub.routes["GET churches/\(newLife)/changes"]!
        SyncStub.routes["GET churches/\(newLife)/changes"] = { body in
            store.open(group: other)
            return original(body)
        }
        await engine.syncNow()
        XCTAssertEqual(store.churchName, "Praise Church")
        XCTAssertEqual(store.songs.map(\.title).filter { $0 == "Alleluia" }.count, 0, "New Life's song is not in Praise Church's rows")
        SyncStub.routes["GET churches/\(newLife)/changes"] = original
        await engine.syncNow()
        XCTAssertEqual(store.librarySongs.filter { $0.song.title == "Alleluia" }.count, 1, "and the next round lists it once in Library, under its own group")
        XCTAssertEqual(store.songs.map(\.title).filter { $0 == "Alleluia" }.count, 0)
    }

    // MARK: Leaving

    private func snapshot(members: [MemberDTO], role: ServerRole) -> AccountSnapshot {
        let user = UserDTO(id: UUID(uuidString: me)!, displayName: "Roj", ageConfirmed16: true)
        let church = ChurchDTO(id: UUID(uuidString: newLife)!, name: "New Life", country: "NL", ccliLicenceNumber: nil, role: role)
        return AccountSnapshot(user: user, church: church, members: members)
    }
    private func member(_ id: String, _ role: ServerRole) -> MemberDTO {
        MemberDTO(userID: UUID(uuidString: id)!, displayName: "x", role: role, teamIDs: [], part: nil)
    }

    func testTheLastPersonMayLeaveAndTheGroupIsDeletedOthersMustStillHandOver() {
        let other = "5A5A5A5A-4019-42AF-B2B2-5CA463ED2D9A"
        XCTAssertEqual(LeaveRule.of(snapshot(members: [member(me, .churchAdmin)], role: .churchAdmin)), .deletesGroup)
        XCTAssertEqual(LeaveRule.of(snapshot(members: [member(me, .churchAdmin), member(other, .member)], role: .churchAdmin)), .handOverFirst)
        XCTAssertEqual(LeaveRule.of(snapshot(members: [member(me, .churchAdmin), member(other, .churchAdmin)], role: .churchAdmin)), .leave)
        XCTAssertEqual(LeaveRule.of(snapshot(members: [member(me, .member), member(other, .churchAdmin)], role: .member)), .leave)
        XCTAssertEqual(LeaveRule.of(snapshot(members: [], role: .churchAdmin)), .handOverFirst, "a list not read yet never claims the group is empty")
    }

    func testLeavingAsTheLastPersonTakesTheGroupOffThisPhone() async {
        stubServer()
        SyncStub.routes["POST churches/\(newLife)/leave"] = { _ in (204, "") }
        let (account, store, _) = model()
        await account.signInForTest(id: "roj", name: "Roj")
        SyncStub.routes["GET churches"] = { _ in (200, "[\(self.churchJSON(self.praise, "Praise Church"))]") }
        let left = await account.leaveChurch()
        XCTAssertTrue(left, account.failure ?? "")
        XCTAssertEqual(store.groups.map(\.church.name), ["Praise Church"])
        XCTAssertEqual(store.churchName, "Praise Church")
    }
}
