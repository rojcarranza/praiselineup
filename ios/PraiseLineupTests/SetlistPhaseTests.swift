import XCTest
@testable import PraiseLineup

/// Intent (PLS-374, the captain's decision): when a leader edits a published setlist, it returns to draft until the leader publishes
/// again, in a group on the server too; and the editor, the Schedule and the team read one phase, which says Publishing, not Published,
/// while a publish still waits to be sent.
@MainActor
final class SetlistPhaseTests: SyncTestCase {
    private let published = Date(timeIntervalSince1970: 1_800_000_000)

    func testEveryMoveOfThePhaseIsOneFunction() {
        let edit = SetlistPhase.Event.edited(songCount: 2)
        XCTAssertEqual(SetlistPhase.published.after(edit), .draft, "an edit returns a published setlist to draft")
        XCTAssertEqual(SetlistPhase.draft.after(edit), .draft)
        XCTAssertEqual(SetlistPhase.none.after(edit), .draft)
        XCTAssertEqual(SetlistPhase.draft.after(.edited(songCount: 0)), .none, "an emptied setlist is no setlist, as the server reads it")
        XCTAssertEqual(SetlistPhase.published.after(.edited(songCount: 0)), .none)
        XCTAssertEqual(SetlistPhase.publishing.after(edit), .publishing, "the waiting publish sends the setlist as it then stands")
        XCTAssertEqual(SetlistPhase.publishing.after(.edited(songCount: 0)), .none, "a setlist emptied while its publish waits is no setlist")
        XCTAssertEqual(SetlistPhase.draft.after(.publishTapped), .publishing)
        XCTAssertEqual(SetlistPhase.none.after(.publishTapped), .none, "there is nothing to publish")
        XCTAssertEqual(SetlistPhase.publishing.after(.serverPublished), .published)
        XCTAssertEqual(SetlistPhase.publishing.after(.publishRefused), .draft)
        XCTAssertEqual(SetlistPhase.published.after(.publishRefused), .published)
    }

    func testAPulledSetlistIsReadTheSameWayForEveryone() {
        XCTAssertEqual(SetlistPhase.none.after(.pulled(publishedAt: published, songCount: 2)), .published)
        XCTAssertEqual(SetlistPhase.published.after(.pulled(publishedAt: nil, songCount: 2)), .draft, "another leader's edit shows here")
        XCTAssertEqual(SetlistPhase.draft.after(.pulled(publishedAt: published, songCount: 2)), .published, "another leader's publish shows here")
        XCTAssertEqual(SetlistPhase.draft.after(.pulled(publishedAt: nil, songCount: 0)), .none)
        XCTAssertEqual(SetlistPhase.publishing.after(.pulled(publishedAt: nil, songCount: 2)), .publishing, "a publish still waiting is not undone by a pull")
    }

    func testAnEditToAPublishedSetlistOnThisDeviceReturnsItToDraft() {
        let store = ChurchStore(directory: dir)
        let id = store.thisSunday.id
        XCTAssertEqual(store.thisSunday.lineup, .published)
        var lineup = store.lineup(for: id)
        lineup.scriptNote = "Pray first"
        store.saveLineup(lineup, for: id)
        XCTAssertEqual(store.thisSunday.lineup, .draft)
        store.saveLineup(lineup, for: id, publish: true)
        XCTAssertEqual(store.thisSunday.lineup, .published, "with no server to wait for, publishing is done at once")
        store.saveLineup(Lineup(entries: []), for: id)
        XCTAssertEqual(store.thisSunday.lineup, .none)
    }

    func testAnEditToAPublishedSetlistInAServerGroupReturnsItToDraft() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.lineup, .published)
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        store.saveLineup(lineup, for: sunday)
        XCTAssertEqual(store.thisSunday.lineup, .draft)
        XCTAssertFalse(store.outbox.contains(.publish(sunday)), "the edit does not publish again by itself")
    }

    func testAnEmptiedSetlistReadsNoSetlistBeforeAndAfterTheServerAnswers() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        let empty = sundayJSON(published: false).replacingOccurrences(of: #""songs":[{"#, with: #""songs":[],"x":[{"#)
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, empty) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, empty) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(empty)],"readyMarks":[],"songs":[\#(self.songJSON)]}"#)
        }
        store.saveLineup(Lineup(entries: []), for: sunday)
        XCTAssertEqual(store.thisSunday.lineup, SetlistPhase.none)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.thisSunday.lineup, SetlistPhase.none, "the badge does not flip after the sync")
    }

    func testAnOfflinePublishReadsPublishingUntilTheServerAnswers() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        store.saveLineup(lineup, for: sunday)
        SyncStub.offline = true
        store.saveLineup(lineup, for: sunday, publish: true)
        XCTAssertEqual(store.thisSunday.lineup, .publishing)
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.lineup, .publishing, "still waiting while the phone cannot reach the server")
        XCTAssertTrue(store.outbox.contains(.publish(sunday)))

        SyncStub.offline = false
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (200, self.sundayJSON(published: true)) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.thisSunday.lineup, .published)
    }

    /// A drummer's tempo for the team is a tweak to one song, not an edit of the setlist: This Sunday stays visible to the team.
    func testATempoSavedForTheTeamLeavesAPublishedSetlistPublishedInAServerGroup() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.lineup, .published)
        store.setLineupBpm(90, for: song)
        XCTAssertEqual(store.thisSunday.lineup, .published)
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (403, #"{"error":true,"reason":"Only leaders can publish"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.lineup, .published, "a refused re-publish does not hide the setlist")
    }

    func testARefusedPublishReturnsToDraft() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var lineup = store.lineup(for: sunday)
        lineup.scriptNote = "Pray later"
        SyncStub.routes["PATCH churches/\(church)/sundays/\(sunday)"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { _ in (200, self.sundayJSON(published: false)) }
        SyncStub.routes["POST churches/\(church)/sundays/\(sunday)/publish"] = { _ in (403, #"{"error":true,"reason":"Only leaders can publish"}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(self.sundayJSON(published: false))],"readyMarks":[],"songs":[\#(self.songJSON)]}"#)
        }
        store.saveLineup(lineup, for: sunday, publish: true)
        XCTAssertEqual(store.thisSunday.lineup, .publishing)
        await engine.syncNow()
        XCTAssertEqual(store.thisSunday.lineup, .draft, "the team does not see the songs, so the editor does not say they do")
    }

    func testASetlistSavedBeforePublishingExistedStillReads() throws {
        for (raw, phase) in [("published", SetlistPhase.published), ("draft", .draft), ("none", .none)] {
            let json = Data(#"{"id":"n1","date":0,"lineup":"\#(raw)"}"#.utf8)
            XCTAssertEqual(try JSONDecoder().decode(Service.self, from: json).lineup, phase)
        }
    }
}
