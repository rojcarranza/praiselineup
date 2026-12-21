import Foundation

/// Where the chord light stands against the click once someone has tapped a section's name to catch it up (PLS-706 part 4): the band went
/// somewhere the chart's order did not predict, so the light jumps to that section at the next bar and keeps counting from there.
/// The click and the band keep their own place; only the light moves.
public struct ChordCatchUp: Equatable, Sendable {
    /// From the click's beat `from` on, the light reads `shift` beats further along the chart. In order of `from`; the last whose `from` has
    /// come applies, so a tap made while an earlier jump waits for its bar replaces it.
    private var jumps: [(from: Int, shift: Int)] = []
    private var lastClickBeat: Int?

    public init() {}

    /// Seen once for each click beat the light reads: when the click's beat goes back (the band switched on after the song's end restarts it from the top),
    /// the jumps no longer match the click and are dropped.
    public mutating func observe(clickBeat: Int) {
        if let last = lastClickBeat, clickBeat < last { jumps = [] }
        lastClickBeat = clickBeat
    }

    /// The chart's beat the light reads when the click is on `clickBeat`.
    public func beat(atClickBeat clickBeat: Int) -> Int {
        clickBeat + (jumps.last { $0.from <= clickBeat }?.shift ?? 0)
    }

    /// A tap on `section`'s name while the click is on `clickBeat`: the light goes to the section's first beat when the current bar ends.
    /// Returns false, changing nothing, for a section the timeline has no beats for.
    @discardableResult
    public mutating func tap(section: Int, atClickBeat clickBeat: Int, in timeline: ChordTimeline, beatsPerBar: Int) -> Bool {
        guard let target = timeline.sectionStarts[section] else { return false }
        let bar = max(beatsPerBar, 1)
        let from = (clickBeat / bar + 1) * bar
        jumps.removeAll { $0.from > clickBeat }
        jumps.append((from, target - from))
        return true
    }

    public static func == (a: ChordCatchUp, b: ChordCatchUp) -> Bool {
        a.lastClickBeat == b.lastClickBeat && a.jumps.count == b.jumps.count && zip(a.jumps, b.jumps).allSatisfy { $0 == $1 }
    }
}
