import Foundation

/// Where one click falls: its running index, its place in the bar and whether it belongs to the count-in.
public struct BeatPosition: Equatable, Sendable {
    public var index: Int
    /// 0-based beat within the bar.
    public var beatInBar: Int
    public var isCountIn: Bool
    /// The first beat of every bar is accented.
    public var isAccent: Bool { beatInBar == 0 }
}

/// The click's timeline in samples: the count-in beats first, then song beats for ever.
/// Every beat time is computed from its index, never by adding intervals, so nothing drifts.
public struct ClickSchedule: Equatable, Sendable {
    public var bpm: Double
    public var beatsPerBar: Int
    public var countInBars: Int
    public var sampleRate: Double
    /// The sample time of beat 0 on the player's timeline.
    var startSampleTime: Int64

    var samplesPerBeat: Double { 60 / bpm * sampleRate }
    var countInBeats: Int { countInBars * beatsPerBar }

    /// This schedule with beat 0 moved later when it falls before `sampleTime`; never earlier.
    public func starting(noEarlierThan sampleTime: Int64) -> ClickSchedule {
        var moved = self
        moved.startSampleTime = max(startSampleTime, sampleTime)
        return moved
    }

    /// Beat 0 is the first count-in beat when there is a count-in, else the first song beat.
    func sampleTime(ofBeat index: Int) -> Int64 {
        startSampleTime + Int64((Double(index) * samplesPerBeat).rounded())
    }

    /// The beat sounding at `sampleTime`, or nil before beat 0.
    public func beat(atSampleTime sampleTime: Int64) -> BeatPosition? {
        guard sampleTime >= startSampleTime else { return nil }
        var index = Int(Double(sampleTime - startSampleTime) / samplesPerBeat)
        // Rounding the beat times can put the estimate one beat out either way.
        if self.sampleTime(ofBeat: index + 1) <= sampleTime { index += 1 } else if self.sampleTime(ofBeat: index) > sampleTime { index -= 1 }
        return beat(index: max(index, 0))
    }

    /// The position of beat `index` in the count-in or the song.
    public func beat(index: Int) -> BeatPosition {
        if index < countInBeats {
            return BeatPosition(index: index, beatInBar: index % beatsPerBar, isCountIn: true)
        }
        return BeatPosition(index: index, beatInBar: (index - countInBeats) % beatsPerBar, isCountIn: false)
    }
}
