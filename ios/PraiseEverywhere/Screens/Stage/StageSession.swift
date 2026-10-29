import UIKit

/// Where stage mode is in the lineup and on the page, what the pedal keys do, and the screen staying awake (tech spec 10).
/// A tap or a key turns to the next page when the song runs over one page, and to the next song otherwise (PRE-9 assumption 7);
/// at the last page of the last song it stays. Nothing here ever leaves stage mode: only the hold does.
@Observable
@MainActor
final class StageSession {
    let count: Int
    private(set) var index: Int
    private(set) var page = 0
    /// How many pages the current song has, set by the view once it has fitted the chart.
    var pageCount = 1 { didSet { page = min(page, max(pageCount - 1, 0)) } }
    /// Tempos a drummer adjusted on stage; they last for the session and never change the team tempo.
    var tempos: [String: Int] = [:]
    private(set) var active = false
    /// When the tap, swipe or key that moved to the current song happened.
    private(set) var movedAt = Date()
    /// When this person tapped Start stage mode. The cover's view is built before it shows, so the view cannot carry the time itself.
    static var requestedAt: Date?

    init(count: Int, start: Int = 0) {
        self.count = max(count, 0)
        index = min(max(start, 0), max(count - 1, 0))
    }

    var hasNext: Bool { index + 1 < count }
    var hasPrevious: Bool { index > 0 }
    var isLastPage: Bool { page >= pageCount - 1 }

    /// Next page, or the next song from its first page; stays on the last page of the last song.
    func advance() {
        if !isLastPage { page += 1 } else if hasNext { index += 1; page = 0; movedAt = Date() }
    }

    /// Previous page, or the previous song from its first page; stays on the first page of the first song.
    func back() {
        if page > 0 { page -= 1 } else if hasPrevious { index -= 1; page = 0; movedAt = Date() }
    }

    func go(to i: Int) {
        guard (0..<count).contains(i), i != index else { return }
        index = i; page = 0; movedAt = Date()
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
        switch move { case .next: advance(); case .previous: back() }
        return true
    }

    /// The screen stays awake while stage mode is open and sleeps as usual after it closes.
    func activate() {
        active = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func deactivate() {
        active = false
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
