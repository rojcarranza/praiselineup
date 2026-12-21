import Foundation

/// Fits a chart to a recording's timed lyrics at the recording's pace (PLS-706, PLS-767): what a phone works out for a song by itself. The result
/// is kept beside the chart and never written into it.
public enum ChordFit: Sendable {
    /// `recordingTempo` is the recording's, when its lookup found one: the chart is timed at that pace, or not at all when its own tempo is too far from it.
    public static func outcome(chordPro: String, beatsPerBar: Int, chartTempo: Int, lyrics: TimedLyrics, recordingTempo: Double?) -> ChordFitOutcome {
        let chart = ChordPro.parse(chordPro)
        let sections = chart.sections
        let tempo: Double
        switch RecordingPace.choose(chart: chartTempo, recording: recordingTempo) {
        case .use(let bpm): tempo = Double(bpm)
        case .far(let chart, let recording): return .notTimed(.farTempo(chart: chart, recording: recording))
        }
        guard let plan = ChordTiming.plan(sections: sections, beatsPerBar: beatsPerBar, tempo: tempo, lyrics: lyrics, order: chart.order) else {
            // No plan because the words do not match, the lines miss the bar grid at the song's tempo, or the matched chords have beats already: planning again with no beats separates the last from the first two.
            var bare = sections
            for s in bare.indices { for l in bare[s].lines.indices { bare[s].lines[l].beats = nil } }
            let timeable = ChordTiming.plan(sections: bare, beatsPerBar: beatsPerBar, tempo: tempo, lyrics: lyrics) != nil
            return .notTimed(timeable ? .alreadyTimed : .noMatch)
        }
        // An order the chart no longer fits was planned as none: the recording's order takes its place, and when the recording sings the chart as
        // written the line goes, so the chart is left as one that never had it.
        let stale = chart.order != nil && sections.fitting(chart.order) == nil
        return .timed(
            .init(lines: plan.lines, setsOrder: plan.order != nil || stale, order: plan.order, tempo: plan.tempo, chords: plan.chords, timedChords: plan.timed))
    }
}
