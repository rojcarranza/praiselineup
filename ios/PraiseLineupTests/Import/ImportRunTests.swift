import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 plan, change 14 Import run; build-plan.md): an import can be cancelled, a second run is refused while one is going, a late
/// update of a run that ended or was cancelled is dropped, and a review that finishes while an editor holds typed work waits behind a Review
/// button instead of landing on it. Where the songs go is the target taken when the run started.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var number = 0
    var value: Int {
        get { lock.withLock { number } }
        set { lock.withLock { number = newValue } }
    }
}

private final class Held: @unchecked Sendable {
    private let lock = NSLock()
    private var held: [Song] = []
    var songs: [Song] {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }
}

@MainActor
final class ImportRunTests: XCTestCase {
    private let run1 = UUID()
    private let target = AddTarget.group(UUID())
    private var review: ImportReview { ImportReview(fileCount: 3) }

    private func reading(_ id: UUID? = nil, total: Int = 3) -> ImportRun {
        var run = ImportRun()
        _ = run.handle(.start(id: id ?? run1, progress: ImportProgress(total: total, pictures: true), target: target))
        return run
    }

    func testCancelStopsTheReadersAndGoesIdle() {
        var run = reading()
        XCTAssertEqual(run.handle(.cancel), [.stopReading(run1)])
        XCTAssertTrue(run.isIdle)
    }

    func testAnUpdateAfterCancelIsDroppedAndTheNextRunIsNotTouched() {
        var run = reading()
        _ = run.handle(.cancel)
        XCTAssertEqual(run.handle(.progress(id: run1, done: 2, total: 3)), [])
        XCTAssertEqual(run.handle(.finished(id: run1, review: review, opensNow: true)), [], "a cancelled read never opens a review")
        XCTAssertTrue(run.isIdle)
        let second = UUID()
        _ = run.handle(.start(id: second, progress: ImportProgress(total: 2), target: .mine))
        XCTAssertEqual(run.handle(.finished(id: run1, review: review, opensNow: true)), [], "the first run's end does not end the second")
        XCTAssertNotNil(run.progress)
    }

    func testASecondRunIsRefusedWhileOneReadsAndWhileItsReviewIsHeldOrOpen() {
        var run = reading()
        let start = ImportRun.Event.start(id: UUID(), progress: ImportProgress(), target: .mine)
        XCTAssertEqual(run.handle(start), [])
        XCTAssertEqual(run.progress?.total, 3, "the first run is untouched")
        _ = run.handle(.finished(id: run1, review: review, opensNow: false))
        let held = run
        XCTAssertEqual(run.handle(start), [])
        XCTAssertEqual(run, held)
        _ = run.handle(.openReview)
        let open = run
        XCTAssertEqual(run.handle(start), [])
        XCTAssertEqual(run, open)
    }

    func testTheCountOnlyGoesUp() {
        var run = reading()
        _ = run.handle(.progress(id: run1, done: 2, total: 3))
        _ = run.handle(.progress(id: run1, done: 1, total: 3))
        XCTAssertEqual(run.progress?.done, 2)
    }

    func testAFinishedReadOpensTheReviewAtOnceWhenNothingHoldsThePersonBack() {
        var run = reading()
        XCTAssertEqual(run.handle(.finished(id: run1, review: review, opensNow: true)), [.showReview(review, target)])
        XCTAssertEqual(run.state, .reviewing(review: review, target: target))
    }

    func testAFinishedReadWaitsBehindReviewWhileAnEditorHoldsWork() {
        var run = reading()
        XCTAssertEqual(run.handle(.finished(id: run1, review: review, opensNow: false)), [], "nothing lands on the editor")
        XCTAssertTrue(run.heldReview)
        XCTAssertEqual(run.handle(.openReview), [.showReview(review, target)])
        XCTAssertEqual(run.state, .reviewing(review: review, target: target))
    }

    func testClosingTheReviewEndsTheRun() {
        var run = reading()
        _ = run.handle(.finished(id: run1, review: review, opensNow: true))
        _ = run.handle(.reviewClosed)
        XCTAssertTrue(run.isIdle)
    }

    /// Intent (the owner's approved ruling of December 2026): "What someone types stays when its page closes for any reason. A draft stays until
    /// they save or discard it."
    func testAReviewWhosePageWentUnansweredWaitsForThePerson() {
        var run = reading()
        _ = run.handle(.finished(id: run1, review: review, opensNow: true))
        XCTAssertEqual(run.handle(.reviewPutAway), [])
        XCTAssertTrue(run.heldReview)
        XCTAssertEqual(run.handle(.openReview), [.showReview(review, target)])
    }

    /// Nothing of a person stays for the next one.
    func testARunGoesWithThePersonWhereverItIs() {
        for (opensNow, ends) in [(false, false), (false, true), (true, true)] {
            var run = reading()
            if ends { _ = run.handle(.finished(id: run1, review: review, opensNow: opensNow)) }
            XCTAssertEqual(run.handle(.personLeft), ends ? [] : [.stopReading(run1)])
            XCTAssertTrue(run.isIdle)
        }
    }

    /// Intent (PRD section 6.6, rule 25): "Nothing a person brings to Add song is saved before they tap Save." `proofs/cases/R13.sh` plays the
    /// orders on a real sheet; here, Save takes only songs the review holds, puts them where Add to stood, and says which had room.
    func testSaveOnTheOpenReviewPutsItsSongsInTheLibraryAndLeavesTheReviewOpen() {
        let songs = ["one", "two"].map { Song(id: $0, title: $0, artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello") }
        let other = Song(id: "other", title: "other", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello")
        let host = ImportRunHost()
        var added: [(id: String, target: AddTarget)] = []
        host.add = { song, target in
            added.append((song.id, target))
            return song.id == "one"
        }
        XCTAssertEqual(host.send(.save(songs)), [], "no review is open")
        host.send(.launched(review: ImportReview(songs: songs.map { ImportSong(song: $0, files: []) }), target: target))
        XCTAssertEqual(added.count, 0, "opening the review saves nothing")
        XCTAssertEqual(host.send(.save(songs + [other])).map(\.id), ["one"], "the free songs ran out after one")
        XCTAssertEqual(added.map(\.id), ["one", "two"])
        XCTAssertEqual(added.map(\.target), [target, target])
        XCTAssertFalse(host.run.isIdle, "the Plus offer opens over the review")
    }

    func testNotNowOnAHeldReviewEndsTheRunSoAnotherCanStart() {
        var run = reading()
        _ = run.handle(.finished(id: run1, review: review, opensNow: false))
        XCTAssertEqual(run.handle(.dismissReview), [])
        XCTAssertTrue(run.isIdle)
    }

    func testReviewOrCancelWithNothingToOpenDoesNothing() {
        var run = ImportRun()
        XCTAssertEqual(run.handle(.openReview), [])
        XCTAssertEqual(run.handle(.cancel), [])
        XCTAssertEqual(run.handle(.reviewClosed), [])
        XCTAssertTrue(run.isIdle)
    }

    /// The host: Cancel stops the readers between files, so a big batch ends early, and no review opens.
    func testCancelStopsAReadBetweenFilesAndOpensNoReview() async throws {
        let host = ImportRunHost()
        var shown = 0
        host.show = { _, _ in shown += 1 }
        let started = expectation(description: "first file read")
        let ended = expectation(description: "work returned")
        let counted = Counter()
        XCTAssertTrue(
            host.start(ImportProgress(total: 100), target: .mine, existing: { _ in [] }) { stop, progress in
                var done: [ImportCandidate] = []
                for n in 1...100 where !stop.isStopped {
                    progress(n, 100)
                    counted.value = n
                    if n == 1 { started.fulfill() }
                    try? await Task.sleep(for: .milliseconds(20))
                    done.append(ImportCandidate(url: URL(fileURLWithPath: "/x\(n)"), kind: .chordPro))
                }
                ended.fulfill()
                return done
            })
        XCTAssertFalse(host.start(ImportProgress(total: 1), target: .mine, existing: { _ in [] }) { _, _ in [] }, "a second run is refused while one reads")
        await fulfillment(of: [started], timeout: 5)
        host.send(.cancel)
        await fulfillment(of: [ended], timeout: 5)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertLessThan(counted.value, 100, "the read stopped early")
        XCTAssertEqual(shown, 0)
        XCTAssertTrue(host.run.isIdle)
    }

    func testAFinishedReadMarksSongsThatArrivedWhileItReadAsAlreadyInTheLibrary() async throws {
        let host = ImportRunHost()
        let shown = expectation(description: "review shown")
        var got: ImportReview?
        host.show = { review, _ in
            got = review
            shown.fulfill()
        }
        let song = Song(id: "arrived", title: "Arrived", artist: "Trad", key: "G", time: "4/4", bpm: 70, chordPro: "[G]Hello")
        let held = Held()
        host.start(
            ImportProgress(total: 1), target: .mine, existing: { _ in held.songs },
            work: { _, _ in
                held.songs = [song]  // sync brings the song in while the file is read
                var c = ImportCandidate(url: URL(fileURLWithPath: "/arrived.cho"), kind: .chordPro)
                c.song = song
                return [c]
            })
        await fulfillment(of: [shown], timeout: 5)
        XCTAssertEqual(got?.songs.first?.alreadyInLibrary, true)
    }
}
