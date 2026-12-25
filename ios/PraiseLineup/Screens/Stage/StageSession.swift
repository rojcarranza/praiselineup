import Domain
import UIKit

/// Where stage mode is in the lineup and on the page and what the pedal keys do (tech spec 10); `ScreenAwake` keeps the screen on.
/// A tap or a key turns to the next page when the song runs over one page, and to the next song otherwise (PRE-9 assumption 7);
/// at the last page of the last song it stays. Nothing here ever leaves stage mode: only the hold does.
@Observable
@MainActor
final class StageSession {
    private(set) var count: Int
    private(set) var index: Int
    private(set) var page = 0
    /// How many pages the current song has, set by the view once it has fitted the chart.
    var pageCount = 1 { didSet { page = min(page, max(pageCount - 1, 0)) } }
    /// Tempos a drummer adjusted on stage; they last for the session and never change the team tempo.
    var tempos: [String: Int] = [:]
    /// When the tap, swipe or key that moved to the current song happened.
    private(set) var movedAt = Date()
    /// How many times this person turned a page or song themselves. A move the leader made for them (`jump`) or the lineup made does not count.
    private(set) var moves = 0
    /// When this person tapped Start stage mode. The cover's view is built before it shows, so the view cannot carry the time itself.
    static var requestedAt: Date?

    init(count: Int, start: Int = 0) {
        self.count = max(count, 0)
        index = min(max(start, 0), max(count - 1, 0))
    }

    /// The lineup changed under a running set: the count and the song on screen follow it. A move to another song opens on its first
    /// page; the same song, wherever the lineup put it, keeps its page.
    func follow(count newCount: Int, index newIndex: Int, sameSong: Bool) {
        count = max(newCount, 0)
        index = min(max(newIndex, 0), max(count - 1, 0))
        if !sameSong {
            page = 0
            movedAt = Date()
        }
    }

    var hasNext: Bool { index + 1 < count }
    var hasPrevious: Bool { index > 0 }
    var isLastPage: Bool { page >= pageCount - 1 }

    /// Next page, or the next song from its first page; stays on the last page of the last song.
    func advance() {
        if !isLastPage {
            page += 1
            moves += 1
        } else if hasNext {
            index += 1
            page = 0
            movedAt = Date()
            moves += 1
        }
    }

    /// Previous page, or the previous song from its first page; stays on the first page of the first song.
    func back() {
        if page > 0 {
            page -= 1
            moves += 1
        } else if hasPrevious {
            index -= 1
            page = 0
            movedAt = Date()
            moves += 1
        }
    }

    func go(to i: Int) {
        guard (0..<count).contains(i), i != index else { return }
        index = i
        page = 0
        movedAt = Date()
        moves += 1
    }

    /// The leader's place (follow-the-leader): another song opens on the page asked for, which the fit trims to the song's last page once it
    /// has run; the same song, at this place or another copy of it in the lineup, has no new fit and takes the page at once, trimmed to its
    /// last. Not a move of this person's own.
    func jump(index target: Int, page: Int, sameSong: Bool) {
        guard (0..<count).contains(target) else { return }
        if target != index {
            index = target
            movedAt = Date()
        }
        self.page = sameSong ? min(max(page, 0), max(pageCount - 1, 0)) : max(page, 0)
    }

    enum Move { case next, previous }

    /// Bluetooth page-turner pedals send arrow or page keys (PRD 6.1 F): right, down, page down and space go forward; left, up
    /// and page up go back. Keys are matched by their HID usage, which is what a pedal sends whatever its layout.
    nonisolated static func move(for key: UIKeyboardHIDUsage) -> Move? {
        switch key {
        case .keyboardRightArrow, .keyboardDownArrow, .keyboardPageDown, .keyboardSpacebar: .next
        case .keyboardLeftArrow, .keyboardUpArrow, .keyboardPageUp: .previous
        default: nil
        }
    }

    func handle(_ key: UIKeyboardHIDUsage) -> Bool {
        guard let move = Self.move(for: key) else { return false }
        switch move {
        case .next: advance()
        case .previous: back()
        }
        return true
    }
}

/// One run of stage mode, from the request to the hold that ends it, and the one owner of what it plays. A set is pinned when it
/// starts (which date, which songs); a change to the lineup while it plays is followed at once and the song on screen
/// stays on screen, wherever the lineup moved it. Nothing but `exit` ends a run, so an empty or shrinking lineup never strands it.
@Observable
@MainActor
final class StageRun {
    /// What a run pinned when it started. `songIDs` is never empty.
    struct Play: Equatable {
        let dateID: String?
        var songIDs: [String]
    }

    enum Phase: Equatable {
        case closed
        case playing(Play)
    }
    enum Refusal: Equatable { case noSongs, firstRun, alreadyPlaying }
    enum Answer: Equatable {
        case none
        case refused(Refusal)
        /// The song on screen is another song than before, though the person did not move: its click and recording no longer fit.
        case songChanged
        case closed
    }

    private(set) var phase: Phase = .closed
    private(set) var session = StageSession(count: 0)
    /// Follow-the-leader for this run, when the date is a published one the person's group shares; nil plays from the phone alone.
    private(set) var follow: LeaderFollow?
    /// A run on a passed date: played alone, so it never joins a leader's live position and a leader's turns never reach the team.
    private(set) var isPractice = false

    var isPlaying: Bool { if case .playing = phase { true } else { false } }
    var play: Play? { if case .playing(let play) = phase { play } else { nil } }

    /// Opens the run on the songs a request resolved to. No songs, or a person still on first run, refuse it.
    @discardableResult
    func start(dateID: String?, songIDs: [String], firstRun: Bool = false, index: Int = 0, practice: Bool = false) -> Answer {
        if isPlaying { return .refused(.alreadyPlaying) }
        if firstRun {
            phase = .closed
            return .refused(.firstRun)
        }
        if songIDs.isEmpty {
            phase = .closed
            return .refused(.noSongs)
        }
        session = StageSession(count: songIDs.count, start: index)
        isPractice = practice
        phase = .playing(Play(dateID: dateID, songIDs: songIDs))
        return .none
    }

    /// Joins this run to the leader's live position, or none. Called once, right after a run opens.
    func joinLeader(_ leader: LeaderFollow?) { if isPlaying, !isPractice { follow = leader } }

    /// The lineup now holds `songIDs`. The song on screen stays on screen when it is still there; when it is gone, the run stays at its place
    /// (or the new last song). A lineup left empty keeps the pinned songs: only the hold exits.
    @discardableResult
    func lineupChanged(_ songIDs: [String]) -> Answer {
        guard case .playing(var play) = phase else { return .none }
        guard !songIDs.isEmpty, songIDs != play.songIDs else { return .none }
        let before = play.songIDs.indices.contains(session.index) ? play.songIDs[session.index] : nil
        // A song can stand twice in a lineup (once in each set): the copy nearest the old place is the one on screen, the later one when two are as near.
        let copies = songIDs.indices.filter { songIDs[$0] == before }
        let nearest = copies.min { (abs($0 - session.index), -$0) < (abs($1 - session.index), -$1) }
        let target = nearest ?? session.index
        play.songIDs = songIDs
        phase = .playing(play)
        let found = nearest != nil
        session.follow(count: songIDs.count, index: target, sameSong: found)
        let after = songIDs.indices.contains(session.index) ? songIDs[session.index] : nil
        return before == after ? .none : .songChanged
    }

    /// The songs a run draws: each pinned song as the date's lineup plays it (its key, tempo, time and note), and, for one the lineup no
    /// longer holds, the library's own copy, so a lineup emptied or changed under a set still leaves the set playing.
    static func songs(for ids: [String], lineup: [Song], library: (String) -> Song?) -> [Song] {
        ids.compactMap { id in lineup.first { $0.id == id } ?? library(id) }
    }

    @discardableResult
    func exit() -> Answer {
        guard phase != .closed else { return .none }
        follow?.stop()
        follow = nil
        isPractice = false
        phase = .closed
        return .closed
    }
}
