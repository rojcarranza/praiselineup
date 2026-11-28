import Foundation

/// One go at timing a song's chords from its recording, behind Edit chart's Time from the recording button: asking LRCLIB for the
/// recording's timed lyrics, then fitting the chart to them. `handle(_:)` is the only place the state moves.
struct ChordTimingRun: Equatable {
    enum Problem: Equatable {
        /// LRCLIB could not be reached.
        case unreachable
        /// LRCLIB has no timed lyrics for this recording.
        case noTimedLyrics
        /// The recording's words match too few of the chart's, or its lines do not fall on bars at the chart's tempo (the song's tempo is off, or it has none).
        case noMatch
        /// Every chord of the chart already has beats, so there is nothing to time.
        case alreadyTimed
        /// The chart's tempo is more than a quarter from the recording's (half, whole or double time), so the chart is not timed and its
        /// light stays off; both are shown to a person who may change the chart.
        case farTempo(chart: Int, recording: Int)
    }

    enum State: Equatable {
        case idle
        case fetching
        /// The chart's beats were set from the recording: this many of its chords got their start from it, this many sections it plays again were
        /// added, and whether its play order was written (a repeat, or a section sung before the place the chart writes it).
        case timed(chords: Int, of: Int, repeats: Int, ordered: Bool)
        case problem(Problem)
    }

    enum Event: Equatable {
        case start
        /// The lyrics of the start with this number came in; the run says whether they are still wanted.
        case answered(start: Int)
        /// The fit of the start with this number.
        case timed(start: Int, chords: Int, of: Int, repeats: Int, ordered: Bool)
        case failed(start: Int, Problem)
        /// The chart is left, or the person closes the message.
        case dismiss
    }

    /// What the caller does for a move.
    enum Effect: Equatable {
        /// Fetch the lyrics and answer with this start's number.
        case fetch(start: Int)
        /// Fit the chart to the lyrics that came in, then answer with `timed` or `failed`.
        case fit
    }

    /// The feature switch (`AppStatusModel.isEnabled`): off until the owner turns it on, for their own group first.
    static let switchKey = "chord-timing"

    private(set) var state: State = .idle
    /// Counts the starts, so an answer that arrives after the run was dismissed or started again is late and changes nothing.
    private(set) var starts = 0

    var isFetching: Bool { state == .fetching }

    @discardableResult
    mutating func handle(_ event: Event) -> Effect? {
        switch event {
        case .start:
            guard state != .fetching else { return nil }
            starts += 1
            state = .fetching
            return .fetch(start: starts)
        case .answered(let start):
            guard state == .fetching, start == starts else { return nil }
            return .fit
        case .timed(let start, let chords, let of, let repeats, let ordered):
            guard state == .fetching, start == starts else { return nil }
            state = .timed(chords: chords, of: of, repeats: repeats, ordered: ordered)
        case .failed(let start, let problem):
            guard state == .fetching, start == starts else { return nil }
            state = .problem(problem)
        case .dismiss:
            // A start still waiting for its answer is late from now on.
            if state == .fetching { starts += 1 }
            state = .idle
        }
        return nil
    }

    /// The line beside the button for the state, nil while there is nothing to say.
    var message: String? {
        switch state {
        case .idle, .fetching: nil
        case .timed(let chords, let of, 0, false): String(localized: "Timed \(chords) of \(of) chords from the recording. Check them, then Save.")
        case .timed(let chords, let of, 0, true): String(localized: "Timed \(chords) of \(of) chords from the recording and added its play order. Check them, then Save.")
        case .timed(let chords, let of, let repeats, _): String(localized: "Timed \(chords) of \(of) chords from the recording and added its play order (repeats: \(repeats)). Check them, then Save.")
        case .problem(.unreachable): String(localized: "Could not reach the timed lyrics. Try again when you are online.")
        case .problem(.noTimedLyrics): String(localized: "No timed lyrics were found for this recording.")
        case .problem(.alreadyTimed): String(localized: "Every chord in this chart already has beats, so there is nothing to time.")
        case .problem(.farTempo(let chart, let recording)): ChordTimingRun.farTempoMessage(chart: chart, recording: recording)
        case .problem(.noMatch): String(localized: "The recording's words or tempo do not match this chart well enough to time it. Check the song's tempo.")
        }
    }

    /// What a person who may change the chart reads when its tempo is far from the recording's: both tempos (the recording's as the service gives it), so they can see which is wrong.
    static func farTempoMessage(chart: Int, recording: Int) -> String {
        String(localized: "This chart says \(chart) BPM, but the recording plays at about \(recording) BPM, so the chord light stays off. Check the song's tempo.")
    }
}
