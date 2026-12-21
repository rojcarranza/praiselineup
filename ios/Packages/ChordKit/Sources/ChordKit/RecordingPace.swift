import Foundation

/// Which tempo a chart is timed at once the recording's tempo is known (PLS-767 part 2). The chart's tempo only picks half, whole or double time of the
/// recording's: the beat the band plays is the recording's, and a chart written at 72 for a song played at 144 counts the same bars.
public enum RecordingPace: Sendable {
    /// A chart further than this from the nearest of the recording's half, whole or double tempo cannot be told apart from another way of counting the
    /// song, so it is not timed (a fraction of that nearest tempo).
    static let farFraction = 0.25

    public enum Choice: Equatable, Sendable {
        /// Time the chart at this whole number of beats a minute.
        case use(Int)
        /// The chart says `chart` and the recording `recording`, more than a quarter from its nearest half, whole or double: the chart is not timed.
        case far(chart: Int, recording: Int)
    }

    /// The whole beats a minute the fit takes: the fitter is touchy at the edge (107.977 gives a line 8 beats, 108 gives it 10).
    static func fitBPM(_ tempo: Double) -> Int { Int(tempo.rounded()) }

    /// `recording` is the tempo the recording's lookup gave, nil when it gave none: the chart is then timed at its own tempo, as before. A chart with no
    /// tempo (0) is timed at the recording's tempo as given.
    public static func choose(chart: Int, recording: Double?) -> Choice {
        guard let recording, recording.isFinite, recording > 0 else { return .use(chart) }
        let whole = fitBPM(recording)
        guard chart > 0 else { return .use(whole) }
        // Half and double are rounded from the recording's own tempo, not from the rounded whole one.
        let nearest =
            [0.5, 1, 2].map { fitBPM(recording * $0) }.filter { $0 > 0 }.min {
                abs(log(Double(chart) / Double($0))) < abs(log(Double(chart) / Double($1)))
            } ?? whole
        return abs(Double(chart - nearest)) <= farFraction * Double(nearest) ? .use(nearest) : .far(chart: chart, recording: whole)
    }
}
