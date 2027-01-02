import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-374, the captain's decision): when a leader edits a published setlist, it returns to draft until the leader publishes
/// again, in a group on the server too; and the editor, the Schedule and the team read one phase, which says Publishing, not Published,
/// while a publish still waits to be sent.
@MainActor
final class SetlistPhaseTests: SyncTestCase {
    private let published = Date(timeIntervalSince1970: 1_800_000_000)

    func testEveryMoveOfThePhaseIsOneFunction() {
        let edit = SetlistPhase.Event.edited(songCount: 2, keptForTeam: false)
        XCTAssertEqual(SetlistPhase.published.after(edit), .draft, "an edit returns a published setlist to draft")
        XCTAssertEqual(SetlistPhase.draft.after(edit), .draft)
        XCTAssertEqual(SetlistPhase.none.after(edit), .draft)
        XCTAssertEqual(SetlistPhase.draft.after(.edited(songCount: 0, keptForTeam: false)), .none, "an emptied setlist is no setlist, as the server reads it")
        XCTAssertEqual(SetlistPhase.published.after(.edited(songCount: 0, keptForTeam: false)), .none)
        XCTAssertEqual(SetlistPhase.publishing.after(edit), .publishing, "the waiting publish sends the setlist as it then stands")
        XCTAssertEqual(
            SetlistPhase.publishing.after(.edited(songCount: 0, keptForTeam: true)), .publishing, "so does one emptied while it waits")
        XCTAssertEqual(SetlistPhase.draft.after(.publishTapped), .publishing)
        XCTAssertEqual(SetlistPhase.none.after(.publishTapped), .none, "there is nothing to publish")
        XCTAssertEqual(SetlistPhase.publishing.after(.serverPublished), .published)
        XCTAssertEqual(SetlistPhase.publishing.after(.publishRefused), .draft)
        XCTAssertEqual(SetlistPhase.published.after(.publishRefused), .published)
    }

    func testAPulledSetlistIsReadTheSameWayForEveryone() {
        XCTAssertEqual(SetlistPhase.none.after(.pulled(publishedAt: published, firstPublishedAt: published, songCount: 2)), .published)
        XCTAssertEqual(SetlistPhase.published.after(.pulled(publishedAt: nil, firstPublishedAt: nil, songCount: 2)), .draft, "another leader's edit shows here")
        XCTAssertEqual(
            SetlistPhase.draft.after(.pulled(publishedAt: published, firstPublishedAt: published, songCount: 2)), .published,
            "another leader's publish shows here")
        XCTAssertEqual(SetlistPhase.draft.after(.pulled(publishedAt: nil, firstPublishedAt: nil, songCount: 0)), .none)
        XCTAssertEqual(
            SetlistPhase.publishing.after(.pulled(publishedAt: nil, firstPublishedAt: nil, songCount: 2)), .publishing,
            "a publish still waiting is not undone by a pull")
    }

    /// Intent (PLS-492, the captain's answer edited_badge = edited, change 21): after a leader edits a published setlist in a group on the
    /// server, the phone reads "edit waiting": the team still sees the earlier setlist, so every reader that means "the team sees it" asks
    /// `teamSees`, and every move still goes through `after(_:)`.
    func testAnEditToAPublishedSetlistInAServerGroupLeavesAnEditWaiting() {
        let edit = SetlistPhase.Event.edited(songCount: 2, keptForTeam: true)
        XCTAssertEqual(SetlistPhase.published.after(edit), .editWaiting)
        XCTAssertEqual(SetlistPhase.editWaiting.after(edit), .editWaiting)
        XCTAssertEqual(SetlistPhase.draft.after(edit), .draft, "a setlist the team never saw stays a draft")
        XCTAssertEqual(SetlistPhase.published.after(.edited(songCount: 2, keptForTeam: false)), .draft, "with no team to keep it for, an edit makes a draft")
        XCTAssertEqual(
            SetlistPhase.editWaiting.after(.edited(songCount: 0, keptForTeam: true)), .editWaiting, "the team still reads the songs taken out")
        XCTAssertEqual(SetlistPhase.editWaiting.after(.publishTapped), .publishingEdit)
        XCTAssertEqual(SetlistPhase.publishingEdit.after(.publishRefused), .editWaiting, "the team still reads the earlier setlist")
        XCTAssertEqual(SetlistPhase.publishingEdit.after(.serverPublished), .published)
        XCTAssertEqual(SetlistPhase.publishingEdit.after(.edited(songCount: 2, keptForTeam: true)), .publishingEdit)
        XCTAssertEqual(SetlistPhase.publishingEdit.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 2)), .publishingEdit)
        XCTAssertEqual(SetlistPhase.editWaiting.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 2)), .editWaiting)
        XCTAssertEqual(
            SetlistPhase.published.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 2)), .editWaiting, "another leader's edit shows here"
        )
        XCTAssertEqual(
            SetlistPhase.none.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 2)), .editWaiting,
            "a new phone or a second leader reads the same state")
        XCTAssertEqual(SetlistPhase.editWaiting.after(.pulled(publishedAt: published, firstPublishedAt: published, songCount: 2)), .published)
        XCTAssertEqual(SetlistPhase.draft.after(.pulled(publishedAt: nil, firstPublishedAt: nil, songCount: 2)), .draft)
        XCTAssertEqual(
            SetlistPhase.publishing.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 2)), .publishing,
            "a publish still waiting is not undone by a pull")
        XCTAssertEqual(SetlistPhase.publishing.after(.publishRefused), .draft)
        let sees: [SetlistPhase: Bool] = [.none: false, .draft: false, .publishing: false, .published: true, .editWaiting: true, .publishingEdit: true]
        for (phase, expected) in sees { XCTAssertEqual(phase.teamSees, expected, "\(phase)") }
    }

    /// The faults a leader met after an edit: no page turns reached the team, and can't make it answers stopped arriving.
    func testAnEditWaitingInAServerGroupKeepsFollowTheLeaderAndCantMakeItReading() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        store.saveLineup(lineup, for: sunday)
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
        XCTAssertTrue(store.nextDate.lineup.teamSees)

        // The server's answer to an edit: publishedAt empty, firstPublishedAt set. The phone stays on "edit waiting" after the sync.
        let waiting = editWaitingJSON
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, waiting) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, waiting) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(waiting)],"readyMarks":[],"songs":[\#(self.songJSON)]}"#)
        }
        SyncStub.routes["GET churches/\(church)/sundays/\(sunday)/unavailable"] = { _ in (200, "[]") }
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(store.nextDate.lineup, .editWaiting, "the pull reads the server's state, not a draft")
        XCTAssertTrue(sent.contains("GET churches/\(church)/sundays/\(sunday)/unavailable"), "the leader still reads who can't make it")
    }

    func testAnEditToAPublishedSetlistOnThisDeviceReturnsItToDraft() {
        let store = Store(directory: dir)
        let id = store.nextDate.id
        XCTAssertEqual(store.nextDate.lineup, .published)
        var lineup = store.lineup(for: id)
        lineup.scriptNote = "Pray first"
        store.saveLineup(lineup, for: id)
        XCTAssertEqual(store.nextDate.lineup, .draft)
        store.saveLineup(lineup, for: id, publish: true)
        XCTAssertEqual(store.nextDate.lineup, .published, "with no server to wait for, publishing is done at once")
        store.saveLineup(Lineup(entries: []), for: id)
        XCTAssertEqual(store.nextDate.lineup, .none)
    }

    func testAnEditToAPublishedSetlistInAServerGroupLeavesItWaitingAndPublishesNothing() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.lineup, .published)
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        store.saveLineup(lineup, for: sunday)
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
        XCTAssertFalse(store.outbox.contains(.publish(sunday)), "the edit does not publish again by itself")

        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.editWaitingJSON) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.editWaitingJSON) }
        let sent = await requests { await engine.syncNow() }
        XCTAssertFalse(sent.contains("POST churches/\(church)/sundays/\(sunday)/publish"))
        XCTAssertNil(try lineupSave()["keepPublished"], "the lineup save lets the server make it a draft too")
    }

    /// The server's answer to a leader's edit of a published setlist: publishedAt empty, firstPublishedAt set.
    private var editWaitingJSON: String {
        sundayJSON(published: false).replacingOccurrences(of: #""songs":[{"#, with: #""firstPublishedAt":"2026-10-30T10:56:00Z","songs":[{"#)
    }

    /// Intent (the follow-up to the server's rule that an edited published setlist returns to draft, PLSB-74): a leader's tempo or key
    /// saved for the team from a chart keeps a published setlist published, with no second publish to put it back. Each goes alone, with no
    /// lineup save (issue #1349).
    func testATempoOrKeySavedForTheTeamFromAChartAsksTheServerToKeepItPublished() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.lineup, .published)
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.sundayJSON()) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.sundayJSON()) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo"] = { _ in
            (
                200,
                #"{"notes":"","tempo":90,"songID":"\#(self.song)","id":"\#(self.lineupSong)","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
            )
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/key"] = { _ in
            (
                200,
                #"{"notes":"","tempo":90,"songID":"\#(self.song)","id":"\#(self.lineupSong)","links":[],"key":"E","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
            )
        }
        // Each save also clears the leader's own practice tempo or key for the song, which goes as their preferences.
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { _ in
            (200, #"{"songID":"\#(self.song)","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }

        store.saveTeamTempo(90, for: song, from: .nextDate)
        let tempoSent = await assertKeptPublished(store, engine, "a tempo saved for the team")
        XCTAssertEqual(
            tempoSent.filter { $0.contains("/sundays/") && !$0.hasPrefix("GET ") },
            ["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo"], "the date takes the tempo and nothing else")
        store.setLineupKey("E", for: song, on: store.nextDate.id)
        let keySent = await assertKeptPublished(store, engine, "a key saved for the team")
        XCTAssertEqual(
            keySent.filter { $0.contains("/sundays/") && !$0.hasPrefix("GET ") },
            ["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/key"], "the date takes the key and nothing else")
    }

    private func assertKeptPublished(_ store: Store, _ engine: SyncEngine, _ what: String) async -> [String] {
        XCTAssertEqual(store.nextDate.lineup, .published, what)
        let sent = await requests { await engine.syncNow() }
        XCTAssertFalse(sent.contains("POST churches/\(church)/sundays/\(sunday)/publish"), "\(what): nothing publishes it again")
        XCTAssertEqual(store.outbox, [], what)
        XCTAssertNil(store.lastRefusal, what)
        XCTAssertEqual(store.nextDate.lineup, .published, what)
        return sent
    }

    /// The body of the last lineup save the phone sent.
    private func lineupSave() throws -> [String: Any] {
        let call = try XCTUnwrap(SyncStub.log.last { $0.key == "PUT churches/\(church)/sundays/\(sunday)/songs" }, "the lineup went to the server")
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: call.body) as? [String: Any])
    }

    /// Intent (PRD, Setlist editor states): a leader who takes every song out of a setlist the team has seen reads it as edited, since the team
    /// still has the earlier one, and Publish changes brings the team up to date.
    func testAnEmptiedPublishedSetlistReadsAsEditedUntilItIsPublishedAgain() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        func emptied(_ json: String) -> String { json.replacingOccurrences(of: #""songs":[{"#, with: #""songs":[],"x":[{"#) }
        let waiting = emptied(editWaitingJSON)
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, waiting) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, waiting) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(waiting)],"readyMarks":[],"songs":[\#(self.songJSON)]}"#)
        }
        store.saveLineup(Lineup(entries: []), for: sunday)
        XCTAssertEqual(store.nextDate.lineup, .editWaiting)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.nextDate.lineup, .editWaiting, "the badge does not flip after the sync")

        store.saveLineup(Lineup(entries: []), for: sunday, publish: true)
        XCTAssertEqual(store.nextDate.lineup, .publishingEdit, "the team still has the earlier setlist until the server answers")
        let published = emptied(sundayJSON(published: true))
        for route in ["PATCH churches/\(church)/sundays/\(sunday)", "PUT churches/\(church)/sundays/\(sunday)/songs"] {
            SyncStub.routes[route] = { _ in (200, waiting) }
        }
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (200, published) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:55Z","prefs":[],"sundays":[\#(published)],"readyMarks":[],"songs":[\#(self.songJSON)]}"#)
        }
        let sent = await requests { await engine.syncNow() }
        XCTAssertTrue(sent.contains("POST churches/\(church)/sundays/\(sunday)/publish"), "the empty setlist goes to the team")
        XCTAssertEqual(store.nextDate.lineup, .published)
        XCTAssertTrue(store.lineup(for: sunday).entries.isEmpty)
    }

    func testAnOfflinePublishReadsPublishingUntilTheServerAnswers() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        store.saveLineup(lineup, for: sunday)
        SyncStub.offline = true
        store.saveLineup(lineup, for: sunday, publish: true)
        XCTAssertEqual(store.nextDate.lineup, .publishingEdit, "the team still sees the earlier setlist")
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.lineup, .publishingEdit, "still waiting while the phone cannot reach the server")
        XCTAssertTrue(store.outbox.contains(.publish(sunday)))

        SyncStub.offline = false
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (200, self.sundayJSON(published: true)) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.nextDate.lineup, .published)
    }

    /// Intent (PLS-484): a member's Save for team sends only the team tempo. The server refuses a date or lineup save from anyone but a
    /// leader, and such a refusal stayed in Settings as "The server did not take a change". The member's own copy takes the tempo.
    func testAMembersTempoSavedForTheTeamSendsOnlyTheTempoAndLeavesThePublishedSetlistPublished() async throws {
        let (store, _, engine) = await signedIn(role: "member")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { _ in
            (200, #"{"songID":"\#(self.song)","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }
        // The tempo they practise at, which goes when they save one for the team.
        store.update(song) { $0.practiceBpm = 84 }
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.lineup, .published)
        // The server's answers to a member: a date or lineup save is a leader's, the tempo is the team's, the preferences their own.
        let refused = { (_: Data) in (403, #"{"error":true,"reason":"Your role cannot do this"}"#) }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = refused
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = refused
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = refused
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo"] = { _ in
            (
                200,
                #"{"notes":"","tempo":90,"songID":"\#(self.song)","id":"\#(self.lineupSong)","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
            )
        }

        store.saveTeamTempo(90, for: song, from: .nextDate)
        XCTAssertEqual(store.lineupSong(song)?.bpm, 90, "the member's chart and stage view play the tempo at once")
        XCTAssertEqual(store.nextDate.lineup, .published)
        let sent = await requests { await engine.syncNow() }
        XCTAssertEqual(
            sent.filter { !$0.hasPrefix("GET ") },
            [
                "PUT churches/\(church)/songs/\(song)/prefs",
                "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/tempo",
            ],
            "only the member's own preferences and the team tempo go to the server")
        let tempo = try XCTUnwrap(SyncStub.log.last { $0.key.hasSuffix("/tempo") })
        XCTAssertEqual(try JSONSerialization.jsonObject(with: tempo.body) as? [String: Int], ["tempo": 90])
        XCTAssertNil(store.lastRefusal, "Settings has no refusal to show")
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.nextDate.lineup, .published, "the setlist still shows after the sync")
    }

    func testARefusedPublishOfAnEditReturnsToEditWaiting() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.editWaitingJSON) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.editWaitingJSON) }
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (403, #"{"error":true,"reason":"Only leaders can publish"}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(self.editWaitingJSON)],"readyMarks":[],"songs":[\#(self.songJSON)]}"#
            )
        }
        store.saveLineup(lineup, for: sunday, publish: true)
        XCTAssertEqual(store.nextDate.lineup, .publishingEdit)
        await engine.syncNow()
        XCTAssertEqual(store.nextDate.lineup, .editWaiting, "the team still sees the earlier setlist, and the leader still has the edit")
    }

    func testASetlistSavedBeforePublishingExistedStillReads() throws {
        for (raw, phase) in [("published", SetlistPhase.published), ("draft", .draft), ("none", .none)] {
            let json = Data(#"{"id":"n1","date":0,"lineup":"\#(raw)"}"#.utf8)
            XCTAssertEqual(try JSONDecoder().decode(GroupDate.self, from: json).lineup, phase)
        }
    }
}
