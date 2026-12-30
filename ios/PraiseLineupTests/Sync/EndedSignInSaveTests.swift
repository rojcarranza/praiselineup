import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent: "A leader's change in Edit chart to a group's song, saved after the server ended their sign-in, is in the song and sent after the
/// same person signs in again, or the app asks about it", and the same for every other save a song's page makes, of an add, a change and a
/// removal. The page was opened while the group was open; by Save the phone knows that the sign-in ended, and the group is hidden.
@MainActor
final class EndedSignInSaveTests: SyncTestCase {
    private let onHoly = ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", offset: 0)
    private let theirsWords = "Holy theirs"

    private func leader() async -> (Store, AccountModel, SyncEngine) {
        let (store, account, engine) = await signedIn(role: "leader")
        await engine.syncNow()
        return (store, account, engine)
    }

    /// Edit chart as the song's page opens it, with one chord changed.
    private func edited(_ store: Store, _ id: String? = nil, scope: ChartEditSession.Scope = .all) -> ChartEditSession {
        let id = id ?? song
        var session = ChartEditSession(
            song: store.song(id)!, marks: store.marks(id), added: store.addedChords(id), scope: scope, base: store.songVersion(id))
        if scope == .all { session.changeChord(onHoly, to: "Bm") } else { session.setMark(.hide, on: onHoly) }
        return session
    }

    /// The server answers 401 from now on, and the phone hears it at its next launch or round.
    private func signInEnds(_ store: Store, _ account: AccountModel) async {
        let me = SyncStub.routes["GET me"]
        SyncStub.routes["GET me"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
        await account.restore()
        SyncStub.routes["GET me"] = me
        XCTAssertNil(store.account, "the phone knows that the sign-in ended")
        XCTAssertNil(store.song(song), "and hides the group's songs")
    }

    private func signInAgain(_ account: AccountModel) async { await account.signInForTest(id: "anna", name: "Anna Probe") }

    /// The bodies the server gets on a route from now on; each is answered with `answer`.
    private func sent(to route: String, _ answer: @escaping (Data) -> (Int, String)) -> () -> [[String: Any]] {
        nonisolated(unsafe) var bodies: [[String: Any]] = []
        SyncStub.routes[route] = { body in
            bodies.append((try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:])
            return answer(body)
        }
        return { bodies }
    }

    private func serverTakesTheSong(as version: Int = 2) -> () -> [[String: Any]] {
        sent(to: "PUT churches/\(church)/songs/\(song)") { [song] in (200, storedSong(from: $0, id: song, version: version)) }
    }

    private func theirs(version: Int) -> String {
        songJSON.replacingOccurrences(of: #""version":1"#, with: "\"version\":\(version)").replacingOccurrences(of: "[D]Holy", with: "[D]\(theirsWords)")
    }

    private func changes(songs: String) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs)]}"#
    }

    /// Nothing of a hidden group may reach a screen, the songs of no group or the person's own songs.
    private func assertHidden(_ store: Store, _ what: String, line: UInt = #line) {
        XCTAssertNil(store.song(song), "the group stays hidden, \(what)", line: line)
        XCTAssertNil(store.account, what, line: line)
        XCTAssertEqual(store.groups, [], what, line: line)
        XCTAssertEqual(store.state.looseRows.songs, [], "nothing is saved to no group, \(what)", line: line)
        XCTAssertEqual(store.state.ownSongs, [], what, line: line)
        XCTAssertEqual(store.conflicts.count, 0, "no question of a hidden group is up, \(what)", line: line)
    }

    // MARK: Edit chart

    func testAChartSavedAfterTheSignInEndedIsInTheSongAndSentWhenTheSamePersonSignsInAgain() async throws {
        for relaunched in [false, true] {
            let way = relaunched ? "after a relaunch" : "without a relaunch"
            var (store, account, engine) = await leader()
            var session = edited(store)
            await signInEnds(store, account)

            XCTAssertEqual(store.saveChart(&session), .saved(version: 1), way)
            XCTAssertFalse(session.hasChanges, way)
            assertHidden(store, way)

            if relaunched {
                store = Store(directory: dir)
                account = AccountModel(store: store, storage: MemorySessionStorage(token: nil), baseURL: account.api.baseURL, session: stubbedSession())
                engine = SyncEngine(store: store, account: account, clock: clock)
            }
            let puts = serverTakesTheSong()
            await signInAgain(account)
            let saved = "{title: Holy}\n{copyright: Public domain}\n[Bm]Holy"
            XCTAssertEqual(store.song(song)?.chordPro, saved, "the change is in the group's song before any sync, \(way)")
            await engine.syncNow()
            XCTAssertEqual(puts().map { $0["chordpro"] as? String }, [saved], way)
            XCTAssertEqual(puts().map { $0["baseVersion"] as? Int }, [1], "on the version the leader opened, \(way)")
            XCTAssertEqual(store.outbox, [], way)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    func testATeammatesChangeMeanwhileIsAskedAboutAfterTheNextSignIn() async throws {
        let (store, account, engine) = await leader()
        var session = edited(store)
        await signInEnds(store, account)
        _ = store.saveChart(&session)
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in
            (409, #"{"message":"The song changed on the server","server":\#(self.theirs(version: 2))}"#)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: self.theirs(version: 2))) }
        await signInAgain(account)
        await engine.syncNow()
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertEqual(question.mine.chordPro, "{title: Holy}\n{copyright: Public domain}\n[Bm]Holy")
        XCTAssertTrue(question.theirs.chordPro.contains(theirsWords))
    }

    /// The phone had heard of a teammate's change, or removal, before the sign-in ended: Save asks, and the question waits with the group.
    func testAQuestionSavedWhileTheGroupIsHiddenIsUpAfterTheNextSignIn() async throws {
        for removed in [false, true] {
            let way = removed ? "the song was removed" : "the song was changed"
            let (store, account, engine) = await leader()
            var session = edited(store)
            var news = theirs(version: 2)
            if removed { news = news.replacingOccurrences(of: #""archived":false"#, with: #""archived":false,"deletedAt":"2026-10-30T10:56:00Z""#) }
            SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: news)) }
            await engine.syncNow()
            await signInEnds(store, account)

            XCTAssertEqual(store.saveChart(&session, openedIn: UUID(uuidString: church)), .asked, way)
            assertHidden(store, way)
            await signInAgain(account)
            let question = try XCTUnwrap(store.conflicts.first, way)
            XCTAssertEqual(question.mine.chordPro, "{title: Holy}\n{copyright: Public domain}\n[Bm]Holy", way)
            XCTAssertEqual(question.state, removed ? .songGone : .open, way)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// The song's first save was answered while the page was open, so the group knows it by the server's id and the page by the phone's.
    func testAChartOpenedBeforeTheSongsFirstSaveWasAnsweredFollowsTheSong() async throws {
        let (store, account, engine) = await leader()
        let new = store.newSongID(ccli: nil, title: "Evening")
        store.saveEdited(Song(id: new, title: "Evening", artist: "Anna", key: "D", time: "4/4", bpm: 72, credits: ["Public domain"], chordPro: "[D]Evening"))
        var session = edited(store, new)
        let made = "BBBBBBBB-0000-4000-8000-000000000001"
        SyncStub.routes["POST churches/\(church)/songs"] = { (200, storedSong(from: $0, id: made)) }
        await engine.syncNow()
        await signInEnds(store, account)

        XCTAssertEqual(store.saveChart(&session), .saved(version: 2))
        assertHidden(store, "a song that was new")
        let puts = sent(to: "PUT churches/\(church)/songs/\(made)") { (200, storedSong(from: $0, id: made, version: 2)) }
        await signInAgain(account)
        await engine.syncNow()
        XCTAssertEqual(store.song(made)?.chordPro, "{artist: Anna}\n{copyright: Public domain}\n[Bm]Evening")
        XCTAssertEqual(puts().count, 1)
    }

    /// Somebody else signs in, with no group or with one of their own open: what the first person saved goes with their group, and a page that
    /// outlived it writes nothing and asks the second person's group nothing.
    func testTheNextPersonGetsNothingOfTheSave() async throws {
        let hope = "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"
        for grouped in [false, true] {
            let way = grouped ? "with a group of their own" : "with no group"
            let (store, account, engine) = await leader()
            var session = edited(store)
            var late = session
            await signInEnds(store, account)
            _ = store.saveChart(&session, openedIn: UUID(uuidString: church))
            let ben = #"{"ageConfirmed16":true,"displayName":"Ben","id":"\#(other)"}"#
            SyncStub.routes["POST auth/test"] = { _ in (200, #"{"user":\#(ben),"token":"tok2"}"#) }
            SyncStub.routes["GET me"] = { _ in (200, ben) }
            SyncStub.routes["GET churches"] = { _ in (200, grouped ? #"[{"name":"Hope","id":"\#(hope)","role":"leader","country":"NL"}]"# : "[]") }
            SyncStub.routes["GET churches/\(hope)/members"] = { [other] _ in
                (200, #"[{"teamIDs":[],"role":"leader","displayName":"Ben","userID":"\#(other)"}]"#)
            }
            SyncStub.routes["GET churches/\(hope)/changes"] = { _ in (200, self.changes(songs: "")) }
            for list in ["teams", "invites", "sundays"] { SyncStub.routes["GET churches/\(hope)/\(list)"] = { _ in (200, "[]") } }
            await account.signInForTest(id: "ben", name: "Ben")

            let writes = await requests { await engine.syncNow() }.filter { !$0.hasPrefix("GET") }
            XCTAssertEqual(writes, [], way)
            XCTAssertEqual(store.account?.church?.id, grouped ? UUID(uuidString: hope) : nil, way)
            XCTAssertNil(store.song(song), way)
            XCTAssertEqual(store.revisions(of: song), [], way)
            XCTAssertEqual(store.saveChart(&late, openedIn: UUID(uuidString: church)), .nothing, way)
            XCTAssertFalse(store.saveAsNew(&late, openedIn: UUID(uuidString: church)), way)
            XCTAssertEqual(store.conflicts.count, 0, way)
            XCTAssertEqual(store.state.ownSongs + store.state.looseRows.songs, [], way)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// The person signs out by choice under the page, so none of their groups is on the phone. A song in a group's library stays in that group
    /// (docs/PRD.md, section 6.6, rule 2): its words are saved nowhere else, and the same change can be saved once the group is back.
    func testAChartWhoseGroupLeftThePhoneIsSavedNowhereElse() async throws {
        let (store, account, engine) = await leader()
        var session = edited(store)
        await account.signOut(.keepSongs)
        XCTAssertEqual(store.saveChart(&session, openedIn: UUID(uuidString: church)), .nothing)
        XCTAssertFalse(store.saveAsNew(&session, openedIn: UUID(uuidString: church)))
        assertHidden(store, "after signing out")
        XCTAssertTrue(session.hasChanges, "the change does not read as saved")

        let puts = serverTakesTheSong()
        await signInAgain(account)
        await engine.syncNow()
        XCTAssertEqual(store.saveChart(&session, openedIn: UUID(uuidString: church)), .saved(version: 1))
        await engine.syncNow()
        XCTAssertEqual(puts().map { ($0["chordpro"] as? String)?.contains("[Bm]Holy") }, [true])
        XCTAssertEqual(store.state.ownSongs, [])
    }

    // MARK: Edit as text

    /// The song editor over the page, with one chord changed, as its Save finds the group hidden.
    private func retyped(_ store: Store, _ id: String? = nil) throws -> (draft: SongEditorDraft, opening: SongEditorOpening) {
        let stored = try XCTUnwrap(store.song(id ?? song))
        var draft = SongEditorDraft(song: stored)
        draft.text = draft.text.replacingOccurrences(of: "[D]", with: "[Bm]")
        draft.textChanged()
        return (draft, store.editorOpening(stored))
    }

    func testASongEditedAsTextAfterTheSignInEndedIsInTheSongAndSent() async throws {
        let (store, account, engine) = await leader()
        let (draft, opening) = try retyped(store)
        await signInEnds(store, account)
        XCTAssertTrue(store.saveHidden(draft, openedOn: opening), "the song is still the group's: the editor does not ask about a removed one")
        assertHidden(store, "a song edited as text")
        let puts = serverTakesTheSong()
        await signInAgain(account)
        XCTAssertTrue(try XCTUnwrap(store.song(song)).chordPro.contains("[Bm]Holy"), "the words are in the group's song before any sync")
        await engine.syncNow()
        XCTAssertEqual(puts().map { ($0["chordpro"] as? String)?.contains("[Bm]Holy") }, [true])
        XCTAssertEqual(puts().map { $0["baseVersion"] as? Int }, [1])
    }

    func testASongEditedAsTextOverATeammatesChangeIsAskedAboutAfterTheNextSignIn() async throws {
        let (store, account, engine) = await leader()
        let (draft, opening) = try retyped(store)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: self.theirs(version: 2))) }
        await engine.syncNow()
        await signInEnds(store, account)
        XCTAssertTrue(store.saveHidden(draft, openedOn: opening))
        assertHidden(store, "a question from the song editor")
        await signInAgain(account)
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertTrue(question.mine.chordPro.contains("[Bm]Holy"))
        XCTAssertTrue(question.theirs.chordPro.contains(theirsWords))
    }

    /// With no group of theirs on the phone there is no song to save over, so the editor asks about a new song, as before.
    func testASongEditedAsTextWhoseGroupLeftThePhoneIsNotSaved() async throws {
        let (store, account, _) = await leader()
        let (draft, opening) = try retyped(store)
        await account.signOut(.keepSongs)
        XCTAssertFalse(store.saveHidden(draft, openedOn: opening))
        assertHidden(store, "after signing out")
    }

    // MARK: Work that is not saved as the sign-in ends

    /// As `AppDependencies` ties the two together.
    private func gate(of account: AccountModel) -> LeaveGate {
        let gate = LeaveGate()
        account.onSignInEnds = { gate.signInEnds() }
        return gate
    }

    /// The song's page with Edit chart open and one chord changed, as `SongEditHost` has the app ask about it.
    private func editing(_ store: Store, _ gate: LeaveGate, _ id: String? = nil) -> SongPageModel {
        let page = SongPageModel()
        page.beginEdit(edited(store, id), in: store.account?.church?.id)
        gate.saveQuestion.follow(page) { $0.left(in: store) }
        return page
    }

    private func isAsking(_ gate: LeaveGate) -> Bool { if case .left = gate.saveQuestion.state { true } else { false } }

    func testAnUnsavedChartIsAskedAboutAsItsPageGoesAndSavedWhenThePersonSaysSo() async throws {
        for (picked, sent) in [(SaveQuestion.Answer.save, 1), (.discard, 0)] {
            let way = "the person picks \(picked)"
            let (store, account, engine) = await leader()
            let gate = gate(of: account)
            var page: SongPageModel? = editing(store, gate)
            page?.leave(.done)
            await signInEnds(store, account)
            page = nil
            XCTAssertNil(page)
            XCTAssertTrue(isAsking(gate), way)
            assertHidden(store, "while it asks, \(way)")
            gate.saveQuestion.handle(.answered(picked))
            assertHidden(store, way)

            let puts = serverTakesTheSong()
            await signInAgain(account)
            XCTAssertEqual(store.song(song)?.chordPro.contains("[Bm]Holy"), picked == .save, "in the group's song before any sync, \(way)")
            await engine.syncNow()
            XCTAssertEqual(puts().map { ($0["chordpro"] as? String)?.contains("[Bm]Holy") }, Array(repeating: true, count: sent), way)
            XCTAssertFalse(isAsking(gate), way)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    func testUnsavedTextIsAskedAboutAsItsEditorGoesAndSavedWithATagNotAddedYet() async throws {
        let (store, account, engine) = await leader()
        let gate = gate(of: account)
        var editor: HeldDraft? = HeldDraft()
        let typed = try retyped(store)
        editor?.opened = typed.opening
        editor?.draft = typed.draft
        editor?.tag = "easter"
        gate.saveQuestion.follow(editor!) { $0.left(in: store) }
        await signInEnds(store, account)
        editor = nil
        XCTAssertTrue(isAsking(gate))
        gate.saveQuestion.handle(.answered(.save))
        assertHidden(store, "text saved after its editor went")

        let puts = serverTakesTheSong()
        await signInAgain(account)
        XCTAssertEqual(store.song(song)?.tags, ["easter"], "in the group's song before any sync")
        await engine.syncNow()
        XCTAssertEqual(puts().map { ($0["chordpro"] as? String)?.contains("[Bm]Holy") }, [true])
    }

    /// A page with nothing unsaved goes without a question, and so does one the person leaves by signing out, which takes the group off the phone.
    func testNothingIsAskedWithNothingUnsavedOrAfterSigningOut() async throws {
        let (store, account, _) = await leader()
        let gate = gate(of: account)
        let page = SongPageModel()
        page.beginEdit(
            ChartEditSession(song: try XCTUnwrap(store.song(song)), marks: [], added: [], scope: .all, base: store.songVersion(song)),
            in: store.account?.church?.id)
        gate.saveQuestion.follow(page) { $0.left(in: store) }
        await signInEnds(store, account)
        XCTAssertFalse(isAsking(gate), "nothing changed")

        await signInAgain(account)
        let changed = editing(store, gate)
        await account.signOut(.keepSongs)
        XCTAssertFalse(isAsking(gate), "signed out by choice")
        withExtendedLifetime((page, changed)) {}
    }

    /// Every page closes as the sign-in ends, for someone who began as Just me too, so the person's own songs are asked about as the group's
    /// are.
    func testWorkOnThePersonsOwnSongsIsAskedAboutWithTheGroups() async throws {
        for justMe in [false, true] {
            let way = justMe ? "began as Just me" : "sees Welcome"
            let (store, account, _) = await leader()
            if justMe { store.startJustMe() }
            for id in ["mine-1", "mine-2"] {
                XCTAssertTrue(
                    store.add(Song(id: id, title: id, artist: "Me", key: "D", time: "4/4", bpm: 90, chordPro: "{title: \(id)}\n[D]Holy"), to: .mine))
            }
            let gate = gate(of: account)
            let pages = [editing(store, gate, "mine-1"), editing(store, gate)]
            let editor = HeldDraft()
            let typed = try retyped(store, "mine-2")
            editor.opened = typed.opening
            editor.draft = typed.draft
            gate.saveQuestion.follow(editor) { $0.left(in: store) }
            await signInEnds(store, account)
            guard case .left(let work) = gate.saveQuestion.state else { return XCTFail("nothing is asked, \(way)") }
            XCTAssertEqual(work.count, 3, way)
            gate.saveQuestion.handle(.answered(.save))
            for id in ["mine-1", "mine-2"] { XCTAssertEqual(store.song(id)?.chordPro.contains("[Bm]Holy"), true, "\(id), \(way)") }
            XCTAssertNil(store.song(song), "the group stays hidden, \(way)")
            XCTAssertEqual(store.state.ownSongs.map(\.id).sorted(), ["mine-1", "mine-2"], "its song is not among the person's own, \(way)")
            withExtendedLifetime((pages, editor)) {}
            try? FileManager.default.removeItem(at: dir)
        }
    }

    // MARK: Work on a song that was deleted before the sign-in ended

    /// The two pages that hold unsaved work on a song, each as the question finds it: open, with one chord changed.
    private enum Page: CaseIterable { case editChart, songEditor }

    private func holding(_ page: Page, _ store: Store, _ gate: LeaveGate, _ id: String? = nil) throws -> AnyObject {
        if page == .editChart { return editing(store, gate, id) }
        let editor = HeldDraft()
        let typed = try retyped(store, id)
        editor.opened = typed.opening
        editor.draft = typed.draft
        gate.saveQuestion.follow(editor) { $0.left(in: store) }
        return editor
    }

    private let makesANewSong = "The song you opened is no longer in the library. Saving makes a new song."

    /// A teammate removes the group's song under the open editor, then the server ends the sign-in: Save keeps the words in the group, hidden
    /// until the next sign-in. Edit chart's wait in the question whether to bring the song back, and the song editor's are in the new song the
    /// question said Save makes, as each does on Save while signed in. The second song got its server id while the editor was open.
    func testSaveKeepsTheWorkOnAGroupSongATeammateRemoved() async throws {
        for page in Page.allCases {
            for renamed in [false, true] {
                let way = "\(page), \(renamed ? "first save answered meanwhile" : "on the server at open")"
                let (store, account, engine) = await leader()
                let gate = gate(of: account)
                var (opened, held) = (song, song)
                if renamed {
                    opened = store.newSongID(ccli: nil, title: "Evening")
                    held = "BBBBBBBB-0000-4000-8000-000000000001"
                    store.saveEdited(
                        Song(id: opened, title: "Evening", artist: "Anna", key: "D", time: "4/4", bpm: 72, credits: ["Public domain"], chordPro: "[D]Evening"))
                }
                var editor: AnyObject? = try holding(page, store, gate, opened)
                if renamed {
                    SyncStub.routes["POST churches/\(church)/songs"] = { [held] in (200, storedSong(from: $0, id: held)) }
                    await engine.syncNow()
                }
                let gone = songJSON.replacingOccurrences(of: song, with: held)
                    .replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
                    .replacingOccurrences(of: #""archived":false"#, with: #""archived":false,"deletedAt":"2026-10-30T10:56:00Z""#)
                SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(songs: gone)) }
                await engine.syncNow()
                XCTAssertNil(store.song(held), "the phone heard of the removal, \(way)")
                await signInEnds(store, account)
                editor = nil
                XCTAssertNil(editor)
                XCTAssertEqual(
                    gate.saveQuestion.leftMessage, page == .songEditor ? makesANewSong : "You changed everyone's chart and have not saved.", way)
                gate.saveQuestion.handle(.answered(.save))
                assertHidden(store, way)

                let posts = sent(to: "POST churches/\(church)/songs") { (200, storedSong(from: $0, id: "BBBBBBBB-0000-4000-8000-000000000002")) }
                await signInAgain(account)
                XCTAssertEqual(store.conflicts.map { $0.mine.chordPro.contains("[Bm]") }, page == .editChart ? [true] : [], "in the question, \(way)")
                XCTAssertEqual(store.conflicts.map(\.state), page == .editChart ? [.songGone] : [], way)
                XCTAssertEqual(store.songs.filter { $0.chordPro.contains("[Bm]") }.map(\.own), page == .songEditor ? [nil] : [], "in a new song, \(way)")
                await engine.syncNow()
                XCTAssertEqual(posts().map { ($0["chordpro"] as? String)?.contains("[Bm]") }, page == .songEditor ? [true] : [], "sent to the group, \(way)")
                try? FileManager.default.removeItem(at: dir)
            }
        }
    }

    /// The person deletes their own song on their other device, or the group's new song in another tab before it was ever sent, under the open
    /// editor. No version is left to ask about, so Save makes a new song, where the old one was. The plus keeps the library it was last used for.
    func testSaveKeepsTheWorkOnADeletedSongTheServerHoldsNoVersionOf() async throws {
        for page in Page.allCases {
            for own in [true, false] {
                let way = "\(page), \(own ? "the person's own" : "the group's, never sent")"
                let (store, account, engine) = await leader()
                let gate = gate(of: account)
                let id = try addEvening(store, own: own)
                store.addPick = own ? .group(try XCTUnwrap(UUID(uuidString: church))) : .mine
                let picked = store.addPick
                store.update(id) { $0.capo = 3 }
                var editor: AnyObject? = try holding(page, store, gate, id)
                if own { deletedElsewhere(id, store) } else { store.removeSong(id) }
                XCTAssertNil(store.song(id), "it is deleted, \(way)")
                await signInEnds(store, account)
                editor = nil
                XCTAssertNil(editor)
                XCTAssertEqual(gate.saveQuestion.leftMessage, makesANewSong, way)
                gate.saveQuestion.handle(.answered(.save))
                XCTAssertEqual(store.state.ownSongs.map { $0.chordPro.contains("[Bm]Evening") }, own ? [true] : [], "among the person's own, \(way)")
                XCTAssertEqual(store.state.looseRows.songs, [], way)
                XCTAssertEqual(store.addPick, picked, way)

                let posts = sent(to: "POST churches/\(church)/songs") { (200, storedSong(from: $0, id: "BBBBBBBB-0000-4000-8000-000000000002")) }
                await signInAgain(account)
                let group = store.songs.filter { $0.title == "Evening" && $0.own != true }
                XCTAssertEqual(group.map { $0.chordPro.contains("[Bm]Evening") }, own ? [] : [true], "in the group before any sync, \(way)")
                let kept = try XCTUnwrap(store.songs.first { $0.title == "Evening" }, way)
                XCTAssertEqual(kept.stageNote, "Softly", way)
                XCTAssertEqual(store.prefs(kept.id).capo, 3, "with the person's settings on it, \(way)")
                await engine.syncNow()
                XCTAssertEqual(posts().map { ($0["chordpro"] as? String)?.contains("[Bm]Evening") }, own ? [] : [true], "sent to the group, \(way)")
                try? FileManager.default.removeItem(at: dir)
            }
        }
    }

    /// An unsent song's id comes from its title, so the group can get a song under the id the person's deleted one left free: what they typed on
    /// theirs is never saved over it, and their settings go with their own song.
    func testAPersonsDeletedSongIsNotSavedOverTheGroupsSongOfTheSameName() async throws {
        for page in Page.allCases {
            let (store, account, _) = await leader()
            let gate = gate(of: account)
            let id = try addEvening(store, own: true)
            store.update(id) { $0.capo = 3 }
            let editor = try holding(page, store, gate, id)
            deletedElsewhere(id, store)
            XCTAssertEqual(try addEvening(store, own: false), id, "the group's song has the same id, \(page)")
            await signInEnds(store, account)
            gate.saveQuestion.handle(.answered(.save))
            XCTAssertEqual(store.state.ownSongs.map { $0.chordPro.contains("[Bm]Evening") }, [true], "among the person's own, \(page)")
            XCTAssertEqual(store.state.ownSongs.map { store.prefs($0.id).capo }, [3], "with the person's settings on it, \(page)")
            await signInAgain(account)
            XCTAssertEqual(store.song(id)?.chordPro.contains("[D]Evening"), true, "the group's song is as it was, \(page)")
            withExtendedLifetime(editor) {}
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// Adds "Evening", which no server holds yet, and answers its id.
    private func addEvening(_ store: Store, own: Bool) throws -> String {
        let group = try XCTUnwrap(UUID(uuidString: church))
        let id = store.newSongID(ccli: nil, title: "Evening")
        let evening = Song(
            id: id, title: "Evening", artist: "Anna", key: "D", time: "4/4", bpm: 72, credits: ["Public domain"], chordPro: "[D]Evening", stageNote: "Softly")
        XCTAssertTrue(store.add(evening, to: own ? .mine : .group(group)))
        return id
    }

    private func deletedElsewhere(_ id: String, _ store: Store) {
        store.mergeOwnSongs([OwnSongDTO(id: id, body: "{}", updatedAt: Date().addingTimeInterval(60), deleted: true)])
        XCTAssertNil(store.song(id), "their other device deleted it")
    }

    // MARK: The other saves of a song's page

    func testMyChordMarksSavedAfterTheSignInEndedAreSent() async throws {
        let (store, account, engine) = await leader()
        var session = edited(store, scope: .me)
        await signInEnds(store, account)
        XCTAssertEqual(store.saveChart(&session), .savedMarks)
        let puts = prefsSent()
        await signInAgain(account)
        await engine.syncNow()
        XCTAssertEqual(store.marks(song).count, 1)
        XCTAssertEqual((puts().last?["chordMarks"] as? [Any])?.count, 1)
    }

    func testASongsSettingsAddedChangedAndTakenAwayAfterTheSignInEndedAreSent() async throws {
        for (before, after) in [(0, 3), (3, 5), (5, 0)] {
            let (store, account, engine) = await leader()
            let puts = prefsSent()
            if before != 0 {
                store.update(song) { $0.capo = before }
                await engine.syncNow()
            }
            let count = puts().count
            await signInEnds(store, account)
            store.update(song) { $0.capo = after }
            await signInAgain(account)
            await engine.syncNow()
            XCTAssertEqual(puts().dropFirst(count).map { $0["capo"] as? Int }, [after], "capo \(before) to \(after)")
            XCTAssertEqual(store.prefs(song).capo, after)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    func testANoteAddedChangedAndRemovedAfterTheSignInEndedIsSent() async throws {
        let path = "churches/\(church)/songs/\(song)/notes"
        let note = "D1A00000-0000-4000-8000-000000000001"
        for (before, after, route) in [
            (nil, "softly here", "POST \(path)"), ("softly here", "quieter", "PATCH churches/\(church)/notes/\(note)"),
            ("softly here", nil, "DELETE churches/\(church)/notes/\(note)"),
        ] as [(String?, String?, String)] {
            let (store, account, engine) = await leader()
            SyncStub.routes["GET \(path)"] = { _ in (200, "[]") }
            for write in ["POST \(path)", "PATCH churches/\(church)/notes/\(note)"] { SyncStub.routes[write] = { (200, self.storedNote(from: $0, id: note)) } }
            SyncStub.routes["DELETE churches/\(church)/notes/\(note)"] = { _ in (204, "") }
            if let before {
                store.setLineNote(before, for: song, section: 0, line: 0)
                await engine.syncNow()
            }
            await signInEnds(store, account)
            if let after { store.setLineNote(after, for: song, section: 0, line: 0) } else { store.removeLineNote(for: song, section: 0, line: 0) }
            await signInAgain(account)
            let writes = await requests { await engine.syncNow() }.filter { $0.contains("/notes") && !$0.hasPrefix("GET") }
            XCTAssertEqual(writes, [route])
            XCTAssertEqual(store.lineNotes(song).map(\.text), after.map { [$0] } ?? [])
            try? FileManager.default.removeItem(at: dir)
        }
    }

    func testADrawingAddedAndErasedAfterTheSignInEndedIsSent() async throws {
        let path = "churches/\(church)/songs/\(song)/notes"
        let note = "D1A00000-0000-4000-8000-000000000002"
        let ink = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data([1]))
        for (before, after, route) in [([], [ink], "POST \(path)"), ([ink], [], "DELETE churches/\(church)/notes/\(note)")] {
            let (store, account, engine) = await leader()
            SyncStub.routes["GET \(path)"] = { _ in (200, "[]") }
            SyncStub.routes["POST \(path)"] = { (200, self.storedNote(from: $0, id: note)) }
            SyncStub.routes["DELETE churches/\(church)/notes/\(note)"] = { _ in (204, "") }
            if !before.isEmpty {
                store.setInk(before, for: song, key: "D", capo: 0, lyricsOnly: false)
                await engine.syncNow()
            }
            await signInEnds(store, account)
            store.setInk(after, for: song, key: "D", capo: 0, lyricsOnly: false)
            await signInAgain(account)
            let writes = await requests { await engine.syncNow() }.filter { $0.contains("/notes") && !$0.hasPrefix("GET") }
            XCTAssertEqual(writes, [route])
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// Save for team in the library and on a date, the key for a date, and the ready check: each is offered by the page that was up.
    func testATempoAKeyAndAReadyMarkSavedAfterTheSignInEndedAreSent() async throws {
        let (store, account, engine) = await leader()
        await signInEnds(store, account)
        store.saveTeamTempo(99, for: song, from: .library)
        store.saveTeamTempo(88, for: song, from: .date(sunday))
        store.setLineupKey("E", for: song, on: sunday)
        store.setReady(true, for: song)
        assertHidden(store, "a tempo, a key and a ready mark")
        XCTAssertNil(store.state.looseRows.lineups)
        let puts = serverTakesTheSong()
        await signInAgain(account)
        XCTAssertEqual(store.song(song)?.bpm, 99)
        let entry = try XCTUnwrap(store.lineup(for: sunday).entries.first)
        XCTAssertEqual([entry.bpm.map(String.init), entry.key], ["88", "E"])
        XCTAssertTrue(store.isReady(song, on: sunday))
        XCTAssertTrue(Set(store.outbox).isSuperset(of: [.song(song), .tempo(sunday, song), .key(sunday, song), .ready(sunday, song)]), "\(store.outbox)")
        await engine.syncNow()
        XCTAssertEqual(puts().map { $0["tempo"] as? Int }, [99])
    }

    func testASongOrderSavedAfterTheSignInEndedIsSent() async throws {
        let sections = #"{start_of_verse: Verse 1}\n[D]Holy\n{end_of_verse}\n{start_of_chorus: Chorus}\n[G]Lord\n{end_of_chorus}"#
        let (store, account, engine) = await signedIn(role: "leader", changes: changesJSON().replacingOccurrences(of: "[D]Holy", with: sections))
        await engine.syncNow()
        let opened = try XCTUnwrap(store.song(song)).chart
        await signInEnds(store, account)
        XCTAssertTrue(store.saveSongOrder(["Chorus", "Verse 1"], for: song, openedOn: opened))
        assertHidden(store, "a song order")
        let puts = serverTakesTheSong()
        await signInAgain(account)
        XCTAssertEqual(store.song(song)?.chart.order, ["Chorus", "Verse 1"], "the order is in the group's song before any sync")
        await engine.syncNow()
        XCTAssertEqual(puts().map { ($0["chordpro"] as? String)?.contains("{x_order: Chorus; Verse 1}") }, [true])
    }

    func testASongRemovedAfterTheSignInEndedIsRemovedForTheTeam() async throws {
        let (store, account, engine) = await leader()
        await signInEnds(store, account)
        XCTAssertEqual(store.removeSong(song), true, "a date plays the song, so it is archived")
        assertHidden(store, "a removal")
        let puts = serverTakesTheSong()
        await signInAgain(account)
        XCTAssertFalse(store.songs.contains { $0.id == song }, "the library lists it no more")
        await engine.syncNow()
        XCTAssertEqual(puts().map { $0["archived"] as? Bool }, [true])
    }

    /// Who may change the group's song is read from the group, not from the leader the app shows before anybody signs in.
    func testAMembersTempoIsNotSavedForTheTeamAfterTheSignInEnded() async throws {
        let (store, account, engine) = await signedIn(role: "member")
        await engine.syncNow()
        await signInEnds(store, account)
        store.saveTeamTempo(99, for: song, from: .library)
        await signInAgain(account)
        XCTAssertEqual(store.song(song)?.bpm, 92)
        XCTAssertEqual(store.outbox, [])
    }

    // MARK: The server's answers

    private func prefsSent() -> () -> [[String: Any]] {
        sent(to: "PUT churches/\(church)/songs/\(song)/prefs") { [song] body in
            var json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
            json["songID"] = song
            json["updatedAt"] = "2026-10-30T10:56:00Z"
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self))
        }
    }

    private func storedNote(from body: Data, id: String) -> String {
        let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        var out: [String: Any] = [
            "id": id, "songID": song, "authorID": me, "sectionIndex": json["sectionIndex"] as? Int ?? 0, "lineIndex": json["lineIndex"] as? Int ?? 0,
            "updatedAt": "2026-11-07T10:00:00Z", "body": json["body"] as? String ?? "", "shared": json["shared"] as? Bool ?? false,
        ]
        out["lineupSongID"] = json["lineupSongID"]
        return String(decoding: try! JSONSerialization.data(withJSONObject: out), as: UTF8.self)
    }

    private func stubbedSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncStub.self]
        return URLSession(configuration: config)
    }
}
