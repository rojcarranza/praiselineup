import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-399, from the PLS-374 audit and the PLS-492 plan): one value, `Session`, says who is signed in and which group is open,
/// and one list, `GroupRows`, says what a group owns. A server that ends a session hides the person's groups and never drops them; the same
/// person signing in again gets their unsent changes back; a different person never gets them; a failed read of the groups is retried, never
/// mistaken for "no groups". The server is replaced by canned answers in the shapes `AccountTests` uses.
@MainActor
final class SessionTests: XCTestCase {
    private var dir: URL!
    private var practiceDefaults: UserDefaults!
    private let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
    private let otherUserID = "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A"
    private let churchID = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"
    private let bandID = "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A"
    private let teamID = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-session-\(UUID().uuidString)", isDirectory: true)
        practiceDefaults = try XCTUnwrap(UserDefaults(suiteName: dir.lastPathComponent))
        StubServer.reset()
    }
    override func tearDown() async throws {
        practiceDefaults.removePersistentDomain(forName: dir.lastPathComponent)
        try? FileManager.default.removeItem(at: dir)
    }

    private func model(token: String? = nil, practice: PracticeModel? = nil) -> (AccountModel, Store, MemorySessionStorage) {
        let store = Store(directory: dir)
        let storage = MemorySessionStorage(token: token)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, practice: practice, storage: storage, baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        return (account, store, storage)
    }

    private func user(_ id: String, _ name: String) -> String { #"{"ageConfirmed16":true,"displayName":"\#(name)","id":"\#(id)"}"# }

    /// The test server with Anna in one church, as `AccountTests.stubLeaderServer` answers.
    private func stubServer(as id: String? = nil, name: String = "Anna Visser") {
        let id = id ?? userID
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user(id, name)),"token":"tok"}"#),
            "GET me": (200, user(id, name)),
            "GET churches": (200, #"[{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}]"#),
            "GET churches/\(churchID)/members": (200, #"[{"teamIDs":["\#(teamID)"],"role":"church_admin","displayName":"\#(name)","userID":"\#(id)"}]"#),
            "GET churches/\(churchID)/teams": (200, #"[{"name":"Sunday band","archived":false,"memberIDs":["\#(id)"],"id":"\#(teamID)"}]"#),
            "GET churches/\(churchID)/invites": (
                200, #"[{"expiresAt":"2099-11-06T08:51:17Z","code":"RT4MWL","role":"member","usedCount":0,"teamID":"\#(teamID)"}]"#
            ),
            "GET churches/\(churchID)": (200, #"{"name":"New Life Church","id":"\#(churchID)","role":"leader","country":"NL"}"#),
            "DELETE me/session": (204, ""),
        ]
    }

    private func song(_ id: String, own: Bool) -> Song {
        var song = Song(id: id, title: id, artist: "A", key: "D", time: "4/4", bpm: 70, chordPro: "{title: \(id)}\n[D]La")
        song.own = own ? true : nil
        return song
    }

    /// Every field of `GroupRows` filled, so a field added later that this skips shows as empty in the assertions below.
    private func filledRows() -> GroupRows {
        var sync = SyncState(churchID: UUID(uuidString: churchID)!)
        sync.songVersions["group-song"] = 3
        sync.move(.enqueue(.song("group-song")))
        let marks = ReadyMarks().after(.marked(date: "sun-1", song: "group-song"))
        return GroupRows(
            songs: [song("group-song", own: false)], services: [GroupDate(id: "sun-1", date: Date(timeIntervalSince1970: 1_800_000_000))],
            lineups: ["sun-1": Lineup(entries: [LineupEntry(songID: "group-song")])], readyMarks: marks, teamBpm: ["group-song": 80],
            dismissedAnnouncement: "Rehearsal moved", team: TeamState(posts: SampleTeam.posts(now: .now)), sync: sync,
            sharedInk: ["group-song": [InkLayer(key: "D", capo: 0, lyricsOnly: false, author: "Daniel")]],
            sharedLineNotes: ["group-song": [LineNote(section: 0, line: 1, text: "Watch the bridge", author: "Daniel")]])
    }

    // MARK: The pure session

    func testTheSessionMovesAsTheServerAndThePersonDecide() {
        let me = UUID()
        let group = UUID()
        XCTAssertEqual(Session.signedOut.after(.signedIn(user: me)), .loadingGroups(user: me))
        XCTAssertEqual(Session.loadingGroups(user: me).after(.groupsRead(hasGroups: false)), .noGroups(user: me))
        XCTAssertEqual(Session.loadingGroups(user: me).after(.groupsRead(hasGroups: true)), .loadingGroups(user: me), "groups exist but none is open yet")
        XCTAssertEqual(Session.loadingGroups(user: me).after(.account(user: me, open: group)), .inGroup(user: me, open: group))
        XCTAssertEqual(Session.inGroup(user: me, open: group).after(.lostOpenGroup), .noGroups(user: me))
        XCTAssertEqual(Session.inGroup(user: me, open: group).after(.ended), .ended(user: me))
        XCTAssertEqual(Session.signedOut.after(.ended), .signedOut, "nobody was signed in, so nobody's session ended")
        XCTAssertEqual(Session.ended(user: me).after(.signedIn(user: me)), .loadingGroups(user: me))
        XCTAssertEqual(Session.ended(user: me).after(.signedOut), .signedOut)
        XCTAssertFalse(Session.ended(user: me).isSignedIn)
        XCTAssertFalse(Session.signedOut.isSignedIn)
        XCTAssertTrue(Session.loadingGroups(user: me).isSignedIn)
    }

    func testAnAccountReadsAsASessionBeforeTheSessionWasSaved() {
        let me = UserDTO(id: UUID(), displayName: "Anna", ageConfirmed16: true)
        XCTAssertEqual(Session.derived(from: nil), .signedOut)
        XCTAssertEqual(Session.derived(from: AccountSnapshot(user: me)), .noGroups(user: me.id))
    }

    // MARK: One list of a group's rows

    func testEveryRowStaysWithItsGroupAndEveryRowLeavesWithClearRows() throws {
        let rows = filledRows()
        for child in Mirror(reflecting: rows).children {
            let empty = (child.value as? [Any])?.isEmpty ?? (child.value as? [String: Any])?.isEmpty ?? false
            XCTAssertFalse(empty || "\(child.value)" == "nil", "the fixture fills \(child.label ?? "?") so this test sees a field that is skipped")
        }
        let user = UserDTO(id: UUID(), displayName: "Anna", ageConfirmed16: true)
        func church(_ id: String, _ name: String) -> GroupDTO {
            GroupDTO(id: UUID(uuidString: id)!, name: name, country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
        }
        var state = SavedState()
        state.account = AccountSnapshot(user: user, church: church(churchID, "New Life Church"))
        state.customSongs = [song("mine", own: true)]
        state.currentRows = rows
        XCTAssertEqual(state.customSongs.map(\.id).sorted(), ["group-song", "mine"])
        state.account = AccountSnapshot(user: user, church: church(bandID, "The Wanderers"))
        XCTAssertEqual(state.currentRows, GroupRows(team: TeamState()), "the group that opens has none of the other's rows")
        XCTAssertEqual(state.customSongs.map(\.id), ["mine"], "this person's own song stays")
        XCTAssertEqual(state.groups[churchID]?.rows, rows, "and the other group holds every one that was put in")
        state.account = AccountSnapshot(user: user, church: church(churchID, "New Life Church"))
        XCTAssertEqual(state.currentRows, rows)

        state.clearRows()
        XCTAssertEqual(state.customSongs.map(\.id), ["mine"])
        XCTAssertEqual(state.currentRows, GroupRows(team: TeamState()), "clearing leaves every row empty")
        XCTAssertEqual(state.groups[churchID]?.rows, GroupRows(team: TeamState()))
    }

    func testEveryRowOfTheOpenGroupIsSavedAndReadBack() throws {
        let rows = filledRows()
        var state = SavedState()
        let church = GroupDTO(
            id: UUID(uuidString: churchID)!, name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
        state.account = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Anna", ageConfirmed16: true), church: church)
        state.currentRows = rows
        let back = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.currentRows, rows, "a field of GroupRows that church.json does not carry for the open group fails here")
    }

    func testRowsLeftAtTheTopOfAFileAfterAnEndedSessionGoBackToTheirGroup() {
        let id = UUID(uuidString: churchID)!
        let church = GroupDTO(id: id, name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
        let user = UserDTO(id: UUID(), displayName: "Anna", ageConfirmed16: true)
        var state = SavedState()
        state.groups[churchID] = ParkedGroup(church: church, owner: user.id)
        let rows = filledRows()
        state.looseRows = rows
        state.account = AccountSnapshot(user: user, church: church)
        XCTAssertEqual(state.currentRows, rows, "a build before sessions were kept saved the ended group's rows at the top level")
    }

    func testAGroupWithNoOwnerIsNotSeenByTheNextPersonWhenItWasOpenAtTheEnd() {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        let band = store.groups.first { !$0.isOpen }!.id
        store.open(group: band)
        store.endSession()
        let other = AccountSnapshot(user: UserDTO(id: UUID(), displayName: "Ben", ageConfirmed16: true))
        store.startSession(other)
        XCTAssertTrue(store.state.groups.isEmpty, "the open group at the end belongs to the person who had it, so it leaves with them")
        XCTAssertTrue(store.groupsWithWaitingChanges.isEmpty)
    }

    // MARK: Saved files

    /// The parked group as a build before `GroupRows` saved it: each row beside the others, no owner.
    private func legacyParkedJSON(for group: ParkedGroup) throws -> Data {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(group)) as? [String: Any])
        let rows = try XCTUnwrap(json.removeValue(forKey: "rows") as? [String: Any])
        json.merge(rows) { first, _ in first }
        json["owner"] = nil
        return try JSONSerialization.data(withJSONObject: json)
    }

    func testAParkedGroupSavedBeforeGroupRowsStillReadsAndSavesInTheNewShape() throws {
        var group = ParkedGroup(
            church: GroupDTO(id: UUID(uuidString: churchID)!, name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church))
        group.rows = filledRows()
        let old = try legacyParkedJSON(for: group)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: old) as? [String: Any]).keys
        XCTAssertTrue(keys.contains("songs") && keys.contains("sharedInk") && !keys.contains("rows"), "the fixture is the old shape")
        let read = try JSONDecoder().decode(ParkedGroup.self, from: old)
        XCTAssertEqual(read.rows, group.rows, "every row is read from where it was")
        XCTAssertNil(read.owner, "a group saved before belongs to whoever is signed in")
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(read)) as? [String: Any])
        XCTAssertNotNil(saved["rows"])
        XCTAssertNil(saved["songs"], "the old keys are not written again")
    }

    func testAStoreSavedBeforeTheSessionHeldItReadsAsTheSessionItImplied() throws {
        let store = Store(directory: dir)
        store.setAccount(
            AccountSnapshot(
                user: UserDTO(id: UUID(), displayName: "Anna", ageConfirmed16: true),
                church: GroupDTO(id: UUID(uuidString: churchID)!, name: "New Life Church", country: "NL", ccliLicenceNumber: nil, role: .member, kind: .church)
            ))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("church.json"))) as? [String: Any])
        XCTAssertNotNil(json["sessionState"])
        json["sessionState"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: dir.appendingPathComponent("church.json"))
        XCTAssertEqual(Store(directory: dir).state.session, .inGroup(user: store.account!.user.id, open: UUID(uuidString: churchID)!))
    }

    // MARK: A session the server ends

    /// Fault 1 of PLS-399: the session expires, the same person signs in, and their unsent changes were gone.
    func testASessionTheServerEndsKeepsTheUnsentChangesForTheSamePerson() async throws {
        stubServer()
        let (account, store, storage) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate { $0.customSongs += [self.song("mine", own: true), self.song("group-song", own: false)] }
        store.mutate { $0.sync?.songVersions["group-song"] = 2 }
        store.enqueue(.song("group-song"))
        XCTAssertEqual(store.outbox.waiting.count, 1)

        account.signOut()
        XCTAssertEqual(store.state.session, .ended(user: UUID(uuidString: userID)!))
        XCTAssertNil(storage.token)
        XCTAssertTrue(store.groups.isEmpty, "the group is hidden while nobody is signed in")
        XCTAssertEqual(store.librarySongs.map(\.song.id), ["mine"], "and so are its songs, on the Just me tabs")
        XCTAssertEqual(store.state.parked[churchID]?.songs.map(\.id), ["group-song"], "but they stay on the phone, never dropped")
        XCTAssertEqual(store.state.parked[churchID]?.sync?.outbox.count, 1, "with the change that was waiting to be sent")

        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: churchID)!))
        XCTAssertTrue(store.songs.contains { $0.id == "group-song" }, "the unsent song is back")
        XCTAssertEqual(store.outbox.waiting.count, 1, "and the change still waits to be sent")
        XCTAssertTrue(store.state.parked.isEmpty, "nothing is left parked once the group is open again")
    }

    /// Fault 5 of PLS-399: after the server ends a session, a different person who signs in got the old group's unsent songs queued to their own group.
    func testADifferentPersonSigningInNeverGetsTheOldGroupsUnsentChanges() async {
        stubServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate {
            $0.customSongs.append(self.song("group-song", own: false))
            $0.sync?.songVersions["group-song"] = 2
        }
        store.enqueue(.song("group-song"))
        account.signOut()

        stubServer(as: otherUserID, name: "Daniel Bakker")
        await account.signInForTest(id: "daniel", name: "Daniel Bakker")
        XCTAssertFalse(store.songs.contains { $0.id == "group-song" }, "Anna's unsent song is not Daniel's")
        XCTAssertTrue(store.outbox.waiting.isEmpty, "and is not queued to the group he is in")
        XCTAssertTrue(store.state.parked.isEmpty)
    }

    /// After the server ends Anna's session, Daniel signs in on the same phone: her private drawings and line notes on the group's songs
    /// are not shown to him as his own (VISION.md: personal marks stay private), and her notes on her own songs stay with those songs.
    func testADifferentPersonSigningInNeverSeesTheOldPersonsMarksOnGroupSongs() async {
        stubServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate {
            $0.customSongs += [self.song("mine", own: true), self.song("group-song", own: false)]
            $0.ink = ["group-song": [InkLayer(key: "D", capo: 0, lyricsOnly: false)]]
            $0.lineNotes = ["mine": [LineNote(section: 0, line: 0, text: "mine")], "group-song": [LineNote(section: 0, line: 0, text: "Anna's")]]
            $0.groupGuide = [self.churchID: GettingStartedState(hidden: true)]
        }
        account.signOut()
        XCTAssertNotNil(store.state.ink["group-song"], "the same person signing in again would still find them")

        stubServer(as: otherUserID, name: "Daniel Bakker")
        await account.signInForTest(id: "daniel", name: "Daniel Bakker")
        XCTAssertNil(store.ink("group-song", key: "D", capo: 0, lyricsOnly: false), "Anna's drawing is not Daniel's")
        XCTAssertTrue(store.lineNotes("group-song").isEmpty, "nor are her line notes")
        XCTAssertNotEqual(store.state.groupGuide[churchID]?.hidden, true, "nor her choice to hide the group's guide")
    }

    /// The same person signing in again after the server ended their session finds their marks on the group's songs.
    func testTheSamePersonSigningInAgainKeepsTheirMarksOnGroupSongs() async {
        stubServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate {
            $0.customSongs.append(self.song("group-song", own: false))
            $0.lineNotes = ["group-song": [LineNote(section: 0, line: 0, text: "Anna's")]]
        }
        account.signOut()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.lineNotes("group-song").map(\.text), ["Anna's"])
    }

    /// Issue #1521: when another person signs in on a phone, after Sign out with the songs kept or after the server ended the sign-in, the
    /// last person's practice days are gone; when the same person signs in again they stay.
    func testPracticeDaysStayForTheSamePersonAndLeaveWhenAnotherSignsIn() async throws {
        let wednesday = try XCTUnwrap(PracticeDay(key: "2026-11-11"))
        let ways: [(name: String, leave: (AccountModel) async -> Void)] = [
            ("Sign out, keep my songs", { await $0.signOut(.keepSongs) }),
            ("a sign-in the server ended", { $0.signOut() }),
        ]
        for way in ways {
            let practice = PracticeModel(defaults: practiceDefaults)
            let (account, _, _) = model(practice: practice)
            stubServer()
            await account.signInForTest(id: "anna", name: "Anna Visser")
            practice.send(.played(song: "abide", seconds: PracticeLog.practisedSeconds, day: wednesday))
            await way.leave(account)
            await account.signInForTest(id: "anna", name: "Anna Visser")
            XCTAssertTrue(practice.log.isPractiseDay(wednesday), "Anna's day is there when she comes back after \(way.name)")

            await way.leave(account)
            stubServer(as: otherUserID, name: "Daniel Bakker")
            await account.signInForTest(id: "daniel", name: "Daniel Bakker")
            XCTAssertTrue(account.isSignedIn)
            XCTAssertFalse(practice.log.isPractiseDay(wednesday), "Daniel sees Anna's day after \(way.name)")
        }
    }

    /// The same words of issue #1521 on a phone whose app is updated while Anna is signed in, or after the server ended her sign-in: the days
    /// it holds name nobody, and are still hers when Daniel signs in.
    func testPracticeDaysFromBeforeTheUpdateLeaveWhenAnotherSignsIn() async throws {
        let wednesday = try XCTUnwrap(PracticeDay(key: "2026-11-11"))
        for endsFirst in [false, true] {
            stubServer()
            let (before, _, _) = model()
            await before.signInForTest(id: "anna", name: "Anna Visser")
            if endsFirst { before.signOut() }
            let practice = PracticeModel(defaults: practiceDefaults)
            practice.forget()
            practice.send(.played(song: "abide", seconds: PracticeLog.practisedSeconds, day: wednesday))

            let (account, _, _) = model(token: endsFirst ? nil : "tok", practice: practice)
            XCTAssertTrue(practice.log.isPractiseDay(wednesday), "the update keeps Anna's day")
            if !endsFirst { await account.signOut(.keepSongs) }
            stubServer(as: otherUserID, name: "Daniel Bakker")
            await account.signInForTest(id: "daniel", name: "Daniel Bakker")
            XCTAssertFalse(practice.log.isPractiseDay(wednesday), "Daniel sees Anna's day, signed out first: \(!endsFirst)")
        }
    }

    /// Fault 4 of PLS-399 and the owner's answer `landing: just-me`.
    func testAJustMePlayerWhoJoinedAGroupLandsOnJustMeWithTheirSongsAfterSignOutAndAfterAnEndedSession() async {
        stubServer()
        let (account, store, _) = model()
        store.startJustMe()
        store.mutate { $0.customSongs.append(self.song("mine", own: true)) }
        await account.signInForTest(id: "anna", name: "Anna Visser")
        store.mutate { $0.customSongs.append(self.song("group-song", own: false)) }
        XCTAssertFalse(store.isJustMe, "in a group")

        account.signOut()
        XCTAssertTrue(store.isJustMe, "the server ended the session: Just me tabs")
        XCTAssertEqual(store.librarySongs.filter { !$0.song.starter }.map(\.song.id), ["mine"], "holding their songs and none of the old group's")

        await account.signInForTest(id: "anna", name: "Anna Visser")
        await account.signOut(.keepSongs)
        XCTAssertNotNil(store.identity, "Sign out, keep my songs lands a person who began as Just me on Just me, not Welcome")
        XCTAssertTrue(store.isJustMe)
        XCTAssertEqual(store.librarySongs.filter { !$0.song.starter }.map(\.song.id), ["mine"])
    }

    /// Fault 7 of PLS-399: Sign out, keep my songs kept teammates' shared note texts and the notes on group songs.
    func testSigningOutKeepingSongsLeavesNoTeammateNotesOrNotesOnGroupSongs() async {
        stubServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let rows = filledRows()
        store.mutate {
            $0.customSongs += [self.song("mine", own: true), self.song("group-song", own: false)]
            $0.sharedInk = rows.sharedInk
            $0.sharedLineNotes = rows.sharedLineNotes
            $0.lineNotes = ["mine": [LineNote(section: 0, line: 0, text: "mine")], "group-song": [LineNote(section: 0, line: 0, text: "group")]]
        }
        await account.signOut(.keepSongs)
        XCTAssertTrue(store.state.sharedLineNotes.isEmpty)
        XCTAssertTrue(store.state.sharedInk.isEmpty)
        XCTAssertEqual(Set(store.state.lineNotes.keys), ["mine"])
    }

    /// Intent (issue #1496): a phone where somebody signed out with 0.7 or earlier still holds their settings and saved versions of the group's
    /// songs, and nobody who signs in there after the update sees them. What a Just me player made of their own and the starter songs stays.
    func testTheFirstSignInAfterASignOutByAnOlderVersionClearsWhatThatLeft() async throws {
        stubServer()
        let (account, store, _) = model()
        let groupSong = "4A0DB1BB-1B66-40CF-BFFC-602ED1A59F03"
        let starter = try XCTUnwrap(SampleGroup.bundled.first).id
        store.startJustMe()
        store.mutate {
            $0.customSongs.append(self.song("mine", own: true))
            for (id, capo) in ["mine": 1, starter: 2, groupSong: 3] { $0.prefs[id, default: SongPrefs()].capo = capo }
            $0.revisions = ["mine": [SongRevision(song: self.song("mine", own: true))], groupSong: [SongRevision(song: self.song(groupSong, own: false))]]
            $0.ink = [starter: [InkLayer(key: "D", capo: 2, lyricsOnly: false)]]
        }
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.state.prefs.mapValues(\.capo), ["mine": 1, starter: 2])
        XCTAssertEqual(store.state.revisions?.keys.sorted(), ["mine"])
        XCTAssertNotNil(store.state.ink[starter])
    }

    // MARK: Groups

    /// Fault 3 of PLS-399: a person removed from their open group but still in another was thrown out to first run.
    func testRemovedFromTheOpenGroupButInAnotherOpensTheOther() async {
        stubServer()
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        let band = GroupDTO(id: UUID(uuidString: bandID)!, name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .member, kind: .band)
        store.mutate { $0.parked = [self.bandID: ParkedGroup(church: band, owner: UUID(uuidString: self.userID))] }
        store.reconcileGroups([band])
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: bandID)!))
        XCTAssertEqual(store.account?.church?.name, "The Wanderers")
        XCTAssertNotNil(store.identity, "they are not thrown out to first run")
    }

    // MARK: Signed in

    /// Fault 2 of PLS-399: signing in worked and reading the groups failed, so first run asked "How will you play?" and Create made a second group.
    func testAFailedReadOfTheGroupsStaysLoadingAndCreateMakesNothing() async {
        stubServer()
        StubServer.routes["GET churches"] = (503, #"{"error":true,"reason":"Try again later"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.state.session, .loadingGroups(user: UUID(uuidString: userID)!), "not noGroups: the person may have groups")
        XCTAssertTrue(account.isSignedIn)
        XCTAssertTrue(account.isLoadingGroups)

        let made = await account.createGroup(name: "Second Church", country: "NL", ccli: "", team: "Band")
        XCTAssertFalse(made)
        XCTAssertFalse(StubServer.log.contains("POST churches"), "no second group is made while the list is unread")

        StubServer.routes["GET churches"] = (200, #"[{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}]"#)
        let loaded = await account.loadGroups()
        XCTAssertTrue(loaded, account.failure ?? "")
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: churchID)!))
        XCTAssertFalse(account.isLoadingGroups)
    }

    /// The sign-in from the Create form succeeds but the read of the groups fails, so the person stays on the form and taps Create again,
    /// now signed in: the groups the server lists this time open, and no second group is made.
    private func createAgainAfterAFailedRead(on form: FirstRunStep, _ create: (AccountModel) async -> Bool) async {
        stubServer()
        StubServer.routes["GET churches"] = (503, #"{"error":true,"reason":"Try again later"}"#)
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertTrue(account.isLoadingGroups)
        var flow = FirstRunFlow(route: form, identity: false, signedIn: true)

        StubServer.routes["GET churches"] = (200, #"[{"name":"New Life Church","id":"\#(churchID)","role":"church_admin","country":"NL"}]"#)
        let made = await create(account)
        FirstRunMade.report(made, account: account) { _ = flow.handle($0) }
        XCTAssertFalse(StubServer.log.contains("POST churches"), "the person already has a group: nothing new is made")
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: churchID)!))
        XCTAssertEqual(flow.page, .closed, "their group opens, and first run never says it made one or asks to invite a team to it")
    }

    func testCreatingAChurchAgainAfterAFailedReadOpensTheGroupThePersonHas() async {
        await createAgainAfterAFailedRead(on: .create) { await $0.createGroup(name: "Second Church", country: "NL", ccli: "", team: "Band") }
    }

    func testStartingABandAgainAfterAFailedReadOpensTheGroupThePersonHas() async {
        await createAgainAfterAFailedRead(on: .band) { await $0.createBand(name: "Second Band", part: "Drums") }
    }

    func testAnAnswerOfNoGroupsIsNoGroups() async {
        stubServer()
        StubServer.routes["GET churches"] = (200, "[]")
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.state.session, .noGroups(user: UUID(uuidString: userID)!))
        XCTAssertFalse(account.isLoadingGroups)
    }

    // MARK: A song saved while no group is open

    /// Saves a song to Mine in the share panel, and the app picks it up as it comes to the front, which it also does on the Welcome pages.
    private func shareToMine(_ song: Song, _ store: Store) throws {
        let folder = dir.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ShareHandOff.write(SharedSongFile(song: song, target: .mine, savedAt: Date(timeIntervalSince1970: 1)), in: folder)
        XCTAssertEqual(store.pickUpSharedSongs(in: folder), 1)
    }

    /// Signs Anna in with the server's list of groups answering `list`, saves one song from the share panel and one through Add song, and
    /// opens her church with `open`. Both songs must be hers, now and after a relaunch, and the church's server must hear of neither.
    private func saveSongsThenOpenAGroup(
        list: (Int, String), as state: Session, _ open: (AccountModel) async -> Bool, line: UInt = #line
    ) async throws {
        stubServer()
        let listed = StubServer.routes["GET churches"]
        StubServer.routes["GET churches"] = list
        let (account, store, _) = model()
        await account.signInForTest(id: "anna", name: "Anna Visser")
        XCTAssertEqual(store.state.session, state, line: line)
        try shareToMine(song("shared", own: false), store)
        XCTAssertTrue(store.add(song("typed", own: false)), line: line)

        StubServer.routes["GET churches"] = listed
        let opened = await open(account)
        XCTAssertTrue(opened, account.failure ?? "", line: line)
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: churchID)!), line: line)
        for (when, held) in [("once the group is open", store), ("after a relaunch", Store(directory: dir))] {
            for id in ["shared", "typed"] {
                XCTAssertEqual(held.song(id)?.chordPro, "{title: \(id)}\n[D]La", "the \(id) song, \(when)", line: line)
                XCTAssertEqual(held.song(id)?.own, true, "the \(id) song is theirs, \(when)", line: line)
                XCTAssertFalse(held.outbox.contains(.song(id)), "the \(id) song is not sent to the group, \(when)", line: line)
            }
        }
    }

    /// Intent (docs/ARCHITECTURE.md rule R30, "every song of your own"): a song saved by a signed-in person in no group was lost at the relaunch after
    /// the server listed a group for them, such as one they joined on another device.
    func testSongsSavedInNoGroupAreKeptWhenTheServerListsAGroup() async throws {
        try await saveSongsThenOpenAGroup(list: (200, "[]"), as: .noGroups(user: UUID(uuidString: userID)!)) { account in
            await account.restore()
            return account.failure == nil
        }
    }

    /// Intent (R30): the same person joins a group with a code on this phone, and the group took the song.
    func testSongsSavedInNoGroupStayTheirOwnWhenTheyJoinOne() async throws {
        try await saveSongsThenOpenAGroup(list: (200, "[]"), as: .noGroups(user: UUID(uuidString: userID)!)) { account in
            StubServer.routes["POST invites/RT4MWL/accept"] = (
                200, #"{"name":"New Life Church","id":"\#(self.churchID)","role":"church_admin","country":"NL"}"#
            )
            return await account.join(code: "RT4-MWL")
        }
    }

    /// Intent (R30): the same while the list of groups could not be read yet, and Try again then finds their group.
    func testSongsSavedBeforeTheGroupsAreReadStayTheirOwn() async throws {
        try await saveSongsThenOpenAGroup(
            list: (503, #"{"error":true,"reason":"Try again later"}"#), as: .loadingGroups(user: UUID(uuidString: userID)!)
        ) { await $0.loadGroups() }
    }

    /// Leaves a file as version 0.7.0 left it, with a shared song saved as nobody's (`own` nil), then opens it as the first launch after the
    /// update does, and `open` brings Anna's church. The song must be hers, now and after a relaunch.
    private func updateWithASongOfNobodys(signedIn: Bool, _ open: (AccountModel) async -> Void, line: UInt = #line) async throws {
        stubServer()
        let listed = StubServer.routes["GET churches"]
        StubServer.routes["GET churches"] = (200, "[]")
        let (before, old, storage) = model()
        if signedIn { await before.signInForTest(id: "anna", name: "Anna Visser") }
        XCTAssertNil(old.identity, "the Welcome pages show", line: line)
        var saved = song("shared", own: false)
        saved.addedAt = Date(timeIntervalSince1970: 1_800_000_000.5)
        old.mutate { $0.customSongs.append(saved) }

        StubServer.routes["GET churches"] = listed
        let (account, store, _) = model(token: storage.token)
        await open(account)
        XCTAssertEqual(store.state.session, .inGroup(user: UUID(uuidString: userID)!, open: UUID(uuidString: churchID)!), line: line)
        for (when, held) in [("once the group is open", store), ("after a relaunch", Store(directory: dir))] {
            XCTAssertEqual(held.song("shared")?.chordPro, "{title: shared}\n[D]La", when, line: line)
            XCTAssertEqual(held.song("shared")?.own, true, when, line: line)
            XCTAssertFalse(held.outbox.contains(.song("shared")), "it is not sent to the group, \(when)", line: line)
        }
        XCTAssertEqual(
            store.ownSongsForSync().first { $0.id == "shared" }?.updatedAt, Date(timeIntervalSince1970: 1_800_000_000), "a send dates it by its save",
            line: line)
    }

    /// Intent (R30, the same loss after an update): the file of a signed-in person in no group still held such a song to lose.
    func testASongVersion070SavedInNoGroupIsTheirsAfterTheUpdate() async throws {
        try await updateWithASongOfNobodys(signedIn: true) { await $0.restore() }
    }

    /// Intent (R30): the same for a person who had not signed in yet when they shared the song.
    func testASongVersion070SavedBeforeTheSignInIsTheirsAfterTheUpdate() async throws {
        try await updateWithASongOfNobodys(signedIn: false) { await $0.signInForTest(id: "anna", name: "Anna Visser") }
    }

    /// Fault 6 of PLS-399: a token the Keychain kept across a reinstall counted as signed in for diagnostics and analytics.
    func testAKeptTokenWithNoPersonOnThePhoneIsNotSignedIn() async {
        stubServer()
        let (account, store, storage) = model(token: "kept-across-a-reinstall")  // secret-scan:allow
        XCTAssertEqual(store.state.session, .signedOut)
        XCTAssertFalse(account.isSignedIn, "a token alone is not a session")
        await account.restore()
        XCTAssertNil(storage.token, "and the stale token is forgotten")
    }
}
