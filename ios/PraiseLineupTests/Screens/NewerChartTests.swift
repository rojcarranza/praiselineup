// a newer team song while Edit chart is open (`NewerChartTests`: Save for everyone on a song a teammate changed
// meanwhile, its chart or only its tempo, asks whose to keep and sends nothing, a song they archived or deleted is asked
// about as removed and its page stays while a change is unsaved, Bring mine back keeps what was marked in that edit, Edit
// chart left open goes on as an edit of the song brought back, Use mine goes on the teammate's version, the session's own
// save answered is no clash, a first save answered during the edit adds no second song, and a person's marks find their
// chords on a chart that a pull changed with no page open)

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492, change Newer chart, "a teammate's newer chart is never replaced without asking", and PLS-529, "chord marks are matched to a
/// changed team chart only when the song page opens, so stage mode shows the team's chord"): Edit chart's Save for everyone on a chart the team
/// has changed since the edit began asks whose to keep, as a save the server answered 409 does; and a person's marks find their chords on a
/// changed chart as soon as it arrives, with no page open.
@MainActor
final class NewerChartTests: SyncTestCase {
    private let mine = Song(id: "s", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[D]Holy mine")

    // MARK: The rule

    func testSaveIsDecidedByTheVersionTheSessionOpenedOnAndTheChartItLastSaved() {
        var session = ChartEditSession(song: mine, marks: [], scope: .all, base: 1)
        var teams = mine
        teams.chordPro = "[D]Holy theirs"
        XCTAssertEqual(session.save(stored: mine, version: 1), .nothing)

        session.restore(Song(id: "x", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[G]Holy edited"))
        XCTAssertEqual(session.save(stored: mine, version: 1), .saveSong, "nothing moved on the server")
        XCTAssertEqual(session.save(stored: mine, version: 2), .saveSong, "a version that moved with the same chart is this session's own save answered")
        XCTAssertEqual(session.save(stored: teams, version: 2), .conflict, "a newer version of another chart is a teammate's")
        XCTAssertTrue(session.isBehind(stored: teams, version: 2))
        XCTAssertFalse(session.isBehind(stored: teams, version: 1))
    }

    func testJustForMeNeverAsksAndASongTheServerDoesNotHoldNeverAsks() {
        var teams = mine
        teams.chordPro = "[D]Holy theirs"
        var own = ChartEditSession(song: mine, marks: [], scope: .me, mayChangeTeam: false, base: 1)
        own.addPersonalChord("G", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 0, text: "Holy"))
        XCTAssertEqual(own.save(stored: teams, version: 2), .saveMarks)

        var local = ChartEditSession(song: mine, marks: [], scope: .all)
        local.restore(teams)
        XCTAssertEqual(local.save(stored: mine, version: 2), .saveSong, "no version at open, and the library still holds the chart it opened on")
    }

    /// Edit chart opened on a song whose first save was not answered yet; the server then held it, and a teammate may have changed it.
    func testASongTheServerFirstHeldWhileTheSessionWasOpenIsDecidedByItsChart() {
        var teams = mine
        teams.chordPro = "[D]Holy theirs"
        var session = ChartEditSession(song: mine, marks: [], scope: .all)
        session.restore(Song(id: "x", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[G]Holy edited"))
        XCTAssertEqual(session.save(stored: mine, version: 1), .saveSong, "the server holds the chart the session opened on")
        XCTAssertEqual(session.save(stored: teams, version: 2), .conflict, "a teammate changed it after the first save was answered")
        XCTAssertEqual(session.save(stored: teams, version: nil), .saveSong, "the server does not hold it yet")
    }

    // MARK: Through the app

    /// A `/changes` answer with one song and no date.
    private func onlySong(_ json: String) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(json)]}"#
    }

    /// A leader opens Edit chart on version 1; a pull then brings a teammate's version 2, which `was` became `now` in. `firstPull` is the
    /// answer the phone signs in with, by default one with a date that plays the song.
    private func editOverAPull(
        firstPull: String? = nil, mine: String = "[D]Holy mine", was: String = "[D]Holy", now: String = "[D]Holy theirs"
    ) async -> (Store, SyncEngine, ChartEditSession) {
        let (store, _, engine) = await signedIn(changes: firstPull)
        await engine.syncNow()
        var session = ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: store.state.sync?.songVersions[song])
        session.restore(Song(id: song, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "{title: Holy}\n\(mine)"))
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: was, with: now)
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.onlySong(theirs)) }
        await engine.syncNow()
        return (store, engine, session)
    }

    func testSaveForEveryoneOverATeammatesNewerChartAsksAndSendsNothing() async {
        let (store, engine, first) = await editOverAPull()
        var session = first
        XCTAssertTrue(session.isBehind(stored: store.song(song), version: store.state.sync?.songVersions[song]))
        nonisolated(unsafe) var puts = 0
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in
            puts += 1
            return (200, self.songJSON)
        }

        XCTAssertEqual(store.saveChart(&session), .asked)
        await engine.syncNow()
        XCTAssertEqual(puts, 0, "the teammate's chart is not replaced unasked")
        XCTAssertEqual(store.outbox, [])
        let question = try! XCTUnwrap(store.conflicts.first)
        XCTAssertTrue(question.mine.chordPro.contains("Holy mine"))
        XCTAssertTrue(question.theirs.chordPro.contains("Holy theirs"))
        XCTAssertEqual(question.theirsVersion, 2)
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy theirs"), "the team's chart stays in the library while the person decides")
        XCTAssertTrue(store.revisions(of: song).contains { $0.song.chordPro.contains("Holy mine") }, "mine is kept in Versions")
        XCTAssertFalse(session.hasChanges, "the draft was handed to the question")
    }

    /// Intent (issue #1485): a teammate saved a new tempo for the song and left its chart alone, and Save, which sends the song whole, put the
    /// old tempo back for the team unasked.
    func testSaveForEveryoneOverATeammatesNewTempoAsksAndSendsNothing() async throws {
        let (store, engine, first) = await editOverAPull(was: #""tempo":92"#, now: #""tempo":120"#)
        var session = first
        XCTAssertEqual(store.song(song)?.bpm, 120, "the tempo came in while Edit chart was open")
        nonisolated(unsafe) var puts = 0
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in
            puts += 1
            return (200, self.songJSON)
        }

        XCTAssertEqual(store.saveChart(&session), .asked)
        await engine.syncNow()
        XCTAssertEqual(puts, 0, "the teammate's tempo is not replaced unasked")
        XCTAssertEqual(store.song(song)?.bpm, 120, "their tempo stays in the library while the person decides")
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertTrue(question.mine.chordPro.contains("Holy mine"))
        XCTAssertEqual(question.theirs.bpm, 120)
        XCTAssertEqual(question.theirsVersion, 2)
    }

    /// Intent (docs/TECH-SPEC.md, section 6): "When a leader deleted the song meanwhile, or archived it while no date uses it, the question
    /// says it was removed and Bring mine back saves the person's version as a new song".
    func testSaveForEveryoneOverASongATeammateRemovedSaysSoAndBringsMineBackAsANewSong() async throws {
        try await removeUnderEditChart(#""archived":true"#)
    }

    /// The same intent, for a song deleted for good: the phone holds nothing of it any more, and Save once sent it as a new song unasked.
    func testSaveForEveryoneOverASongATeammateDeletedSaysSoAndBringsMineBackAsANewSong() async throws {
        try await removeUnderEditChart(Self.deleted)
    }

    private func removeUnderEditChart(_ removal: String) async throws {
        let (store, engine, first) = await editOverAPull(firstPull: onlySong(songJSON), was: #""archived":false"#, now: removal)
        var session = first
        XCTAssertFalse(store.isUsed(song), "no date uses the song")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "the teammate's removal took the song out of the library")

        XCTAssertEqual(store.saveChart(&session), .asked)
        // Read before the next pull: these pulls repeat the removal, which marks the question by itself, and the server's own say it once.
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertEqual(question.state, .songGone)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "nothing is sent while the person decides")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "Save alone does not add the song again")
        store.resolve(question, choosing: .mine)
        let mine = try XCTUnwrap(store.state.customSongs.first { $0.chordPro.contains("Holy mine") })
        XCTAssertNotEqual(mine.id, song, "the removed song stays removed")
        XCTAssertEqual(store.librarySongs.map(\.id).filter { $0 == song || $0 == mine.id }, [mine.id], "the library lists the new song only")
    }

    /// A teammate deleted the song for good.
    private static let deleted = #""archived":false,"deletedAt":"2026-10-30T10:56:30Z""#

    /// Intent (docs/TECH-SPEC.md, section 6): a removed song's "page stays open while Edit chart holds a change for everyone that is not saved".
    func testThePageKeepsARemovedSongUntilItsChangeIsSavedOrDropped() async {
        let (store, _, session) = await editOverAPull(firstPull: onlySong(songJSON), was: #""archived":false"#, now: Self.deleted)
        let page = SongPageModel()
        XCTAssertNil(page.song(song, on: nil, in: store), "the library holds the song no more")

        page.beginEdit(session, in: store.account?.church?.id)
        XCTAssertEqual(page.song(song, on: nil, in: store)?.chordPro, session.saved.song.chordPro)
        page.save(in: store)
        XCTAssertNil(page.song(song, on: nil, in: store), "Save handed the change to the question")

        page.beginEdit(session, in: store.account?.church?.id)
        page.endEdit()
        XCTAssertNil(page.song(song, on: nil, in: store), "Discard dropped it")
    }

    func testThePageKeepsASongRemovedAfterItsFirstSaveWasAnswered() async {
        let (store, _, _) = await editOverAPull(firstPull: onlySong(songJSON), was: #""archived":false"#, now: Self.deleted)
        store.mutate { $0.sync?.renamedSongs = ["typed-holy": self.song] }
        var typed = mine
        typed.id = "typed-holy"
        var session = ChartEditSession(song: typed, marks: [], scope: .all)
        session.restore(Song(id: "x", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[G]Holy edited"))
        let page = SongPageModel()
        page.beginEdit(session, in: store.account?.church?.id)
        XCTAssertEqual(page.song("typed-holy", on: nil, in: store)?.id, song)
    }

    /// Intent (docs/PRD.md, section 6.6 rule 2: a group's song "is never copied to ... another group"): a page that still shows unsaved work on
    /// a song of a group that is gone adds it to no library, whichever Save is pressed, and keeps the work.
    func testUnsavedWorkOnAnotherGroupsSongIsAddedToNoLibrary() async {
        let (store, _, session) = await editOverAPull(firstPull: onlySong(songJSON), was: #""archived":false"#, now: Self.deleted)
        let page = SongPageModel()
        let gone = UUID(uuidString: "0E0E2D0B-6C5C-4B53-9D34-0B9B1B1F2A11")
        page.beginEdit(session, in: gone)
        page.save(in: store)
        XCTAssertEqual(store.conflicts, [], "the open group's people are asked about a song that is not theirs")
        XCTAssertEqual(page.edit?.hasChanges, true, "the change is gone")

        // One the server never held has no version to ask about, so its Save offers a new song.
        var (typed, changed) = (session.saved.song, session.song)
        typed.id = "typed-holy"
        changed.id = typed.id
        var unsent = ChartEditSession(song: typed, marks: [], scope: .all, base: nil)
        unsent.restore(changed)
        page.beginEdit(unsent, in: gone)
        page.save(in: store)
        XCTAssertTrue(page.askingAsNew)
        XCTAssertFalse(page.saveAsNew(in: store))
        XCTAssertEqual(store.state.customSongs, [], "the song was added to the open group")
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(page.edit?.hasChanges, true, "the change to the unsent song is gone")
    }

    /// Intent (docs/TECH-SPEC.md, section 6): Edit chart asks "before anything is sent", a mark made in the same sitting too.
    func testAMarkOnASongATeammateDeletedIsNotSent() async {
        let (store, _, first) = await editOverAPull(
            firstPull: onlySong(songJSON), mine: "Oh [D]Holy", was: #""archived":false"#, now: Self.deleted)
        var session = first
        session.setSide(.me)
        session.setMark(.play("G"), on: ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 1), chord: "D", mark: nil, offset: 3))
        XCTAssertTrue(session.marksChanged)
        XCTAssertEqual(store.saveChart(&session), .asked)
        XCTAssertEqual(store.outbox, [])
    }

    /// Intent: "Bring mine back on a removed song gives the new song the person's chord marks, added chords, notes and drawings of the old one",
    /// the ones made in the edit that asked included.
    func testBringMineBackKeepsWhatWasMarkedInTheEditThatAsked() async throws {
        let (store, _, first) = await editOverAPull(
            firstPull: onlySong(songJSON.replacingOccurrences(of: "[D]Holy", with: "[D]Holy [G]Lord God")), mine: "[D]Ho[A]ly [G]Lord God",
            was: #""archived":false"#, now: Self.deleted)
        let onLord = InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))
        store.mutate { $0.ink[self.song] = [InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [onLord])] }
        var session = first
        session.setSide(.me)
        session.setMark(.play("C"), on: ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 2), chord: "G", mark: nil, offset: 5))
        session.addPersonalChord("Em", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 2), offset: 10, text: "God"))
        XCTAssertEqual(store.saveChart(&session), .asked)

        store.resolve(try XCTUnwrap(store.conflicts.first), choosing: .mine)
        let new = try XCTUnwrap(store.state.customSongs.first { $0.chordPro.contains("Ho[A]ly") }).id
        XCTAssertEqual(store.marks(new).map(\.chord), ["G"])
        XCTAssertEqual(store.marks(new).map(\.kind), [.play("C")])
        XCTAssertEqual(store.addedChords(new).map(\.chord), ["Em"])
        XCTAssertEqual(store.inkLayers(new).flatMap(\.groups).map(\.anchor.segment), [2], "the drawing stays by Lord, now the line's third piece")
        XCTAssertEqual(store.outbox, [.song(new)], "nothing is sent for the removed song")
    }

    /// A leader whose Edit chart stayed open after a Save the server refused, since a teammate had saved the song and archived it by then. The
    /// leader brings their version back, and the page turns to the new song (`SongPageHooks`). `opened` is the version Edit chart opened on.
    private func editLeftOpenOnASongBroughtBack(opened: Int) async throws -> (Store, SyncEngine, SongPageModel, posts: () -> Int) {
        func version(_ number: Int, _ json: String) -> String { json.replacingOccurrences(of: #""version":1"#, with: #""version":\#(number)"#) }
        let (store, _, engine) = await signedIn(changes: onlySong(version(opened, songJSON)))
        await engine.syncNow()
        let page = SongPageModel()
        page.beginEdit(
            ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: store.state.sync?.songVersions[song]), in: store.account?.church?.id)
        let chord = ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", mark: nil, offset: 0)
        page.withEdit { $0.changeChord(chord, to: "A") }
        page.save(in: store)
        XCTAssertNotNil(page.edit, "Edit chart stays open after a Save that nothing stood in the way of")

        let archived = version(opened + 1, songJSON).replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in
            (409, #"{"message":"The song changed on the server","server":\#(archived)}"#)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.onlySong(archived)) }
        nonisolated(unsafe) var posts = 0
        SyncStub.routes["POST churches/\(church)/songs"] = { body in
            posts += 1
            return (200, storedSong(from: body, id: Self.created))
        }
        await engine.syncNow()
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertEqual(question.state, .songGone)
        store.resolve(question, choosing: .mine)
        page.pageTurned(to: try XCTUnwrap(store.librarySongs.first { $0.song.chordPro.contains("[A]Holy") }).id)
        await engine.syncNow()
        return (store, engine, page, { posts })
    }

    private static let created = "BBBBBBBB-0000-4000-8000-000000000001"

    /// Intent: after Bring mine back "the open song page shows the person's version that came back". Edit chart open on that page edits what it
    /// shows, where the next Save once asked about the removed song again and could bring it back a second time.
    func testEditChartLeftOpenGoesOnAsAnEditOfTheSongBroughtBack() async throws {
        let (store, engine, page, posts) = try await editLeftOpenOnASongBroughtBack(opened: 1)
        nonisolated(unsafe) var sent: [String: Any] = [:]
        SyncStub.routes["PUT churches/\(church)/songs/\(Self.created)"] = { body in
            sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            return (200, storedSong(from: body, id: Self.created, version: 2))
        }
        page.withEdit { $0.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "A", mark: nil, offset: 0), to: "E") }
        page.save(in: store)
        await engine.syncNow()

        XCTAssertEqual(store.conflicts, [], "nobody else changed the new song")
        XCTAssertEqual((sent["chordpro"] as? String)?.contains("[E]Holy"), true)
        XCTAssertEqual(sent["baseVersion"] as? Int, 1)
        XCTAssertEqual(posts(), 1, "one new song")
        XCTAssertEqual(store.librarySongs.filter { $0.song.title == "Holy" }.map(\.id), [Self.created])
        XCTAssertEqual(store.song(song)?.chordPro.contains("[D]Holy"), true, "the removed song, which past dates may play, stays as it was")
    }

    /// Intent (docs/ARCHITECTURE.md, R3): "A save never replaces a teammate's version of a song that the person who saved was not shown". The new
    /// song counts its versions from 1 again, so it can reach the number Edit chart opened the removed song on.
    func testEditChartLeftOpenAsksOverATeammatesChangeToTheSongBroughtBack() async throws {
        let (store, engine, page, _) = try await editLeftOpenOnASongBroughtBack(opened: 2)
        let teams = songJSON.replacingOccurrences(of: song, with: Self.created).replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
            .replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.onlySong(teams)) }
        await engine.syncNow()
        page.withEdit { $0.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "A", mark: nil, offset: 0), to: "E") }
        page.save(in: store)

        XCTAssertEqual(store.conflicts.first?.id, Self.created, "the leader was not shown the teammate's words")
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.song(Self.created)?.chordPro.contains("Holy theirs"), true)
    }

    func testUseMineAfterThatIsSentOnTheTeammatesVersion() async {
        let (store, engine, first) = await editOverAPull()
        var session = first
        _ = store.saveChart(&session)
        nonisolated(unsafe) var base: Int?
        let saved = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":3"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy mine")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            base = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["baseVersion"] as? Int
            return (200, saved)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(saved)]}"#)
        }
        store.resolve(store.conflicts[0], choosing: .mine)
        await engine.syncNow()
        XCTAssertEqual(base, 2)
        XCTAssertEqual(store.conflicts, [])
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy mine"))
    }

    func testKeepTheirsMatchesAMarkMadeOnMyChartToTheTeammatesChart() async {
        let (store, _, first) = await editOverAPull(mine: "Oh [D]Holy theirs")
        var session = first
        session.setSide(.me)
        let onMine = InkAnchor(section: 0, line: 0, segment: 1)
        session.setMark(.play("G"), on: ChartChordTarget(anchor: onMine, chord: "D", mark: nil, offset: 3))
        XCTAssertEqual(store.saveChart(&session), .asked)
        XCTAssertEqual(store.prefs(song).marks?.map(\.anchor), [onMine], "the swap sits on my chart while the person decides")
        XCTAssertEqual(store.marks(song).map(\.anchor), [InkAnchor(section: 0, line: 0, segment: 0)], "the page shows the teammate's chart meanwhile")

        store.resolve(store.conflicts[0], choosing: .theirs)
        XCTAssertEqual(store.marks(song).map(\.anchor), [InkAnchor(section: 0, line: 0, segment: 0)], "the swap found its chord on the teammate's chart")
    }

    /// A drawing stands by its word on the chart the page shows: the teammate's while the person decides, and the person's own after Use mine.
    func testDrawingsFollowTheirWordsWhenSaveForEveryoneAsks() async throws {
        let opened = songJSON.replacingOccurrences(of: "[D]Holy", with: "Oh my [D]Holy")
        let (store, _, engine) = await signedIn(changes: onlySong(opened))
        await engine.syncNow()
        var session = ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: 1)
        store.setInk([InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))], for: song, key: "D", capo: 0, lyricsOnly: false)
        session.addChord("A", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 3, text: "my "))
        let theirs = opened.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
            .replacingOccurrences(of: "Oh my [D]Holy", with: "[G]Oh [D]my [C]dear [D]Holy")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.onlySong(theirs)) }
        await engine.syncNow()

        XCTAssertEqual(store.saveChart(&session), .asked)
        func drawnAt() -> [InkAnchor]? { store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.map(\.anchor) }
        XCTAssertEqual(drawnAt(), [InkAnchor(section: 0, line: 0, segment: 3)], "by \"Holy\" on the teammate's chart")
        store.resolve(try XCTUnwrap(store.conflicts.first), choosing: .mine)
        XCTAssertEqual(drawnAt(), [InkAnchor(section: 0, line: 0, segment: 2)], "by \"Holy\" on the person's chart, where \"my\" took a chord")
    }

    func testASaveAfterTheSessionsOwnSaveWasAnsweredIsNotAClash() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var session = ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: 1)
        var edited = store.song(song)!
        edited.chordPro = "{title: Holy}\n[D]Holy one"
        session.restore(edited)
        let answered = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy one")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (200, answered) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(answered)]}"#)
        }
        XCTAssertEqual(store.saveChart(&session), .saved(version: 1))
        await engine.syncNow()
        XCTAssertEqual(store.state.sync?.songVersions[song], 2, "the server's answer moved the version")

        session.restore(Song(id: song, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "{title: Holy}\n[D]Holy two"))
        guard case .saved = store.saveChart(&session) else { return XCTFail("the person's own save answered is not a teammate's change") }
    }

    /// The first save of a new song is answered while Edit chart is open: the server's id replaces the local one, and Save must not add the song again.
    func testASaveAfterTheFirstSaveRenamedTheSongChangesTheSameSong() async {
        let (store, engine) = await leaderWithNoSongs()
        stubOneSong()
        let typed = Song(
            id: "typed-holy", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: ["Public domain"], chordPro: "{title: Holy}\n[D]Holy")
        store.add(typed)
        var session = ChartEditSession(song: typed, marks: [], scope: .all)
        await engine.syncNow()
        let serverID = "BBBBBBBB-0000-4000-8000-000000000001"
        XCTAssertEqual(store.state.customSongs.map(\.id), [serverID])

        var edited = typed
        edited.chordPro = "{title: Holy}\n[D]Holy again"
        session.restore(edited)
        _ = store.saveChart(&session)
        XCTAssertEqual(store.state.customSongs.map(\.id), [serverID], "no second song under the old id")
        XCTAssertEqual(session.song.id, serverID)
        XCTAssertEqual(store.outbox, [.song(serverID)])
    }

    private func leaderWithNoSongs() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        return (store, engine)
    }

    private func stubOneSong() {
        SyncStub.routes["POST churches/\(church)/songs"] = { body in (200, storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-000000000001")) }
    }

    // MARK: Marks follow a changed chart at once

    func testAMarkFindsItsChordWhenATeammatesChartArrivesWithNoPageOpen() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        // The team's chart as the first pull left it, with a swap on its chord.
        let chord = InkAnchor(section: 0, line: 0, segment: 0)
        store.setMarks([ChordMark(anchor: chord, chord: "D", word: "Holy", kind: .play("G"))], for: song)
        XCTAssertEqual(store.shownMarks(for: store.song(song)!).count, 1)

        // A teammate puts a word in front of it: the chord moves along the line.
        let moved = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "Oh [D]Holy")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(moved)]}"#)
        }
        await engine.syncNow()
        let marks = store.shownMarks(for: store.song(song)!)
        XCTAssertEqual(marks.map(\.anchor), [InkAnchor(section: 0, line: 0, segment: 1)], "the mark went along with its chord")
        XCTAssertNil(store.prefs(song).markNotice)

        // A teammate takes the chord out: one notice, the mark gone.
        let gone = moved.replacingOccurrences(of: #""version":2"#, with: #""version":3"#).replacingOccurrences(of: "Oh [D]Holy", with: "Oh Holy")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(gone)]}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.shownMarks(for: store.song(song)!), [])
        XCTAssertNotNil(store.prefs(song).markNotice)
    }
}
