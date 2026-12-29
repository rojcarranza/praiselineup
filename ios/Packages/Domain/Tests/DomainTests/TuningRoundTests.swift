// The tuner's round (`TuningRound`): a finish, the call, the hold to the next string and the tick that goes, move by move, and its rules over
// every state the round can reach. `TuningRoundRecordingTests` plays recorded notes through the real tuner into the same round.
//
// Intent (the owner: "when my string match in the tuner i want to see that's okay so i know when to move to other string"; the approved design
// `design-system/delivered/components/music/TunerFinish.prompt.md`): a string that held in tune finishes once, the next string without a tick is
// called, and the tuner holds to it only once it is heard. A pitch at 1.5, 2, 3 or 4 times the finished string counts as its ring, "except that a new
// pluck at the next strings own pitch counts as the next string even at one of those multiples".

import Testing

@testable import Domain
@testable import PracticeAudio

private typealias Reading = TuningRound.Reading

struct TuningRoundTests {
    private static let standard = [40, 45, 50, 55, 59, 64]
    private static let dropD = [38, 45, 50, 55, 59, 64]

    private static func tuning(_ id: String) throws -> Tuning { try #require(Tuning.catalog.first { $0.id == id }) }

    /// A round on `notes` whose picked string `string` has just finished and been called on from.
    private func afterFinish(of string: Int, notes: [Int]) -> TuningRound {
        var round = TuningRound(notes: notes)
        _ = round.handle(.pick(string))
        _ = round.handle(.heard(Reading(string: string, cents: 1, isInTune: true)))
        _ = round.handle(.finishShown)
        return round
    }

    @Test func aHeldStringFinishesOnceThenTheNextIsCalledAndHeldWhenHeard() {
        var round = TuningRound(notes: Self.standard)
        #expect(round.handle(.pick(0)) == [.hold(0)])
        #expect(round.handle(.heard(Reading(string: 0, cents: -28))) == [])
        #expect(round.phase == .tuning(0))
        _ = round.handle(.heard(Reading(string: 0, cents: -2, isHolding: true)))
        #expect(round.phase == .holding(0))
        #expect(round.handle(.heard(Reading(string: 0, cents: -1, isInTune: true))) == [.listenToAll, .finished(0, next: 1)])
        #expect(round.phase == .finished(0))
        #expect(round.called == 1, "the next button pulses while the large tick shows")
        #expect(round.modeString == 0, "the mode button keeps the finished string's name")
        #expect(round.handle(.heard(Reading(string: 0, cents: -1, isInTune: true))) == [], "its ring does not finish it again")
        _ = round.handle(.finishShown)
        #expect(round.phase == .calling(1))
        #expect(round.modeString == 1)
        #expect(round.handle(.heard(Reading(string: 0, cents: -1, isInTune: true))) == [])
        #expect(round.phase == .calling(1), "the finished string still rings under the call")
        #expect(round.handle(.heard(Reading(string: 1, cents: 21, isNewPluck: true))) == [.hold(1)])
        _ = round.handle(.heard(Reading(string: 1, cents: 21)))
        #expect(round.phase == .tuning(1))
    }

    @Test func theNextStringHeardUnderTheLargeTickIsHeldAtOnceAndTheTickStaysItsSecond() {
        var round = TuningRound(notes: Self.standard)
        _ = round.handle(.pick(0))
        _ = round.handle(.heard(Reading(string: 0, cents: 0, isInTune: true)))
        #expect(round.handle(.heard(Reading(string: 1, cents: -10, isNewPluck: true))) == [.hold(1)])
        #expect(round.phase == .finished(0))
        #expect(round.modeString == 0)
        _ = round.handle(.finishShown)
        #expect(round.phase == .calling(1))
    }

    /// The tunings the goal names: every step to the next string, and whether the next string's pitch is one the finished string rings at.
    @Test(arguments: [
        ("guitar.dropD", [true, false, false, false, false]), ("guitar.dadgad", [true, false, false, false, false]),
        ("guitar.openD", [true, false, false, false, false]), ("guitar.openG", [false, true, false, false, false]),
        ("bass4.dropD", [true, false, false]), ("guitar.standard", [false, false, false, false, false]),
    ])
    func theNextStringIsHeldWhenPluckedAndNeverForTheFinishedStringsRing(id: String, atAMultiple: [Bool]) throws {
        let notes = try Self.tuning(id).notes
        for (string, isMultiple) in atAMultiple.enumerated() {
            // The ring at 1.5 times the string is 702 cents over it. The tuner names it by the nearest string.
            let ring = Double(100 * notes[string]) + 702
            let nearest = try #require(notes.indices.min { abs(Double(100 * notes[$0]) - ring) < abs(Double(100 * notes[$1]) - ring) })
            var round = afterFinish(of: string, notes: notes)
            #expect(round.handle(.heard(Reading(string: nearest, cents: ring - Double(100 * notes[nearest])))) == [], "\(id) \(string): its ring")
            #expect(round.phase == .calling(string + 1))
            for cents in [-60.0, 0, 60] {
                var plucked = afterFinish(of: string, notes: notes)
                #expect(
                    plucked.handle(.heard(Reading(string: string + 1, cents: cents, isNewPluck: true))) == [.hold(string + 1)], "\(id) \(string) \(cents)")
                var climbed = afterFinish(of: string, notes: notes)
                #expect(climbed.handle(.heard(Reading(string: string, cents: 2, isInTune: true))) == [])
                #expect(
                    climbed.handle(.heard(Reading(string: string + 1, cents: cents))) == (isMultiple ? [] : [.hold(string + 1)]),
                    "\(id) \(string): after its own pitch, with no pluck")
            }
            #expect(isMultiple == (abs(100 * (notes[string + 1] - notes[string]) - 702) <= 80), "\(id) \(string)")
        }
    }

    @Test func aPluckAtAMultipleThatIsNotTheNextStringIsStillTheFinishedOne() {
        // D3 is twice Drop D's low D, and the A is next.
        var round = afterFinish(of: 0, notes: Self.dropD)
        #expect(round.handle(.heard(Reading(string: 2, cents: 0, isNewPluck: true))) == [])
        #expect(round.phase == .calling(1))
        #expect(round.handle(.heard(Reading(string: 1, cents: 0))) == [.hold(1)])
    }

    /// The approved design: "A finished string played again keeps its tick and shows a check on the meter with In tune", also while it rings.
    @Test func theFinishedStringPluckedAgainShowsItIsInTuneAndItsRingAloneDoesNot() {
        var round = afterFinish(of: 0, notes: Self.standard)
        _ = round.handle(.heard(Reading(string: 0, cents: 1, isInTune: true)))
        #expect(round.phase == .calling(1))
        #expect(round.handle(.heard(Reading(string: 0, cents: 1, isInTune: true, isNewPluck: true))) == [])
        #expect(round.phase == .again(0))
        #expect(round.done == [0])
    }

    @Test(arguments: [(80.0, false), (81, true), (-80, false), (-81, true)])
    func moreThan80CentsIsAnotherPitch(cents: Double, isHeld: Bool) {
        var round = afterFinish(of: 2, notes: Self.standard)
        #expect(round.handle(.heard(Reading(string: 2, cents: cents))) == (isHeld ? [.hold(3)] : []))
    }

    @Test func aTickGoesOnlyAfterTheStringReadsOffForLongAndThenItFinishesAgain() {
        var round = TuningRound(notes: Self.standard)
        _ = round.handle(.heard(Reading(string: 0, cents: 0, isInTune: true)))
        _ = round.handle(.finishShown)
        _ = round.handle(.heard(Reading(string: 0, cents: 9, isNewPluck: true)))
        #expect(round.phase == .tuning(0))
        #expect(round.done == [0], "off, but not for half a second")
        #expect(round.handle(.heard(Reading(string: 0, cents: 0, isInTune: true))) == [], "no second finish")
        #expect(round.phase == .again(0))
        _ = round.handle(.heard(Reading(string: 0, cents: 9, isOff: true)))
        #expect(round.done == [])
        #expect(round.handle(.heard(Reading(string: 0, cents: 0, isInTune: true))) == [.finished(0, next: 1)])
    }

    @Test func autoTakesStringsInAnyOrderAndTheLastOneEndsTheRound() {
        var round = TuningRound(notes: [67, 60, 64, 69])
        for (string, next) in [(2, 3), (0, 1), (3, 1)] {
            #expect(round.handle(.heard(Reading(string: string, cents: 0, isInTune: true, isNewPluck: true))) == [.finished(string, next: next)])
            _ = round.handle(.finishShown)
            #expect(round.phase == .calling(next), "the first string without a tick after the finished one")
            #expect(round.modeString == nil)
        }
        #expect(round.handle(.heard(Reading(string: 1, cents: 0, isInTune: true, isNewPluck: true))) == [.finished(1, next: nil)])
        #expect(round.phase == .allDone(last: 1))
        _ = round.handle(.quiet)
        _ = round.handle(.heard(Reading(string: 1, cents: 0, isInTune: true)))
        #expect(round.phase == .allDone(last: 1), "it stays while the last string rings out")
        _ = round.handle(.heard(Reading(string: 2, cents: 0, isInTune: true, isNewPluck: true)))
        #expect(round.phase == .again(2))
    }

    @Test func theStrumCheckEndsTheAllDonePageAndKeepsTheTicks() {
        var round = TuningRound(notes: [40, 45])
        _ = round.handle(.pick(1))
        _ = round.handle(.heard(Reading(string: 1, cents: 0, isInTune: true)))
        _ = round.handle(.finishShown)
        #expect(round.phase == .calling(0), "round again from the first string")
        _ = round.handle(.heard(Reading(string: 0, cents: 0)))
        _ = round.handle(.heard(Reading(string: 0, cents: 0, isInTune: true)))
        #expect(round.phase == .allDone(last: 0))
        #expect(round.handle(.strum) == [.listenToAll])
        #expect(round.phase == .waiting)
        #expect(round.done == [0, 1])
        #expect(round.modeString == nil)
    }

    @Test func chromaticFinishesEachNoteAndCallsNone() {
        var round = TuningRound(notes: [])
        #expect(round.handle(.heard(Reading(string: 45, cents: 0, isInTune: true))) == [.finished(45, next: nil)])
        #expect(round.phase == .finished(45))
        _ = round.handle(.finishShown)
        #expect(round.phase == .calling(nil))
        #expect(round.handle(.heard(Reading(string: 45, cents: 0, isInTune: true))) == [])
        #expect(round.handle(.heard(Reading(string: 50, cents: 0, isInTune: true))) == [.finished(50, next: nil)])
        _ = round.handle(.finishShown)
        #expect(round.handle(.heard(Reading(string: 45, cents: 0, isInTune: true))) == [.finished(45, next: nil)], "another note in between")
    }

    @Test func aNewTuningOrLeavingForgetsTheTicks() {
        var round = afterFinish(of: 0, notes: Self.standard)
        _ = round.handle(.start(notes: Self.dropD))
        #expect(round == TuningRound(notes: Self.dropD))
    }

    /// "A tick goes only when that string later reads more than 6 cents off for half a second; the 4-cent, half-second rule stays": the readings
    /// come ten a second, the last at 1 second.
    @Test(arguments: [(6.2, 0.5, true), (-6.2, 0.5, true), (5.8, 0.9, false), (6.2, 0.4, false)])
    func aStringIsOffAfterHalfASecondOver6Cents(cents: Double, seconds: Double, isOff: Bool) {
        let trail = (0...10).map { TunerDisplay.Sample(at: Double($0) / 10, cents: Double($0) / 10 >= 0.999 - seconds ? cents : 1) }
        let reading = TunerEar.reading(string: 0, cents: cents, isInTune: false, isHeld: false, isNewPluck: false, trail: trail)
        #expect(reading.isOff == isOff)
        #expect(!reading.isHolding)
    }

    @Test func theRingClosesOverTheHalfSecondInTheGreenAndStartsAgainAfterAGap() throws {
        let sample = { (at: Double, cents: Double) in TunerDisplay.Sample(at: at, cents: cents) }
        #expect(TunerEar.holdShare([sample(0.9, -9), sample(1, -5)]) == nil)
        #expect(try #require(TunerEar.holdShare([sample(1, -5), sample(1.1, -3), sample(1.25, -2)])).isNearly(0.3))
        #expect(try #require(TunerEar.holdShare([sample(1, 1), sample(1.4, 1), sample(1.5, 1)])).isNearly(0.2))
    }

    // MARK: The rules, over every state

    /// Every state three strings can reach by any order of moves, each move tried in each. Drop D's low strings: the A is 1.5 times the low D
    /// and the D twice it, so the ring of one string sits on both others.
    @Test(arguments: [[38, 45, 50], [40, 45, 50], []]) func theRulesHoldInEveryStateTheRoundCanReach(notes: [Int]) {
        let strings = notes.isEmpty ? [45, 52, 57] : Array(notes.indices)
        var events: [TuningRound.Event] = [.auto, .strum, .quiet, .finishShown] + strings.map { .pick($0) }
        for string in strings {
            for isNewPluck in [false, true] {
                events += [
                    .heard(Reading(string: string, cents: 0, isInTune: true, isNewPluck: isNewPluck)),
                    .heard(Reading(string: string, cents: 2, isHolding: true, isNewPluck: isNewPluck)),
                    .heard(Reading(string: string, cents: -30, isNewPluck: isNewPluck)),
                    .heard(Reading(string: string, cents: 30, isOff: true, isNewPluck: isNewPluck)),
                    .heard(Reading(string: string, cents: 120, isNewPluck: isNewPluck)),
                ]
            }
        }
        let pitch = { (string: Int) in Double(100 * (notes.isEmpty ? string : notes[string])) }
        /// What a listener knows apart from the round, from what it has heard since a string finished: only a pluck, or a pitch that the finished
        /// string does not ring at, says that another string sounds.
        struct State: Hashable {
            var round: TuningRound
            var finished: Int?
            /// A string was played, and it has not turned out to be the finished one.
            var pluck = false
            /// Another string was heard or picked.
            var other = false
        }
        var seen: Set<State> = [State(round: TuningRound(notes: notes))]
        var queue = Array(seen)
        var holds = 0
        var allDone = 0
        while let state = queue.popLast() {
            for event in events {
                var next = state
                let effects = next.round.handle(event)
                let round = next.round
                var context: String { "\(event) in \(state.round.phase), done \(state.round.done.sorted())" }
                var finishes: [Int] = []
                for case .finished(let string, let called) in effects {
                    finishes.append(string)
                    #expect(!state.round.done.contains(string) || notes.isEmpty, "a string with a tick finished again: \(context)")
                    #expect(called.map { !round.done.contains($0) } ?? (notes.isEmpty || round.done.count == notes.count), "\(context)")
                }
                if !notes.isEmpty {
                    let lost = state.round.done.subtracting(round.done)
                    var mayLose: Set<Int> = []
                    if case .heard(let reading) = event, reading.isOff { mayLose = [reading.string] }
                    #expect(lost.isSubset(of: mayLose), "a tick went that was not read off: \(context)")
                }
                #expect(round.done.subtracting(state.round.done) == Set(finishes).subtracting(state.round.done), "a tick with no finish: \(context)")
                if let called = round.called { #expect(!round.done.contains(called), "a string with a tick is called: \(context)") }
                if case .allDone = round.phase {
                    allDone += 1
                    #expect(round.done.count == notes.count, "\(context)")
                }
                // Another string is held or ticked only for a pitch the finished one does not ring at, or after a pluck.
                if case .heard(let reading) = event, let finished = state.finished, !notes.isEmpty {
                    let distance = pitch(reading.string) + reading.cents - pitch(finished)
                    let isOwn = abs(distance) <= 80
                    let isRing = [702.0, 1_200, 1_902, 2_400].contains { abs(distance - $0) <= 80 }
                    next.pluck = !isOwn && (state.pluck || reading.isNewPluck)
                    next.other = state.other || (!isOwn && (!isRing || next.pluck))
                    for case .hold(let string) in effects {
                        holds += 1
                        #expect(!isOwn, "held on the finished string: \(context)")
                        #expect(
                            !isRing || (next.pluck && abs(pitch(reading.string) + reading.cents - pitch(string)) <= 80), "held on the ring: \(context)")
                        #expect(!state.round.done.contains(string), "\(context)")
                    }
                    #expect(finishes.allSatisfy { $0 == finished } || next.other, "the ring ticked another string: \(context)")
                }
                if case .pick = event, !effects.isEmpty { next.other = true }
                if let string = finishes.first {
                    next = State(round: round, finished: string)
                }
                if seen.insert(next).inserted { queue.append(next) }
            }
        }
        #expect(notes.isEmpty || (holds > 0 && allDone > 0), "the good outcomes happen at all")
        #expect(seen.count > (notes.isEmpty ? 50 : 500), "the search went through the round: \(seen.count) states")
    }
}

extension Double {
    fileprivate func isNearly(_ other: Double) -> Bool { abs(self - other) < 0.000_1 }
}
