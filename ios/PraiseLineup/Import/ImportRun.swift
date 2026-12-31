import Domain
import Foundation
import Observation

/// What the reading overlay shows while an import is read: how many files, pictures or pages are done.
struct ImportProgress: Equatable {
    var done = 0
    var total = 0
    /// Pictures take longer to read, most of all the first time, so the overlay says so.
    var pictures = false
    /// The pages of one camera scan, which are one song.
    var scan = false

    var label: String {
        guard total > 0 else { return String(localized: "Reading files") }
        if scan { return String(localized: "Reading page \(done) of \(total)") }
        return pictures ? String(localized: "Reading \(done) of \(total) pictures and files") : String(localized: "Reading \(done) of \(total) files")
    }
}

/// One import, from the moment files, photos or a scan are picked until its review is closed (PRD 7.2). The shell holds it, so it outlives the
/// Library screen. `handle(_:)` is the only place the state changes: a second run is refused while one is going, a late update of a run that was
/// cancelled or ended is dropped, and a review that finishes while an editor holds typed work waits behind a Review button instead of arriving on top of it.
/// The add target is taken when the run starts, so the songs go where the person picked then, whatever a later plus tap leaves behind.
/// Nothing is saved before the person's Save on the open review (PRD section 6.6 rule 25): `save` is the only event that answers with a save, and
/// it saves only songs that review holds. `proofs/tla/AddSongIntake.tla` states the rule and `proofs/cases/R13.sh` replays it on this code.
struct ImportRun: Equatable {
    enum State: Equatable {
        case idle
        /// Files are being read. `id` names this run, so an update from an earlier one is told apart.
        case reading(id: UUID, progress: ImportProgress, target: AddTarget)
        /// The read is done and the review waits for the person: an editor holds typed work, they are in another section, or the review's page
        /// went before they answered it.
        case reviewReady(review: ImportReview, target: AddTarget)
        /// The review is open on the Library stack.
        case reviewing(review: ImportReview, target: AddTarget)
    }

    enum Event: Equatable {
        case start(id: UUID, progress: ImportProgress, target: AddTarget)
        /// A count of files, pictures or pages read; the count only goes up.
        case progress(id: UUID, done: Int, total: Int)
        /// The read is done. `opensNow` says nothing holds the person back: no typed work, and they are in the Library.
        case finished(id: UUID, review: ImportReview, opensNow: Bool)
        /// Cancel on the overlay.
        case cancel
        /// Not now on the held bar: the read songs are dropped and the run ends.
        case dismissReview
        /// Review was tapped (after the leaving question, when typed work was held).
        case openReview
        /// A review opened with no read before it, as a launch for tests does (`-plRoute import`).
        case launched(review: ImportReview, target: AddTarget)
        /// Save on the open review, with the songs still to save there: the song editor may have saved some from the check page.
        case save([Song])
        /// The review left the Library stack: saved, backed out of or replaced.
        case reviewClosed
        /// The review's page went without an answer, as when the server ends the sign-in: it waits again.
        case reviewPutAway
        /// The person left, and what was read goes with everything else of theirs.
        case personLeft
    }

    enum Effect: Equatable {
        /// Tell the readers to stop at the next file, photo or page.
        case stopReading(UUID)
        /// Put the review on the Library stack.
        case showReview(ImportReview, AddTarget)
        /// Put these songs in the library.
        case save([Song], AddTarget)
    }

    private(set) var state: State = .idle

    var isIdle: Bool { state == .idle }
    var progress: ImportProgress? { if case .reading(_, let progress, _) = state { progress } else { nil } }
    var heldReview: Bool { if case .reviewReady = state { true } else { false } }

    /// The one place the state changes.
    mutating func handle(_ event: Event) -> [Effect] {
        switch (state, event) {
        case (.idle, .start(let id, let progress, let target)):
            state = .reading(id: id, progress: progress, target: target)
            return []
        case (.reading(let id, var shown, let target), .progress(let eventID, let done, let total)) where id == eventID:
            // The count only goes up, whatever order the updates reach the screen in.
            guard done > shown.done else { return [] }
            shown.done = done
            shown.total = total
            state = .reading(id: id, progress: shown, target: target)
            return []
        case (.reading(let id, _, let target), .finished(let eventID, let review, let opensNow)) where id == eventID:
            if opensNow {
                state = .reviewing(review: review, target: target)
                return [.showReview(review, target)]
            }
            state = .reviewReady(review: review, target: target)
            return []
        case (.reading(let id, _, _), .cancel):
            state = .idle
            return [.stopReading(id)]
        case (.reviewReady(let review, let target), .openReview):
            state = .reviewing(review: review, target: target)
            return [.showReview(review, target)]
        case (.idle, .launched(let review, let target)):
            state = .reviewing(review: review, target: target)
            return []
        case (.reviewing(let review, let target), .save(let songs)):
            // The review stays open: a Just me player past the free songs is offered Plus there.
            return [.save(songs.filter(review.newSongs.contains), target)]
        case (.reviewReady, .dismissReview):
            state = .idle
            return []
        case (.reviewing, .reviewClosed):
            state = .idle
            return []
        case (.reviewing(let review, let target), .reviewPutAway):
            state = .reviewReady(review: review, target: target)
            return []
        case (.reading(let id, _, _), .personLeft):
            state = .idle
            return [.stopReading(id)]
        case (.reviewReady, .personLeft), (.reviewing, .personLeft):
            state = .idle
            return []
        default:
            // A second start while one is going, an update of a run that ended, a Cancel with nothing reading, a Save with no review open.
            return []
        }
    }
}

/// The shell's one import run, with what its moves ask for done here: the readers stop, the review goes where the shell says, and the songs
/// of a Save go to the library.
@MainActor @Observable
final class ImportRunHost {
    private(set) var run = ImportRun()
    /// Says whether a finished review may open at once: the person holds no typed work and is in the Library. Set by the shell.
    @ObservationIgnored var opensNow: () -> Bool = { true }
    /// Puts the review on the Library stack. Set by the shell.
    @ObservationIgnored var show: (ImportReview, AddTarget) -> Void = { _, _ in }
    /// Puts one song in the library; false when a Just me player has no free song left. Set by the overlay, which is up as long as the app is.
    @ObservationIgnored var add: (Song, AddTarget) -> Bool = { _, _ in false }
    @ObservationIgnored private var stopper: ImportStop?

    /// Starts a run unless one is going; says whether it started. `work` reads off the main thread, hearing progress and the stop.
    /// `existing` answers with a library's songs, and the run asks it for its own target's.
    @discardableResult
    func start(
        _ progress: ImportProgress, target: AddTarget, existing: @escaping @MainActor (AddTarget) -> [Song],
        work: @escaping @Sendable (ImportStop, @escaping @Sendable (Int, Int) -> Void) async -> [ImportCandidate]
    ) -> Bool {
        let id = UUID()
        guard run.isIdle else { return false }
        send(.start(id: id, progress: progress, target: target))
        let stop = ImportStop()
        stopper = stop
        Task.detached(priority: .userInitiated) {
            let candidates = await work(stop) { done, total in
                Task { @MainActor [weak self] in self?.send(.progress(id: id, done: done, total: total)) }
            }
            guard !stop.isStopped else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                // The marks "In library" come from the songs held now, so a song that arrived by sync during the read is not offered as new.
                send(.finished(id: id, review: SongImport.review(candidates, existing: existing(target)), opensNow: opensNow()))
            }
        }
        return true
    }

    /// Returns the songs the event put in the library, which only a Save does.
    @discardableResult
    func send(_ event: ImportRun.Event) -> [Song] {
        var saved: [Song] = []
        for effect in run.handle(event) {
            switch effect {
            case .stopReading: stopper?.stop()
            case .showReview(let review, let target): show(review, target)
            case .save(let songs, let target): saved += songs.filter { add($0, target) }
            }
        }
        return saved
    }
}

/// Said to the readers when the person cancels: they stop between files, photos and pages.
final class ImportStop: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    var isStopped: Bool { lock.withLock { stopped } }
    func stop() { lock.withLock { stopped = true } }
}
