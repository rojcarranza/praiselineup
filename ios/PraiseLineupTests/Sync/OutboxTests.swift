import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 change 3, Outbox value): one value holds the changes waiting for the server and names the one on its way, so finishing or
/// refusing a send acts on that change and never on whichever row is first, and a change made during a send is never dropped unsent.
/// The moves are pure, so they are tested without a server; the store tests drive the same moves through the screens' own calls.
final class OutboxMovesTests: XCTestCase {
    func testAChangeQueuedDuringItsSendWaitsAgainButTwoWaitingCopiesAreOne() {
        var box = Outbox().after(.enqueue(.song("a"))).after(.enqueue(.song("a")))
        XCTAssertEqual(box.waiting, [.song("a")], "the same change waiting twice is one entry")
        box = box.after(.begin)
        XCTAssertEqual(box.phase, .sending)
        box = box.after(.enqueue(.song("a")))
        XCTAssertEqual(box.phase, .sendingWithFollowUp, "its request was built before this edit, so it goes once more")
        XCTAssertEqual(Array(box), [.song("a"), .song("a")])
    }

    func testFinishingTakesOffTheChangeOnItsWayNotTheFirstRow() {
        var box = Outbox().after(.enqueue(.song("a"))).after(.begin).after(.enqueue(.removeSong("b")))
        box = box.after(.finish)
        XCTAssertEqual(box.waiting, [.removeSong("b")], "the change queued during the send stays")
        XCTAssertNil(box.sending)
        XCTAssertEqual(box.after(.finish), box, "finishing with nothing on its way changes nothing")
        XCTAssertEqual(box.after(.refuse), box)
    }

    func testAStoppedSendPutsTheChangeBackFirstAndMergesItsFollowUp() {
        var box = Outbox().after(.enqueue(.song("a"))).after(.enqueue(.song("b"))).after(.begin).after(.enqueue(.song("a")))
        box = box.after(.offline)
        XCTAssertEqual(box.waiting, [.song("a"), .song("b")], "back to the front; its follow-up merged into it")
    }

    /// Intent (PRD 6.6 rule 22, an edit made while it says Publishing goes to the team with that publish): a publish asked for again by an edit
    /// goes behind it, also when the first one's answer is lost. Back at the front, it would leave the edit waiting for the next tap on Publish.
    func testAPublishWhoseAnswerIsLostGoesBehindTheEditThatAskedForItAgain() {
        let edits: [OutboxOp] = [.sunday("a"), .lineup("a"), .publish("a")]
        let box = edits.reduce(Outbox().after(.enqueue(.publish("a"))).after(.begin)) { $0.after(.enqueue($1)) }
        XCTAssertEqual(box.after(.offline).waiting, edits)
        let alone = Outbox().after(.enqueue(.publish("a"))).after(.enqueue(.sunday("b"))).after(.begin)
        XCTAssertEqual(alone.after(.offline).waiting, [.publish("a"), .sunday("b")], "with no edit since, it goes first again")
    }

    func testDiscardingNeverDropsTheChangeOnItsWayAndRenamingRewritesIt() {
        var box = Outbox().after(.enqueue(.song("a"))).after(.enqueue(.ink("a"))).after(.begin)
        box = box.after(.discard { $0 == .song("a") || $0 == .ink("a") })
        XCTAssertEqual(box.sending, .song("a"))
        XCTAssertTrue(box.waiting.isEmpty)
        box = box.after(.enqueue(.removeSong("a"))).after(.rename { $0 == .song("a") ? .song("z") : $0 == .removeSong("a") ? .removeSong("z") : $0 })
        XCTAssertEqual(Array(box), [.song("z"), .removeSong("z")])
    }

    func testTheSavedValueIsOneListWithTheChangeOnItsWayFirstAndAnOldStoreStillReads() throws {
        let box = Outbox().after(.enqueue(.song("a"))).after(.enqueue(.song("b"))).after(.begin)
        let data = try JSONEncoder().encode(box)
        XCTAssertEqual(try JSONDecoder().decode([OutboxOp].self, from: data), [.song("a"), .song("b")], "church.json keeps its array")
        let back = try JSONDecoder().decode(Outbox.self, from: data)
        XCTAssertNil(back.sending, "nothing is on its way at launch")
        XCTAssertEqual(back.waiting, [.song("a"), .song("b")], "a change that was on its way is sent again")
    }
}

@MainActor
final class OutboxStoreTests: SyncTestCase {
    private var unusedChanges: String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songJSON)]}"#
    }
    private var songPath: String { "churches/\(church)/songs/\(song)" }

    /// A group song deleted while its edit is on its way: the delete is not dropped by the edit's answer. What the person set on the song goes
    /// before the delete, since the server can refuse that and the song then shows again (random-orders.txt, `marks song 1 ; A removes song 1`).
    func testADeleteQueuedDuringASongSaveIsNotDropped() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.enqueue(.song(song))
        store.enqueue(.prefs(song))
        XCTAssertEqual(store.beginSending(), .song(song))
        store.removeSong(song)
        XCTAssertEqual(store.outbox.sending, .song(song), "the edit on its way stays")
        XCTAssertEqual(store.outbox.waiting, [.prefs(song), .removeSong(song)], "the delete waits behind it and the settings")
        store.finishSending()
        XCTAssertEqual(store.outbox, [.prefs(song), .removeSong(song)], "the answer finished the edit, not the delete")
    }

    func testAnEditsAnswerDoesNotShowADeletedSongAgain() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.enqueue(.song(song))
        _ = store.beginSending()
        store.removeSong(song)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let dto = try! decoder.decode(SongDTO.self, from: Data(songJSON.utf8))
        store.applySaved(dto, replacing: song)
        XCTAssertFalse(store.songs.contains { $0.id == song }, "the delete is still waiting, so the song stays out of the Library")
    }

    /// A new group song deleted during its first save: the delete follows the song to the server's id.
    func testADeleteQueuedDuringAFirstSaveFollowsTheSongToTheServersId() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.mutate { $0.customSongs.append(Song(id: "local-new", title: "New", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "{title: New}\n[G]La")) }
        store.enqueue(.song("local-new"))
        _ = store.beginSending()
        store.removeSong("local-new")
        XCTAssertEqual(store.outbox.waiting, [.removeSong("local-new")], "kept, not finished as if the server never heard of it")
        store.mutate { $0.renameSong("local-new", to: self.song) }
        XCTAssertEqual(Array(store.outbox), [.song(song), .removeSong(song)], "a queued delete is renamed with its song")
    }

    /// A refusal drops the change that was refused, not the first row.
    func testARefusalDropsTheChangeOnItsWay() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.enqueue(.block("Sam"))
        XCTAssertEqual(store.beginSending(), .block("Sam"))
        store.enqueue(.block("Lee"))
        store.refuseSending(because: "no")
        XCTAssertEqual(store.outbox, [.block("Lee")])
        XCTAssertEqual(store.lastRefusal, "no")
    }

    /// A send that stops (offline) keeps the change, first in line.
    func testAStoppedSendKeepsTheChange() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.enqueue(.block("Sam"))
        store.enqueue(.block("Lee"))
        _ = store.beginSending()
        store.sendStopped()
        XCTAssertEqual(store.outbox, [.block("Sam"), .block("Lee")])
        XCTAssertNil(store.outbox.sending)
    }

    /// Review finding: after a refused first save a later delete only drops the item here. The save keeps its key, since the server may have the
    /// item from a send before: `SongEditAfterTimeoutTests`, and the same for a date and an event.
    func testARefusedFirstSaveNoLongerCountsAsStarted() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        for things in ["songs", "events"] { SyncStub.routes["POST churches/\(church)/\(things)"] = { _ in (403, #"{"error":true,"reason":"no"}"#) } }
        store.add(Song(id: "local-song", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: [], chordPro: "[D]Holy"))
        store.enqueue(.event("local-event"))
        store.mutate { $0.sync?.events = [GroupEvent(id: "local-event", title: "Picnic", startsAt: .now, endsAt: nil, place: "", note: "")] }
        await engine.syncNow()
        let sent = SyncStub.log.map(\.key).filter { ["POST churches/\(church)/songs", "POST churches/\(church)/events"].contains($0) }
        XCTAssertEqual(sent.count, 2, "each went once and was refused")
        for id in ["local-song", "local-event"] {
            XCTAssertEqual(store.state.sync?.firstSaves[id]?.phase, .refused)
            XCTAssertEqual(store.state.sync?.firstSaveStarted(id), false, "a delete has nothing to follow")
        }
    }

    /// Review finding: changes that waited behind a removal must not go to the song the server no longer has.
    func testFinishingASongRemovalDropsItsWaitingFollowUps() async {
        let (store, _, engine) = await signedIn(changes: unusedChanges)
        await engine.syncNow()
        store.enqueue(.prefs(song))
        store.enqueue(.ink(song))
        store.enqueue(.lineNote(song))
        store.enqueue(.block("Sam"))
        store.finishRemovingSong(song)
        XCTAssertEqual(Array(store.outbox), [.block("Sam")])
    }
}
