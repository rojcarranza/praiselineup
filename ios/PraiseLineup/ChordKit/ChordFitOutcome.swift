import Foundation

/// What fitting a chart to a recording's timed lyrics came to (`ChordFit.outcome`): the timing, or why the chart was left as it is.
enum ChordFitOutcome: Codable, Equatable {
    case timed(Timing)
    case notTimed(Reason)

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
}
