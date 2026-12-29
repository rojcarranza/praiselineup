import Foundation

/// What one window of the microphone told the tuner: the detector's pitch (nil when it found none), how loud the window was, how
/// loud its newest samples were (a pluck shows there first), the room's learned floor, and when the window ended in seconds.
public struct Heard: Equatable, Sendable {
    var frequency: Double?
    public var level: Float
    public var fresh: Float
    var floor: Float
    public var at: TimeInterval
    /// The strum check's reading of a strum that has just rung long enough, one entry per string of the tuning; nil in every other window.
    public var strum: [StringStrum]?

    public var isSounding: Bool { level > floor }
    /// 6 dB over the floor, so 14 dB over the room: a pitch read in less than that is as likely noise as the string, and is not taken.
    public var isClear: Bool { level > floor * Self.clearRatio }
    static let clearRatio: Float = 2
}

/// The string the person is playing, as the note follower understands it.
public struct FollowedNote: Equatable, Sendable {
    /// The note's fundamental in hertz, steadied: the middle of its last few readings.
    var frequency: Double
    /// No string sounds now; this is the last note's last reading, kept until the next pluck.
    public var isHeld: Bool
    /// What this window says about the number.
    var evidence: Evidence

    public enum Evidence: Equatable, Sendable {
        /// The window read the note's own pitch: the number is a measurement of now.
        case measured
        /// The note rings clearly, but the window read its harmonic, another pitch or none: the number is kept from an earlier window.
        case kept
        /// No reading could be taken: the window is under the clear line, or a pluck has not settled yet.
        case gap
    }
}

/// Follows one plucked string through its ring (tech spec 8). YIN reads a damped low string as its 3rd harmonic, a flat A as D at 1.5 times its
/// pitch, and a firm pluck sharp at its start, so a reading is never taken at face value:
/// - a pluck (the newest samples jumping in loudness) starts a note, and the note's string is settled only when three readings agree, the first
///   40 ms of the pluck not counted;
/// - a later reading within 30 cents of the note's current pitch (the middle of its last five readings) moves the note with it, so a peg turned
///   while the string rings is followed all the way;
/// - a later reading at 2, 3, 4 or 1.5 times that pitch is the same string and keeps it, without moving its number, unless the ring has grown
///   louder again: a string only dies away once it is known, swelling at most about 3 dB as it beats, so a clear window 3.5 dB over the quietest
///   one since the note settled or the last such arrival ended is another string coming in (the high E is 3 times the A and 4 times the low E).
///   For 40 clear windows from that window (about 0.45 s) a harmonic reading counts as a new pitch; then harmonics fold back to the note again
///   and the quietest level starts again from where the ring got to;
/// - a string that took over that way rings over the one it took over from, and the detector soon reads the two strings' common period, which is
///   1/2, 1/3 or 1/4 of the new note: for half a second after the takeover such a reading keeps the new note too, unless another string comes
///   in (the window grows louder again) or a pluck starts a new note. After that the old string, if it alone rings on, takes over again after
///   four steady readings;
/// - another string takes over only at the next pluck or when four readings in a row steadily name a new pitch;
/// - a string dying away into the room (readings in less than 14 dB over it) and silence keep the last reading (`isHeld`), so the number neither
///   vanishes nor wanders as the string dies away.
///
/// `handle(_:)` is the one function every move goes through, and `state` can be written nowhere else; a new tuning or string is a new follower.
public struct NoteFollower: Sendable {
    public enum State: Equatable, Sendable {
        /// Nothing heard yet.
        case idle
        /// A note began (or the first sound arrived mid-note) and its readings do not yet agree. `kept` is the earlier note's reading, still shown.
        case settling(since: TimeInterval, readings: [Double], kept: Double?)
        /// The string is known. `recent` are its own fundamental readings (the last five, whose middle is the note's pitch and is shown); `stray`
        /// are readings that match neither that pitch nor a harmonic of it.
        /// `peak` is the loudest clear window since the note began and `trough` the quietest since the note settled or the last
        /// arrival ended; `arriving` counts down the clear windows left of an arrival (a window over `arrivalRatio` times the trough), while another
        /// string may be coming in over the note. `sharedUntil` is
        /// half a second after the note took over by coming in over a ringing string: until then their common period is still the note's.
        case following(recent: [Double], stray: [Double], peak: Float, trough: Float, arriving: Int, sharedUntil: TimeInterval)
    }

    /// Seconds after a pluck before its readings count: the first part of a pluck is sharp and unsteady.
    static let attack: TimeInterval = 0.04
    /// Readings that agree within this many cents are one pitch.
    static let agreeCents = 30.0
    /// A new pitch with no pluck takes over only while the window is louder than this share of the note's peak (about -12 dB).
    static let takeoverLevel: Float = 0.25
    /// The newest samples must be this many times louder than the window before to count as a pluck.
    static let pluckRatio: Float = 2.5
    /// A clear window this many times louder than the quietest since the note settled or the last arrival ended (3.5 dB, more than a string's own beating swells) has another
    /// string coming in over the note.
    static let arrivalRatio: Float = 1.5
    /// Clear windows from the first such window in which a harmonic of the note still counts as a new pitch (about 0.45 s): a string coming in over
    /// a ringing one takes this long to be read at its own pitch, and a longer arrival reads a string plucked again as another string.
    static let arrivalWindows = 40
    /// Seconds after a string came in over another in which their common period keeps the new string.
    static let sharedSeconds: TimeInterval = 0.5

    public private(set) var state = State.idle
    /// Open-string pitches the note may be one of; one string while the person has locked the tuner to it.
    public let strings: [Double]
    /// Nil before the first window.
    private var lastFresh: Float?
    /// How many notes that a pluck began are settled. A string that already sounds when the follower starts is no pluck, though its first window
    /// looks like one.
    public private(set) var plucks = 0
    private var isPlucked = false

    init(strings: [Double]) { self.strings = strings }

    /// Moves to the next state for one window and returns what to show: nil until a first note settles.
    public mutating func handle(_ heard: Heard) -> FollowedNote? {
        let plucked = heard.isSounding && heard.fresh > max((lastFresh ?? 0) * Self.pluckRatio, heard.floor)
        if plucked {
            state = .settling(since: heard.at, readings: [], kept: shown)
            isPlucked = lastFresh != nil
        }
        lastFresh = heard.fresh
        let reading = heard.isClear ? heard.frequency : nil
        if let reading {
            state = after(reading, level: heard.level, at: heard.at)
        } else if heard.isClear, case .following(let recent, let stray, let peak, let trough, let arriving, let sharedUntil) = state {
            let ring = Self.ring(peak: peak, trough: trough, arriving: arriving, level: heard.level)
            state = .following(
                recent: recent, stray: stray, peak: ring.peak, trough: ring.trough, arriving: ring.arriving,
                sharedUntil: ring.arriving == 0 ? sharedUntil : -.infinity)
        }
        if isPlucked, case .following = state {
            isPlucked = false
            plucks += 1
        }
        guard let shown else { return nil }
        let evidence: FollowedNote.Evidence
        if case .following = state, heard.isClear {
            evidence = reading.map { Self.cents($0, shown) < Self.agreeCents } == true ? .measured : .kept
        } else {
            evidence = .gap
        }
        return FollowedNote(frequency: shown, isHeld: !heard.isSounding, evidence: evidence)
    }

    private var shown: Double? {
        switch state {
        case .idle: nil
        case .settling(_, _, let kept): kept
        case .following(let recent, _, _, _, _, _): Self.median(recent)
        }
    }

    /// The note's ring after one more clear window at `level`. A window louder than `arrivalRatio` times the quietest since the note settled or the last arrival ended starts
    /// the arrival, which then runs its `arrivalWindows` and no longer: when it ends the trough starts again from the level reached, so the swells of
    /// a string's own beating, or of the same string plucked again, are never measured from the quiet before them and cannot start another arrival.
    private static func ring(peak: Float, trough: Float, arriving: Int, level: Float) -> (peak: Float, trough: Float, arriving: Int) {
        if arriving > 0 {
            return (max(peak, level), arriving == 1 ? level : min(trough, level), arriving - 1)
        }
        return (max(peak, level), min(trough, level), level > trough * arrivalRatio ? arrivalWindows : 0)
    }

    /// The state after a sounding window that found `frequency`. Sound heard before any pluck (the tuner opened on a ringing string) settles as a
    /// note whose sharp start is already over.
    private func after(_ frequency: Double, level: Float, at time: TimeInterval) -> State {
        switch state {
        case .idle:
            return .settling(since: time - Self.attack, readings: [frequency], kept: nil)
        case .settling(let since, var readings, let kept):
            guard time - since >= Self.attack else { return state }
            readings = Array((readings + [frequency]).suffix(3))
            guard readings.count == 3, let middle = Self.median(readings), readings.allSatisfy({ Self.cents($0, middle) < Self.agreeCents }) else {
                return .settling(since: since, readings: readings, kept: kept)
            }
            let note = explained(middle)
            return .following(recent: [note], stray: [], peak: level, trough: level, arriving: 0, sharedUntil: -.infinity)
        case .following(let recent, var stray, let known, let quietest, let arrived, let until):
            let (peak, trough, arriving) = Self.ring(peak: known, trough: quietest, arriving: arrived, level: level)
            let sharedUntil = arriving == 0 ? until : -.infinity
            let note = Self.median(recent) ?? frequency
            if Self.cents(frequency, note) < Self.agreeCents {
                return .following(
                    recent: Array((recent + [frequency]).suffix(5)), stray: [], peak: peak, trough: trough, arriving: arriving, sharedUntil: sharedUntil)
            }
            if arriving == 0, [2.0, 3.0, 4.0, 1.5].contains(where: { Self.cents(frequency / $0, note) < Self.agreeCents }) {
                return .following(recent: recent, stray: [], peak: peak, trough: trough, arriving: 0, sharedUntil: sharedUntil)
            }
            if time < sharedUntil, [2.0, 3.0, 4.0].contains(where: { Self.cents(frequency * $0, note) < Self.agreeCents }) {
                return .following(recent: recent, stray: [], peak: peak, trough: trough, arriving: 0, sharedUntil: sharedUntil)
            }
            stray = Array((stray + [frequency]).suffix(4))
            // A string dying away reads as noise and its overtones: a new pitch with no pluck must be nearly as loud as the note was.
            guard stray.count == 4, level > peak * Self.takeoverLevel, let middle = Self.median(stray),
                stray.allSatisfy({ Self.cents($0, middle) < Self.agreeCents })
            else {
                return .following(recent: recent, stray: stray, peak: peak, trough: trough, arriving: arriving, sharedUntil: sharedUntil)
            }
            let next = explained(middle)
            return .following(
                recent: [next], stray: [], peak: level, trough: level, arriving: 0,
                sharedUntil: arriving > 0 ? time + Self.sharedSeconds : -.infinity)
        }
    }

    /// The fundamental a settled reading stands for: the reading itself when it is near a string, else its subharmonic that is.
    private func explained(_ frequency: Double) -> Double {
        func nearest(_ f: Double) -> Double { strings.map { Self.cents(f, $0) }.min() ?? .infinity }
        if nearest(frequency) <= 80 { return frequency }
        for ratio in [2.0, 3.0, 1.5, 4.0] where nearest(frequency / ratio) <= 45 { return frequency / ratio }
        return frequency
    }

    /// Unsigned distance between two pitches in cents.
    public static func cents(_ a: Double, _ b: Double) -> Double { abs(1_200 * log2(a / b)) }

    static func median(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.sorted()[values.count / 2] }
}

/// The room's loudness, learned: the quietest stretch of the room's last ten seconds is the room, and a window must be about 8 dB over it to count as
/// sound, so a quiet phone microphone still hears a string dying away and a loud room does not read as one. The room is learned only from windows
/// that find no pitch and come at least two seconds after the last one that did: a string being tuned over and over leaves no such window, and its
/// own tail must not be taken for the room. Until the room has been heard the floor is a guess that a phone microphone clears: a floor that rose
/// with the first string played would hide that string's own tail, so the guess only gives way to a louder room once ten seconds of it have
/// been heard. Used from the tap's thread only.
public final class RoomFloor: @unchecked Sendable {
    /// 8 dB over the room, as an amplitude ratio.
    public static let margin: Float = 2.512
    /// RMS assumed for the room until it is heard (about -66 dBFS, a quiet room).
    public static let seed: Float = 0.0005
    /// Never lower than this (about -70 dBFS): converter noise is not a string.
    public static let least: Float = 0.0003
    /// Seconds without a pitch before a window counts as the room.
    static let settleSeconds = 2.0
    private static let blocksKept = 40

    private let blockLength: Int
    private let settleWindows: Int
    private var blockLowest = Float.infinity
    private var blockCount = 0
    /// Windows since one found a pitch; the room is learned from the start, before any string has sounded.
    private var windowsSincePitch: Int
    /// The lowest level of each quarter second of room, newest last; it starts as the guess.
    private var blocks = [Float](repeating: seed, count: blocksKept)
    private(set) var floor: Float

    /// `windowsPerSecond` is how many windows the tap makes a second.
    init(windowsPerSecond: Double) {
        blockLength = max(1, Int(windowsPerSecond / 4))
        settleWindows = Int(windowsPerSecond * Self.settleSeconds)
        windowsSincePitch = settleWindows
        floor = max(Self.seed * Self.margin, Self.least)
    }

    /// Takes one window's RMS, and whether the detector found a pitch in it, and returns the floor now.
    @discardableResult
    public func update(level: Float, pitched: Bool = false) -> Float {
        windowsSincePitch = pitched ? 0 : windowsSincePitch + 1
        guard windowsSincePitch >= settleWindows else { return floor }
        blockLowest = min(blockLowest, level)
        // A window quieter than the room so far is the room, now: the floor falls at once and rises only as old blocks leave.
        let known = min(blocks.min() ?? Self.seed, blockLowest)
        floor = max(known * Self.margin, Self.least)
        blockCount += 1
        if blockCount >= blockLength {
            blocks = Array((blocks + [blockLowest]).suffix(Self.blocksKept))
            blockLowest = .infinity
            blockCount = 0
        }
        return floor
    }
}
