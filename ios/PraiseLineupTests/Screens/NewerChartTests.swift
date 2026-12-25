// a newer team chart while Edit chart is open (`NewerChartTests`: Save for everyone on a chart a teammate changed
// meanwhile asks whose to keep and sends nothing, Use mine goes on the teammate's version, the session's own save
// answered is no clash, a first save answered during the edit adds no second song, and a person's marks find their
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

    /// A leader opens Edit chart on version 1; a pull then brings a teammate's version 2.
    private func editOverAPull(mine: String = "[D]Holy mine") async -> (Store, SyncEngine, ChartEditSession) {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var session = ChartEditSession(song: store.song(song)!, marks: [], scope: .all, base: store.state.sync?.songVersions[song])
        session.restore(Song(id: song, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "{title: Holy}\n\(mine)"))
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(theirs)]}"#)
        }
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
        XCTAssertEqual(store.marks(song).map(\.anchor), [onMine], "the swap sits on my chart while the person decides")

        store.resolve(store.conflicts[0], choosing: .theirs)
        XCTAssertEqual(store.marks(song).map(\.anchor), [InkAnchor(section: 0, line: 0, segment: 0)], "the swap found its chord on the teammate's chart")
    }

    func testDrawingsFollowTheirWordsWhenSaveForEveryoneAsks() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let opened = Song(id: song, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "{title: Holy}\nOh my [D]Holy")
        var session = ChartEditSession(song: opened, marks: [], scope: .all, base: 1)
        store.setInk([InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))], for: song, key: "D", capo: 0, lyricsOnly: false)
        session.addChord("A", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 3, text: "my "))
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(theirs)]}"#)
        }
        await engine.syncNow()

        XCTAssertEqual(store.saveChart(&session), .asked)
        XCTAssertEqual(
            store.ink(song, key: "D", capo: 0, lyricsOnly: false)?.groups.map(\.anchor), [InkAnchor(section: 0, line: 0, segment: 2)],
            "the drawing on \"Holy\" moved with it when \"my\" took a chord, ready for Use mine")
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
