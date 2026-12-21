import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Tapping a section's name while the click plays moves the chord light there at the next bar (PLS-706 part 4).
final class ChordCatchUpTests: XCTestCase {
    private let song = """
        {start_of_verse: Verse 1}
        [C]Sing [G]out
        {x_beats: 4 4}
        {end_of_verse}
        {start_of_chorus: Chorus}
        [F]Praise [Am]Him
        {x_beats: 4 4}
        {end_of_chorus}
        {start_of_verse: Verse 2}
        [D]Sing [Em]on
        {x_beats: 4 4}
        {end_of_verse}
        """

    private func timeline() throws -> ChordTimeline {
        try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(song).sections.anchoredToChart, beatsPerBar: 4))
    }

    func testEachSectionRemembersItsFirstBeat() throws {
        let t = try timeline()
        XCTAssertEqual(t.sectionStarts.sorted { $0.key < $1.key }.map(\.value), [0, 8, 16])
    }

    func testTheLightWaitsForTheBarThenReadsFromTheTappedSection() throws {
        let t = try timeline()
        var catchUp = ChordCatchUp()
        // Click on beat 1 of the first bar; the band went to Verse 2 (section 2, beat 16).
        XCTAssertTrue(catchUp.tap(section: 2, atClickBeat: 1, in: t, beatsPerBar: 4))
        XCTAssertEqual(catchUp.beat(atClickBeat: 3), 3)
        XCTAssertEqual(catchUp.beat(atClickBeat: 4), 16)
        XCTAssertEqual(catchUp.beat(atClickBeat: 9), 21)
        XCTAssertEqual(t.entry(atBeat: catchUp.beat(atClickBeat: 4))?.chord, "D")
        XCTAssertEqual(t.entry(atBeat: catchUp.beat(atClickBeat: 8))?.chord, "Em")
    }

    func testASecondTapBeforeTheBarReplacesTheFirstAndOneAfterwardsKeepsTheEarlierJump() throws {
        let t = try timeline()
        var catchUp = ChordCatchUp()
        catchUp.tap(section: 2, atClickBeat: 1, in: t, beatsPerBar: 4)
        catchUp.tap(section: 1, atClickBeat: 2, in: t, beatsPerBar: 4)
        XCTAssertEqual(catchUp.beat(atClickBeat: 4), 8)
        catchUp.tap(section: 0, atClickBeat: 5, in: t, beatsPerBar: 4)
        XCTAssertEqual(catchUp.beat(atClickBeat: 7), 11)
        XCTAssertEqual(catchUp.beat(atClickBeat: 8), 0)
    }

    func testASectionWithNoBeatsChangesNothing() throws {
        let t = try timeline()
        var catchUp = ChordCatchUp()
        XCTAssertFalse(catchUp.tap(section: 9, atClickBeat: 1, in: t, beatsPerBar: 4))
        XCTAssertEqual(catchUp, ChordCatchUp())
    }

    func testTheLightReadsThePlainTimelineAgainWhenTheClickGoesBackToTheTop() throws {
        let t = try timeline()
        var catchUp = ChordCatchUp()
        catchUp.observe(clickBeat: 1)
        catchUp.tap(section: 2, atClickBeat: 1, in: t, beatsPerBar: 4)
        catchUp.observe(clickBeat: 30)
        XCTAssertEqual(catchUp.beat(atClickBeat: 30), 42)
        catchUp.observe(clickBeat: 0)
        XCTAssertEqual(catchUp.beat(atClickBeat: 5), 5)
    }
}
