import Foundation
import CoreGraphics

/// Whether the song chart moves by itself while the click plays (PLS-400), or while the chord light follows Listen's recording, which the song page
/// sends as the click (PLS-706 part 5): one value takes every event that decides it and answers what the chart does.
///
/// A song with chord beats follows the chord sounding (`byChord`); a song without follows the tempo (`byTime`). The Auto-scroll pill switches both on
/// and off. A finger on the chart, a stroke being drawn, a tap and a page swipe each hold the follow, so the chart never moves under a hand.
struct ChartFollow: Equatable {
    enum Mode: Equatable {
        /// The click is not playing.
        case still
        /// The click counts in: nothing is lit yet and nothing moves.
        case countingIn
        /// The chart follows the chord sounding.
        case byChord
        /// The chart scrolls or turns pages by the song's tempo.
        case byTime
        /// A hand has the chart: a drag, a drawing, a tap or a swipe.
        case held
        /// The Auto-scroll pill is off.
        case off
    }

    /// What holds the follow until the person lets it go.
    enum Pause: Equatable {
        /// A tap on the chart: the pill shows off, and pressing it follows again.
        case tap
        /// A swipe to another page of a song that follows its chords: the follow comes back when the chord reaches the page shown.
        case swipe
    }

    /// How the song moves in time: the speed of a line, and the page being shown.
    struct Pace: Equatable {
        var paged: Bool
        var secondsPerLine: Double
        var lineHeight: CGFloat
        /// The lines on the page shown, and whether another page follows it.
        var pageLines: Int
        var hasNextPage: Bool
    }

    enum Event: Equatable {
        /// The click this page owns starts or stops.
        case click(Bool)
        /// What the song is: whether it has chord beats, and whether this person plays drums (who has no pill and follows the chords).
        case song(hasTimeline: Bool, drums: Bool)
        /// The Auto-scroll pill is switched.
        case pill(Bool)
        /// A drag on the chart starts or ends.
        case touching(Bool)
        case tapped
        /// The person swiped to another page.
        case swiped
        case drawing(Bool)
        /// Pressing the pill while a tap holds the follow.
        case resume
        /// The click's clock, about 30 times a second.
        case tick(Date, countIn: Bool, pace: Pace)
        /// The chord sounding changed. `onShownPage` is whether its line is on the page shown.
        case chord(InkAnchor?, onShownPage: Bool)
        /// Another song is on the page.
        case reset
    }

    enum Move: Equatable {
        case none
        /// Scroll the chart down by this much.
        case scroll(by: CGFloat)
        /// Turn to the next page.
        case nextPage
        /// Bring this chord's line into view.
        case show(InkAnchor)
    }

    /// A gap between ticks longer than this is time the clock did not run (the pill was off), not time the chart should catch up.
    static let longestTick: TimeInterval = 0.5

    private var clicking = false
    private var counting = false
    private var pill = true
    private var hasTimeline = false
    private var drums = false
    private var touching = false
    private var drawing = false
    private(set) var pause: Pause?
    private var lastTick: Date?
    private var pageElapsed: TimeInterval = 0

    /// Whether the chart follows the chord sounding or the tempo, and so whether the pill has an effect. The drummer has no pill and follows the chords.
    private var following: Bool { pill || (drums && hasTimeline) }

    var mode: Mode {
        guard clicking else { return .still }
        guard following, !(drums && !hasTimeline) else { return .off }
        if touching || drawing || pause != nil { return .held }
        if counting { return .countingIn }
        return hasTimeline ? .byChord : .byTime
    }

    /// Whether the pill shows on: the person's choice, unless a tap holds the follow.
    func pillShows(_ on: Bool) -> Bool { on && pause != .tap }

    /// Whether the person has paused the follow with a tap.
    var tapped: Bool { pause == .tap }

    @discardableResult
    mutating func send(_ event: Event) -> Move {
        switch event {
        case .click(let on):
            clicking = on
            clearClock()
            counting = false
            pause = nil
        case let .song(timeline, isDrums):
            hasTimeline = timeline
            drums = isDrums
        case .pill(let on):
            pill = on
            clearClock()
            pause = nil
        case .touching(let on):
            touching = on
            if !on { lastTick = nil }
        case .tapped:
            if clicking, pause == nil, pill, !drums { pause = .tap }
        case .swiped:
            if hasTimeline { if clicking, following, pause == nil { pause = .swipe } } else { pageElapsed = 0 }
        case .drawing(let on):
            drawing = on
            if !on { lastTick = nil }
        case .resume:
            pause = nil
            lastTick = nil
        case let .tick(date, countIn, pace):
            return tick(date, countIn: countIn, pace: pace)
        case let .chord(anchor, onShownPage):
            if pause == .swipe, onShownPage { pause = nil }
            if anchor != nil { counting = false }
            if let anchor, mode == .byChord { return .show(anchor) }
        case .reset:
            clearClock()
            pause = nil
        }
        return .none
    }

    private mutating func clearClock() { lastTick = nil; pageElapsed = 0 }

    private mutating func tick(_ date: Date, countIn: Bool, pace: Pace) -> Move {
        defer { lastTick = date }
        counting = countIn
        guard mode == .byTime, let last = lastTick else { return .none }
        let gap = date.timeIntervalSince(last)
        let dt = gap > Self.longestTick ? 0 : max(gap, 0)
        guard pace.secondsPerLine > 0 else { return .none }
        if pace.paged {
            pageElapsed += dt
            if pageElapsed >= pace.secondsPerLine * Double(max(pace.pageLines, 1)), pace.hasNextPage {
                pageElapsed = 0
                return .nextPage
            }
            return .none
        }
        return dt > 0 ? .scroll(by: pace.lineHeight / pace.secondsPerLine * dt) : .none
    }
}
