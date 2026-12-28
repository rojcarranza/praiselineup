import ChordKit
import Foundation
import PracticeAudio

/// One way round an instrument's strings in the tuner: which strings are done, which one finishes now and which one the page calls next.
///
/// `handle(_:)` is the one function every move goes through, and it returns what the tuner has to do. The strings a string is tuned to are the
/// tuner's business; the round only hears its verdict (`Reading`), so the 4 cents for half a second stay `InTuneHold`'s.
///
/// After a finish the round listens past the finished string: it still rings, and rings at 1.5, 2, 3 and 4 times its pitch too. Holding the tuner
/// to the next string while only the finished one sounds would read that ring as the next string and tick a string nobody played, so a picked
/// string is held only once another pitch, or a new pluck at the next string's own pitch, is heard.
public struct TuningRound: Hashable, Sendable {
    public enum Phase: Hashable, Sendable {
        /// Nothing is heard: the picked string, or any string, is to be played.
        case waiting
        case tuning(Int)
        /// Inside the green zone, its half second not over yet.
        case holding(Int)
        /// The large tick shows, until `finishShown`.
        case finished(Int)
        /// The next string is called by name; nil on Chromatic, which has none.
        case calling(Int?)
        /// A string that already has its tick is in tune again.
        case again(Int)
        /// Every string has its tick; `last` finished last.
        case allDone(last: Int)
    }

    public enum Event: Hashable, Sendable {
        /// A new tuning or instrument, or the page opens or closes. `notes` are the open strings as MIDI numbers; none on Chromatic.
        case start(notes: [Int])
        case pick(Int)
        case auto
        case strum
        case heard(Reading)
        /// The tuner shows no reading.
        case quiet
        /// The large tick has shown for its second.
        case finishShown
    }

    public enum Effect: Hashable, Sendable {
        case listenToAll
        case hold(Int)
        /// A string has just finished; `next` is the string called after it, nil when every string is done and on Chromatic.
        case finished(Int, next: Int?)
    }

    /// What the tuner reads now.
    public struct Reading: Hashable, Sendable {
        /// The string's place in the tuning; on Chromatic the note's MIDI number.
        public var string: Int
        public var cents: Double
        public var isInTune: Bool
        /// Inside the green zone, on the way to in tune.
        public var isHolding: Bool
        /// More than 6 cents off for half a second.
        public var isOff: Bool
        /// The first reading after a silence, so a string was played.
        public var isNewPluck: Bool

        public init(string: Int, cents: Double, isInTune: Bool = false, isHolding: Bool = false, isOff: Bool = false, isNewPluck: Bool = false) {
            self.string = string
            self.cents = cents
            self.isInTune = isInTune
            self.isHolding = isHolding
            self.isOff = isOff
            self.isNewPluck = isNewPluck
        }
    }

    /// A pitch within this many cents of the finished string, or of a multiple it rings at, is that string.
    public static let sameStringCents = 80.0
    /// 1.5, 2, 3 and 4 times a string's pitch, in cents above it.
    static let ringing = [1.5, 2, 3, 4].map { 1_200 * log2($0) }

    public private(set) var phase = Phase.waiting
    /// The strings with a tick; on Chromatic the last finished note.
    public private(set) var done: Set<Int> = []
    /// The string the person picked, or the one after it; nil is Auto.
    public private(set) var picked: Int?
    public private(set) var notes: [Int]
    /// The finished string that may still ring, until another one is heard.
    private var ringingOn: Int?
    /// The finished string's own pitch was the last one heard since the tuner began to listen, so a multiple of it after that is another string: one
    /// string's ring does not climb to its overtones in the tuner's reading unless something louder comes in (`NoteFollower`).
    private var heardOwnPitch = false
    /// A string was played since the finish and has not turned out to be the finished one.
    private var newPluck = false

    public init(notes: [Int]) { self.notes = notes }

    public var isChromatic: Bool { notes.isEmpty }

    /// The string the mode button names; nil reads Auto. It keeps the finished string's name while the large tick shows.
    public var modeString: Int? {
        guard let picked else { return nil }
        switch phase {
        case .tuning(let string), .holding(let string), .again(let string), .finished(let string), .allDone(let string): return string
        case .waiting, .calling: return picked
        }
    }

    /// The string the page shows: the one heard, picked or called; nil while any string will do and once all are done.
    public var current: Int? {
        switch phase {
        case .tuning(let string), .holding(let string), .again(let string): string
        case .calling(let next): next
        case .waiting: picked
        case .finished, .allDone: nil
        }
    }

    /// The string to call out while another one's tick shows, and while it is called.
    public var called: Int? {
        switch phase {
        case .finished(let string): next(after: string)
        case .calling(let next): next
        default: nil
        }
    }

    /// The first string without a tick after `string`, in the tuning's own order and round again from its first.
    public func next(after string: Int) -> Int? {
        guard !isChromatic else { return nil }
        return (1...notes.count).map { (string + $0) % notes.count }.first { !done.contains($0) }
    }

    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .start(let notes):
            self = TuningRound(notes: notes)
            return []
        case .pick(let string):
            guard notes.indices.contains(string), picked != string || ringingOn != nil else { return [] }
            picked = string
            forgetRinging()
            phase = .waiting
            return [.hold(string)]
        case .auto:
            guard picked != nil else { return [] }
            picked = nil
            heardOwnPitch = false
            rest()
            return [.listenToAll]
        case .strum:
            picked = nil
            heardOwnPitch = false
            rest()
            if case .allDone = phase { phase = .waiting }
            return [.listenToAll]
        case .quiet:
            rest()
            return []
        case .finishShown:
            guard case .finished(let string) = phase else { return [] }
            let next = next(after: string)
            if picked != nil { picked = next }
            phase = .calling(next)
            return []
        case .heard(let reading):
            return heard(reading)
        }
    }

    private mutating func heard(_ reading: Reading) -> [Effect] {
        guard isChromatic || notes.indices.contains(reading.string) else { return [] }
        if let finished = ringingOn {
            guard let effects = heardAfter(finished, reading) else { return [] }
            if !effects.isEmpty { return effects }
        }
        if case .finished = phase { return [] }
        let string = reading.string
        if reading.isOff { done.remove(string) }
        if isChromatic { done.formIntersection([string]) }
        if reading.isInTune {
            guard !done.contains(string) else {
                phase = .again(string)
                return []
            }
            return finish(string)
        }
        phase = reading.isHolding ? .holding(string) : .tuning(string)
        return []
    }

    /// A reading while `finished` may still ring: nil when it is only that ring, so nothing changes.
    private mutating func heardAfter(_ finished: Int, _ reading: Reading) -> [Effect]? {
        let distance = pitch(reading) - pitch(of: finished)
        let isOwnPitch = abs(distance) <= Self.sameStringCents
        let isMultiple = Self.ringing.contains { abs(distance - $0) <= Self.sameStringCents }
        if reading.isNewPluck || (heardOwnPitch && isMultiple) { newPluck = true }
        if isOwnPitch { newPluck = false }
        heardOwnPitch = isOwnPitch
        if isOwnPitch {
            // Its own ring says nothing new until it is played again, or the peg has turned it away.
            return reading.isNewPluck || (reading.isOff && done.contains(finished)) || isShowing(finished) ? [] : nil
        }
        guard picked != nil, let next = next(after: finished) else {
            // Auto, or every string is done: whatever string is heard is the one to show.
            guard newPluck || !isMultiple else { return nil }
            picked = nil
            forgetRinging()
            return []
        }
        guard !isMultiple || (newPluck && abs(pitch(reading) - pitch(of: next)) <= Self.sameStringCents) else { return nil }
        picked = next
        forgetRinging()
        if case .finished = phase {} else { phase = .calling(next) }
        return [.hold(next)]
    }

    private mutating func finish(_ string: Int) -> [Effect] {
        done.insert(string)
        forgetRinging()
        ringingOn = string
        // A tuner that starts to listen for all strings may read the ring at an overtone before it reads its own pitch.
        heardOwnPitch = picked == nil
        let next = next(after: string)
        phase = next == nil && !isChromatic ? .allDone(last: string) : .finished(string)
        let finished = Effect.finished(string, next: next)
        guard picked != nil else { return [finished] }
        picked = string
        return [.listenToAll, finished]
    }

    /// The reading is gone: back to the picked string, or to the call.
    private mutating func rest() {
        let string: Int
        switch phase {
        case .waiting, .finished, .calling, .allDone: return
        case .tuning(let heard), .holding(let heard), .again(let heard): string = heard
        }
        if isChromatic || done.isEmpty || (picked != nil && ringingOn == nil) {
            phase = .waiting
        } else if let next = done.contains(string) ? next(after: string) : string {
            phase = .calling(next)
        } else {
            phase = .allDone(last: string)
        }
    }

    private mutating func forgetRinging() {
        ringingOn = nil
        heardOwnPitch = false
        newPluck = false
    }

    private func isShowing(_ string: Int) -> Bool {
        switch phase {
        case .tuning(string), .holding(string), .again(string): true
        default: false
        }
    }

    /// In cents above MIDI note 0.
    private func pitch(of string: Int) -> Double { 100 * Double(isChromatic ? string : notes[string]) }
    private func pitch(_ reading: Reading) -> Double { pitch(of: reading.string) + reading.cents }
}

/// Turns what the tuner shows into the round's readings. The tuner takes about nine windows at a time, so a page that looks after each batch misses
/// the moments between; the trail keeps every measured window with its time, and all timing here comes from it.
public struct TunerEar: Equatable, Sendable {
    /// Seconds without a measured window after which the next one is a string played again. A ringing string leaves shorter gaps.
    static let silence: TimeInterval = 0.3
    /// A gap this long ends a stretch of readings.
    static let gap: TimeInterval = 0.2
    /// The tick's own margin: the green zone and the 2 cents over it that `InTuneHold` allows.
    static let rule = InTuneHold()

    private var lastAt: TimeInterval?

    public init() {}

    /// What the tuner reads now; nil while it shows nothing.
    @MainActor
    public mutating func reading(of tuner: Tuner) -> TuningRound.Reading? {
        guard let target = tuner.target else { return nil }
        let trail = tuner.display.trail
        return Self.reading(
            string: tuner.tuning.isChromatic ? target.midiNote : target.string, cents: target.cents, isInTune: tuner.isInTune, isHeld: tuner.isHeld,
            isNewPluck: takePluck(trail), trail: trail)
    }

    public static func reading(string: Int, cents: Double, isInTune: Bool, isHeld: Bool, isNewPluck: Bool, trail: [TunerDisplay.Sample]) -> TuningRound.Reading
    {
        let secondsOff = seconds(trail) { abs($0) > rule.window + rule.margin } ?? 0
        return TuningRound.Reading(
            string: string, cents: cents, isInTune: isInTune, isHolding: !isInTune && !isHeld && holdShare(trail) != nil,
            isOff: !isInTune && secondsOff >= rule.hold, isNewPluck: isNewPluck)
    }

    /// How much of the half second in the green zone has passed, 0 to 1; nil outside it.
    public static func holdShare(_ trail: [TunerDisplay.Sample]) -> Double? {
        seconds(trail) { abs($0) < rule.window }.map { min(1, $0 / rule.hold) }
    }

    /// How long the newest readings have met `test`; nil when the newest does not.
    private static func seconds(_ trail: [TunerDisplay.Sample], _ test: (Double) -> Bool) -> TimeInterval? {
        guard let last = trail.last, test(last.cents) else { return nil }
        var start = last.at
        for sample in trail.reversed() {
            guard test(sample.cents), start - sample.at <= gap else { break }
            start = sample.at
        }
        return last.at - start
    }

    private mutating func takePluck(_ trail: [TunerDisplay.Sample]) -> Bool {
        guard let newest = trail.last?.at else { return false }
        // The windows' clock starts again when the microphone opens again.
        guard var last = lastAt, newest >= last else {
            lastAt = newest
            return false
        }
        var plucked = false
        for sample in trail where sample.at > last {
            if sample.at - last >= Self.silence { plucked = true }
            last = sample.at
        }
        lastAt = last
        return plucked
    }
}

extension StringReading {
    /// The note as a MIDI number, from its name and octave.
    var midiNote: Int { (octave + 1) * 12 + (KeyNames.all.firstIndex(of: name) ?? 0) }
}
