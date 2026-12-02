import Foundation

/// Which songs this phone times from their recordings, and what it found (PLS-767 part 3). A song shown, or on the next lineup, is wanted; the
/// machine runs one at a time, a shown song before one that is only coming, and keeps what each came to. `handle(_:)` is the only place the
/// state moves; `ChordTimer` runs the work it asks for and keeps the answers on the phone. Nothing here reaches the team's chart.
struct ChordTimingMachine: Equatable {
    /// The feature switch (`AppStatusModel.isEnabled`): off until the owner turns it on, for their own group first.
    static let switchKey = "chord-timing"
    /// Bumped when the way a chart is fitted changes, so every phone times its songs again with the better method.
    static let method = 1

    /// What one timing is for: a chart, as the song holds it, and the recording picked for it. Another chart text, tempo, recording or method is another key.
    struct Key: Hashable, Codable {
        var songID: String
        /// A short hash of the chart's text, its beats a bar and its tempo.
        var chart: String
        /// The recording's identity, as its pick holds it (a Spotify uri or an Apple Music id).
        var recording: String
        var method = ChordTimingMachine.method
    }

    /// What a timing sets in a chart: the beats of the lines the recording's words reach, and the play order it sings them in.
    struct Timing: Codable, Equatable {
        var lines: [ChordTiming.Line]
        /// Whether the play order is written over the chart's: the recording's order, or none when the chart's saved order no longer fits.
        var setsOrder: Bool
        var order: [String]?
        /// The beats a minute the recording's beats were counted at (`ChordTiming.Plan.tempo`), which the recording's clock counts at too.
        var tempo: Double
        var chords: Int
        var timedChords: Int

        /// `chordPro` with this timing's beats and order written in, as a hand timing would write them. The text is only read to
        /// build the chart's timeline and the recording's clock; it is never saved.
        func apply(to chordPro: String) -> String {
            var text = chordPro
            for line in lines { text = ChordPro.settingBeats(in: text, section: line.section, line: line.line, to: line.beats) }
            return setsOrder ? ChordPro.settingOrder(in: text, to: order) : text
        }
    }

    /// Why a chart was left as it is.
    enum Reason: Codable, Equatable {
        /// The lyrics site has no timed lyrics for this recording.
        case noTimedLyrics
        /// The recording's words match too few of the chart's, or its lines do not fall on bars at the tempo.
        case noMatch
        /// Every chord of the chart already has beats.
        case alreadyTimed
        /// The chart's tempo is more than a quarter from the recording's (half, whole or double time): the chart is not timed and its light stays
        /// off; people who may change the chart read both tempos.
        case farTempo(chart: Int, recording: Int)
    }

    enum Outcome: Codable, Equatable {
        case timed(Timing)
        case notTimed(Reason)
    }

    enum Priority: Int, Comparable, Codable {
        /// The next lineup's songs, timed in the background.
        case ahead
        /// A song on the screen.
        case shown

        static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    }

    enum Phase: Equatable {
        /// Wanted, not started; `seq` is its place among those waiting.
        case waiting(Priority, seq: Int)
        case running
        /// What the run came to. `askAgain` is when a chart that was not timed, or was timed without the tempo, is asked again on its next want,
        /// so an app kept open asks again as a relaunch does; nil for a timing reached with the tempo, which is kept for good.
        case settled(Outcome, askAgain: Date?)
        /// The services could not be reached: nothing was kept, and a song shown or on the next lineup asks again.
        case unreachable
    }

    enum Event: Equatable {
        /// A song is shown (`.shown`), or is on the next lineup (`.ahead`); `at` is the time a settled answer's `askAgain` is read against.
        case want(Key, Priority, at: Date)
        /// What this phone kept earlier is read for a key that was wanted.
        case loaded(Key, Outcome, askAgain: Date?)
        case finished(Key, Outcome, askAgain: Date?)
        /// The run could not reach the services.
        case failed(Key)
        /// This device is erased (Start over, or a sign-out or delete that erases): every key and answer goes, as on a new install. A run under
        /// way cannot be called back: it keeps the one place to run until it answers, and its answer counts only if its song was wanted again since.
        case forgotten
    }

    enum Effect: Equatable {
        /// Fetch the lyrics and the tempo, fit the chart and answer `finished`, keeping the answer on the phone when it settles the key; or answer
        /// `failed` when the lyrics could not be reached, which keeps nothing.
        case run(Key)
    }

    struct State: Equatable {
        var phases: [Key: Phase] = [:]
        /// The newest key wanted for each song: the one its chart reads.
        var latest: [String: Key] = [:]
        var arrivals = 0
        /// The run that was under way when this device was erased.
        var runBeforeErase: Key?
    }

    private(set) var state = State()

    func phase(of key: Key) -> Phase? { state.phases[key] }

    /// What the newest key wanted for the song came to; nil while it waits or runs, or when it ended unreachable.
    func outcome(forSong id: String, chart: String) -> Outcome? {
        guard let key = state.latest[id], key.chart == chart, case .settled(let outcome, _)? = state.phases[key] else { return nil }
        return outcome
    }

    @discardableResult
    mutating func handle(_ event: Event) -> Effect? {
        switch event {
        case .want(let key, let priority, let at):
            state.latest[key.songID] = key
            switch state.phases[key] {
            case nil:
                enqueue(key, priority)
            case .waiting(let old, let seq)?:
                if priority > old { state.phases[key] = .waiting(priority, seq: seq) }
            case .unreachable?:
                enqueue(key, priority)
            case .settled(_, let askAgain?)? where at >= askAgain:
                enqueue(key, priority)
            case .running?, .settled?:
                break
            }
        case .loaded(let key, let outcome, let askAgain):
            state.latest[key.songID] = key
            switch state.phases[key] {
            case nil, .waiting?, .unreachable?: state.phases[key] = .settled(outcome, askAgain: askAgain)
            case .running?, .settled?: break
            }
        case .finished(let key, let outcome, let askAgain):
            guard state.phases[key] == .running else { return nil }
            state.phases[key] = answered(key) ? .settled(outcome, askAgain: askAgain) : nil
        case .failed(let key):
            guard state.phases[key] == .running else { return nil }
            state.phases[key] = answered(key) ? .unreachable : nil
        case .forgotten:
            let running = state.phases.first { $0.value == .running }?.key
            state = State()
            if let running {
                state.phases[running] = .running
                state.runBeforeErase = running
            }
        }
        return startNext()
    }

    /// Whether a run's answer counts: always, except for the run under way when this device was erased, whose song must have been wanted since.
    private mutating func answered(_ key: Key) -> Bool {
        guard state.runBeforeErase == key else { return true }
        state.runBeforeErase = nil
        return state.latest[key.songID] == key
    }

    private mutating func enqueue(_ key: Key, _ priority: Priority) {
        state.arrivals += 1
        state.phases[key] = .waiting(priority, seq: state.arrivals)
    }

    /// One at a time, so a lineup of songs does not ask the services for all of them at once; the shown song, then the earliest wanted.
    private mutating func startNext() -> Effect? {
        guard !state.phases.values.contains(.running) else { return nil }
        let next = state.phases.compactMap { key, phase -> (Key, Priority, Int)? in
            if case .waiting(let priority, let seq) = phase { return (key, priority, seq) } else { return nil }
        }.min { a, b in a.1 != b.1 ? a.1 > b.1 : a.2 < b.2 }
        guard let (key, _, _) = next else { return nil }
        state.phases[key] = .running
        return .run(key)
    }

    /// What a person who may change the chart reads when its tempo is far from the recording's: both tempos (the recording's as the service gives it), so they can see which is wrong.
    static func farTempoMessage(chart: Int, recording: Int) -> String {
        String(localized: "This chart says \(chart) BPM, but the recording plays at about \(recording) BPM, so the chord light stays off. Check the song's tempo.")
    }
}
