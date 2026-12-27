import Testing

@testable import Domain

/// Intent (PRD 6.6 rule 22): an edit made while a setlist says Publishing goes to the team with that publish, and a change to the sets reaches
/// the team at once.
struct SetlistPublishTests {
    /// The server takes the first publish while the one the edit asked for still waits: the badge goes on saying Publishing until that one is
    /// taken, and an emptied setlist stays Empty.
    @Test(arguments: [(SetlistPhase.publishing, SetlistPhase.publishingEdit), (.publishingEdit, .publishingEdit), (.none, .none)])
    func theBadgeWaitsForThePublishBehindTheEdit(before: SetlistPhase, expected: SetlistPhase) {
        #expect(before.after(.earlierPublished) == expected)
    }

    /// The server moves the songs of a removed set by itself, so the phone moves them the same way: into the last set left. A date with one set
    /// names none.
    @Test(arguments: [(3, [nil, 1, 2]), (2, [nil, 1, 1]), (1, [nil, nil, nil]), (0, [nil, nil, nil])] as [(Int, [Int?])])
    func theSongsOfARemovedSetMoveIntoTheLastSetLeft(sets: Int, expected: [Int?]) {
        let before = Lineup(entries: [LineupEntry(songID: "a"), LineupEntry(songID: "b", set: 1), LineupEntry(songID: "c", set: 2)])
        var lineup = before
        let moved = lineup.keepInSets(sets)
        #expect(lineup.entries.map(\.set) == expected)
        #expect(lineup.entries.map(\.songID) == ["a", "b", "c"])
        #expect(moved == (lineup != before))
    }
}
