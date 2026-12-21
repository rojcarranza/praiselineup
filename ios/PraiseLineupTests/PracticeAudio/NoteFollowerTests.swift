// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.
//
// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.

import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-844, "the tuner is not accurate for acoustic guitar", "the measurement disappears faster"): the note follower keeps one string through
/// its ring. It reads a damped low E as its 3rd harmonic and a flat A as D at 1.5 times its pitch, so those readings fold back to the string; another string
/// takes over only at a new pluck or a steady new pitch; and silence keeps the last reading.
final class NoteFollowerTests: XCTestCase {
    private let strings = StringReading.frequencies
    private func hz(_ string: Int, cents: Double = 0) -> Double { strings[string] * pow(2, cents / 1_200) }

    /// One window every 10 ms; `level` and `fresh` are RMS. A pluck is a `fresh` that jumps.
    private func window(_ follower: inout NoteFollower, _ frequency: Double?, at time: Double, level: Float = 0.02, fresh: Float = 0.02) -> FollowedNote? {
        follower.handle(Heard(frequency: frequency, level: level, fresh: fresh, floor: 0.001, at: time))
    }

    /// Plucks `frequency` at `start` and feeds `count` windows of it; returns the last thing shown.
    @discardableResult
    private func play(_ follower: inout NoteFollower, _ frequency: Double, from start: Double, count: Int) -> FollowedNote? {
        var shown: FollowedNote?
        for i in 0..<count {
            shown = window(&follower, frequency, at: start + Double(i) * 0.01, fresh: i == 0 ? 0.05 : 0.02)
        }
        return shown
    }

    func testNothingShowsBeforeThreeReadingsAfterThePluckAgree() throws {
        var follower = NoteFollower(strings: strings)
        XCTAssertNil(window(&follower, hz(1), at: 0, fresh: 0.05), "the pluck itself")
        XCTAssertNil(window(&follower, hz(1, cents: 30), at: 0.03), "inside the sharp start")
        XCTAssertNil(window(&follower, hz(1, cents: 40), at: 0.08))
        XCTAssertNil(window(&follower, hz(1), at: 0.09))
        XCTAssertNil(window(&follower, hz(1), at: 0.10), "readings 40 cents apart do not agree")
        let shown = try XCTUnwrap(window(&follower, hz(1), at: 0.11))
        XCTAssertEqual(NoteFollower.cents(shown.frequency, hz(1)), 0, accuracy: 1)
    }

    /// The captain's screen: a flat A read at 1.5 times its pitch showed "D, 166 cents sharp".
    func testAFlatAReadAtOneAndAHalfTimesItsPitchStaysTheA() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(1, cents: -36), from: 0, count: 20)
        let shown = try XCTUnwrap(window(&follower, hz(1, cents: -36) * 1.5, at: 0.3))
        XCTAssertEqual(1_200 * log2(shown.frequency / hz(1)), -36, accuracy: 1)
    }

    func testReadingsAtTwoThreeAndFourTimesThePitchKeepTheLowEAndLeaveItsNumber() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(0, cents: -5), from: 0, count: 20)
        // Five steady readings at one multiple would be taken for a new pitch (four are enough) if they were not the low E's own harmonic.
        for ratio in [2.0, 3.0, 4.0] {
            var shown: FollowedNote?
            for i in 0..<5 { shown = window(&follower, hz(0, cents: -5) * ratio * 1.002, at: 0.3 + Double(i) * 0.01) }
            XCTAssertEqual(1_200 * log2(try XCTUnwrap(shown).frequency / hz(0)), -5, accuracy: 0.5, "harmonic ×\(ratio) must not move the number")
        }
    }

    /// Turning a peg while the string rings: the number follows it even once the string is under a quarter of its peak.
    func testAPegTurnedFiftyCentsWhileTheStringRingsIsFollowedAllTheWay() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(1, cents: -50), from: 0, count: 20)
        var shown: FollowedNote?
        for i in 0..<51 { shown = window(&follower, hz(1, cents: -50 + Double(i)), at: 0.3 + Double(i) * 0.01, level: 0.004, fresh: 0.004) }
        XCTAssertEqual(1_200 * log2(try XCTUnwrap(shown).frequency / hz(1)), 0, accuracy: 3)
    }

    func testAFreshPluckOfAnotherStringTakesOverOnceItSettles() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(1), from: 0, count: 20)
        XCTAssertEqual(
            NoteFollower.cents(try XCTUnwrap(window(&follower, hz(3), at: 0.5, fresh: 0.06)).frequency, hz(1)), 0, accuracy: 1,
            "still the A until the G settles")
        let shown = play(&follower, hz(3), from: 0.51, count: 15)
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(3)), 0, accuracy: 1)
    }

    /// Plays `string` and lets it die away to half its level, as a string does after its pluck.
    private func ringAndDecay(_ follower: inout NoteFollower, _ string: Int) {
        play(&follower, hz(string), from: 0, count: 20)
        for i in 0..<10 { _ = window(&follower, hz(string), at: 0.2 + Double(i) * 0.01, level: 0.02 * pow(0.5, Float(i + 1) / 10)) }
    }

    /// The high E is 3 times the A and 4 times the low E: plucked softly while one of them still rings, no pluck shows in the newest samples, but the
    /// ring grows louder again, which a string dying away never does, and four steady readings of the high E take over.
    func testAnotherStringAtAHarmonicOfTheNoteTakesOverOnceTheRingGrowsLouderAgain() throws {
        for ringing in [0, 1] {
            var follower = NoteFollower(strings: strings)
            ringAndDecay(&follower, ringing)
            var shown: FollowedNote?
            for (i, level) in [Float(0.016), 0.017, 0.017, 0.017].enumerated() { shown = window(&follower, hz(5), at: 0.3 + Double(i) * 0.01, level: level) }
            XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(5)), 0, accuracy: 1, "the high E over string \(ringing)")
        }
    }

    /// The same readings while the ring keeps dying away are the ringing string's own overtone, as a damped low E read at 3 or 4 times its pitch is.
    func testAHarmonicOfTheNoteWhileTheRingDiesAwayKeepsTheNote() throws {
        for ringing in [0, 1] {
            var follower = NoteFollower(strings: strings)
            ringAndDecay(&follower, ringing)
            var shown: FollowedNote?
            for i in 0..<8 { shown = window(&follower, hz(5), at: 0.3 + Double(i) * 0.01, level: 0.01 * pow(0.95, Float(i + 1))) }
            XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(ringing)), 0, accuracy: 1, "string \(ringing) keeps its number")
        }
    }

    /// The high E took over a ringing A with no pluck, and then the person mutes the high E while the A rings on. For the shared period a reading
    /// at the A's pitch, a third of the high E's, is taken for the two strings' common period and keeps the high E; after that four steady
    /// readings of the A take over again, as for any other string.
    func testAMutedHighEOverARingingAGoesBackToTheAOnceTheSharedPeriodHasPassed() throws {
        var follower = NoteFollower(strings: strings)
        ringAndDecay(&follower, 1)
        var shown: FollowedNote?
        for (i, level) in [Float(0.016), 0.017, 0.017, 0.017].enumerated() { shown = window(&follower, hz(5), at: 0.3 + Double(i) * 0.01, level: level) }
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(5)), 0, accuracy: 1, "the high E took over at 0.33 s")
        let tookOver = 0.33
        let end = tookOver + NoteFollower.sharedSeconds
        var time = tookOver + 0.01
        while time < end - 0.02 {
            shown = window(&follower, hz(1), at: time, level: 0.012)
            time += 0.01
        }
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(5)), 0, accuracy: 1, "within the shared period of the takeover")
        while time < end + 0.15 {
            shown = window(&follower, hz(1), at: time, level: 0.012)
            time += 0.01
        }
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(shown).frequency, hz(1)), 0, accuracy: 1, "the A once the shared period has passed")
    }

    func testAnotherPitchWithoutAPluckTakesOverOnlyAfterFourSteadyReadings() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(1), from: 0, count: 20)
        var third: FollowedNote?
        for i in 0..<3 { third = window(&follower, hz(4), at: 0.3 + Double(i) * 0.01) }
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(third).frequency, hz(1)), 0, accuracy: 1, "the third stray window still shows the A")
        XCTAssertEqual(
            NoteFollower.cents(try XCTUnwrap(window(&follower, hz(1), at: 0.33)).frequency, hz(1)), 0, accuracy: 1, "three stray readings changed nothing")
        for i in 0..<4 { _ = window(&follower, hz(4), at: 0.4 + Double(i) * 0.01) }
        XCTAssertEqual(NoteFollower.cents(try XCTUnwrap(window(&follower, hz(4), at: 0.45)).frequency, hz(4)), 0, accuracy: 1)
    }

    /// The captain's "the measurement disappears": a string dying into silence, or a window with no pitch, keeps the reading.
    func testSilenceAndWindowsWithNoPitchKeepTheLastReading() throws {
        var follower = NoteFollower(strings: strings)
        play(&follower, hz(2, cents: 7), from: 0, count: 20)
        let noPitch = try XCTUnwrap(window(&follower, nil, at: 0.3))
        XCTAssertFalse(noPitch.isHeld, "still sounding")
        let quiet = try XCTUnwrap(follower.handle(Heard(frequency: nil, level: 0.0001, fresh: 0.0001, floor: 0.001, at: 0.4)))
        XCTAssertTrue(quiet.isHeld)
        XCTAssertEqual(1_200 * log2(quiet.frequency / hz(2)), 7, accuracy: 0.5)
        let later = try XCTUnwrap(follower.handle(Heard(frequency: nil, level: 0.0001, fresh: 0.0001, floor: 0.001, at: 30)))
        XCTAssertEqual(later.frequency, quiet.frequency, "kept until the next pluck, however long")
    }

    /// A G string a little flat whose first settled readings are all its 3rd harmonic (D5, far from every string) is explained as the G.
    func testASettledReadingFarFromEveryStringIsExplainedByTheStringItIsAHarmonicOf() throws {
        var follower = NoteFollower(strings: strings)
        let shown = play(&follower, hz(3, cents: -20) * 3, from: 0, count: 20)
        XCTAssertEqual(1_200 * log2(try XCTUnwrap(shown).frequency / hz(3)), -20, accuracy: 1)
    }

    func testLockedToOneStringFoldsAgainstThatString() throws {
        var follower = NoteFollower(strings: [hz(1)])
        let shown = play(&follower, hz(1, cents: -36) * 1.5, from: 0, count: 20)
        XCTAssertEqual(1_200 * log2(try XCTUnwrap(shown).frequency / hz(1)), -36, accuracy: 1)
    }
}

/// Intent (PLS-844, "a room-learned loudness floor ... about 8 dB over its noise"): the floor follows the room, not a fixed -48 dBFS.
final class RoomFloorTests: XCTestCase {
    private let perSecond = 93.75

    func testTheFloorSitsEightDecibelsOverAQuietRoom() {
        let room = RoomFloor(windowsPerSecond: perSecond)
        var floor: Float = 0
        for _ in 0..<Int(perSecond * 3) { floor = room.update(level: 0.0002) }
        XCTAssertEqual(20 * log10(floor / 0.0002), 8, accuracy: 0.1, "a room quieter than the guess pulls the floor down at once")
    }

    func testALouderRoomRaisesTheFloorOnlyOnceTheGuessHasAgedOut() {
        let room = RoomFloor(windowsPerSecond: perSecond)
        var floor: Float = 0
        for _ in 0..<Int(perSecond * 5) { floor = room.update(level: 0.004) }
        XCTAssertEqual(floor, RoomFloor.seed * RoomFloor.margin, accuracy: 0.0001, "a loud first five seconds could be a string")
        for _ in 0..<Int(perSecond * 6) { floor = room.update(level: 0.004) }
        XCTAssertEqual(floor, 0.004 * RoomFloor.margin, accuracy: 0.0001)
        for _ in 0..<Int(perSecond * 2) { floor = room.update(level: 0.05) }
        XCTAssertEqual(floor, 0.004 * RoomFloor.margin, accuracy: 0.0001, "two seconds of a loud string is not the room")
    }

    /// The first string played after the tuner opens must not become the room: its own tail would fall under the floor.
    func testAStringPlayedFromTheStartIsNotTakenForTheRoom() {
        let room = RoomFloor(windowsPerSecond: perSecond)
        var floor: Float = 0
        // 0.02 RMS (-34 dBFS) decaying 6 dB a second for 3 seconds.
        for i in 0..<Int(perSecond * 3) { floor = room.update(level: 0.02 * pow(10, -6 * Float(i) / Float(perSecond) / 20)) }
        XCTAssertLessThan(floor, 0.0021)
    }

    /// A person tuning plucks again and again: the tail of each string is never the room, however long the session goes on.
    func testAStringPluckedAgainAndAgainForTwentySecondsIsNeverTakenForTheRoom() {
        let room = RoomFloor(windowsPerSecond: perSecond)
        var floor: Float = 0
        for i in 0..<Int(perSecond * 20) {
            let sincePluck = Float(i % Int(perSecond * 2.5)) / Float(perSecond)
            floor = room.update(level: 0.02 * pow(10, -9 * sincePluck / 20), pitched: true)
        }
        XCTAssertEqual(floor, RoomFloor.seed * RoomFloor.margin, accuracy: 0.0001)
    }

    func testTheRoomIsLearnedAgainOnceNoPitchHasBeenFoundForTwoSeconds() {
        let room = RoomFloor(windowsPerSecond: perSecond)
        var floor: Float = 0
        for _ in 0..<Int(perSecond) { floor = room.update(level: 0.02, pitched: true) }
        for _ in 0..<Int(perSecond * 1.5) { floor = room.update(level: 0.0002, pitched: false) }
        XCTAssertEqual(floor, RoomFloor.seed * RoomFloor.margin, accuracy: 0.0001, "a second and a half after a pitch is still the string's tail")
        for _ in 0..<Int(perSecond) { floor = room.update(level: 0.0002, pitched: false) }
        XCTAssertEqual(floor, 0.0002 * RoomFloor.margin, accuracy: 0.00005)
    }

    func testBeforeTheRoomIsKnownTheFloorIsLowEnoughForAPhone() {
        XCTAssertLessThan(RoomFloor(windowsPerSecond: perSecond).floor, 0.004, "the old fixed floor, -48 dBFS, hid a string at -42 dBFS as it died")
    }
}
