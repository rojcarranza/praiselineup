import Foundation

/// What fitting a chart to a recording's timed lyrics came to (`ChordFit.outcome`): the timing, or why the chart was left as it is.
public enum ChordFitOutcome: Codable, Equatable, Sendable {
    case timed(Timing)
    case notTimed(Reason)

    /// What a timing sets in a chart: the beats of the lines the recording's words reach, and the play order it sings them in.
    public struct Timing: Codable, Equatable, Sendable {
        public var lines: [ChordTiming.Line]
        /// Whether the play order is written over the chart's: the recording's order, or none when the chart's saved order no longer fits.
        var setsOrder: Bool
        public var order: [String]?
        /// The beats a minute the recording's beats were counted at (`ChordTiming.Plan.tempo`), which the recording's clock counts at too.
        public var tempo: Double
        public var chords: Int
        var timedChords: Int

        /// `chordPro` with this timing's beats and order written in, as a hand timing would write them. The text is only read to
        /// build the chart's timeline and the recording's clock; it is never saved.
        public func apply(to chordPro: String) -> String {
            var text = chordPro
            for line in lines { text = ChordPro.settingBeats(in: text, section: line.section, line: line.line, to: line.beats) }
            return setsOrder ? ChordPro.settingOrder(in: text, to: order) : text
        }
    }

    /// Why a chart was left as it is.
    public enum Reason: Codable, Equatable, Sendable {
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
}
