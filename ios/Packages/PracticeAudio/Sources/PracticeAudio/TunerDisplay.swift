import Foundation

/// What the Tuner page draws of the last reading apart from the needle: the whole-cent number and the pitch trail (tech spec 8, PLS-844 piece 2).
/// The windows arrive about 23 times a second, which is too fast to read a number, so the number changes at most `changesPerSecond` times a
/// second and never between two values in between. The trail keeps the last `trailSeconds` of measured readings, so a firm pluck is seen
/// settling; a string that goes quiet leaves both as they were (the page dims them as the last reading).
public struct TunerDisplay: Equatable, Sendable {
    static let changesPerSecond = 6.0
    public static let trailSeconds: TimeInterval = 4

    public struct Sample: Equatable, Sendable {
        public var at: TimeInterval
        public var cents: Double

        public init(at: TimeInterval, cents: Double) {
            self.at = at
            self.cents = cents
        }
    }

    /// The number shown, in whole cents (negative is flat); nil until a first note settles.
    public private(set) var cents: Int?
    public private(set) var trail: [Sample] = []
    private var changedAt = -TimeInterval.infinity
    private var pending: Int?

    /// Takes a measured reading at `at` (seconds on the windows' own clock): it joins the trail and becomes the number to show.
    mutating func measure(cents value: Double, at: TimeInterval) {
        trail.append(Sample(at: at, cents: value))
        trail.removeAll { at - $0.at > Self.trailSeconds }
        pending = Int(value.rounded())
        advance(at: at)
    }

    /// Shows the newest measured number once a sixth of a second has passed since the last change. Every window calls it, measured or not, so
    /// a value that had to wait is shown even when the string goes quiet or reads only a harmonic right after it: the held number is
    /// always the last measurement.
    public mutating func advance(at: TimeInterval) {
        guard let next = pending else { return }
        if next == cents {
            pending = nil
            return
        }
        if cents == nil || at - changedAt >= 1 / Self.changesPerSecond || at < changedAt {
            cents = next
            changedAt = at
            pending = nil
        }
    }

    /// A different string, a tapped string or leaving the page starts the number and the trail again. A window that is not a measurement
    /// (kept from an earlier window, or silence) is never given to `measure`, so the trail stays as it was.
    public mutating func reset() { self = TunerDisplay() }

    /// "+12", "-8" or "0": the sign is part of the number so it reads without the word beside it.
    public static func text(_ cents: Int) -> String {
        cents == 0 ? "0" : (cents < 0 ? "-" : "+") + "\(abs(cents))"
    }
}
