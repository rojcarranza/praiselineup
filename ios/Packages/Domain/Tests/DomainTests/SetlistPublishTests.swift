import Foundation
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

    /// Intent (PRD, Setlist editor states): once the team has a setlist, or a publish is on its way to them, taking the last song out is an edit
    /// like any other: it waits to be published, or goes with that publish. A setlist the team never saw is none once it holds no song.
    @Test(arguments: [
        (SetlistPhase.published, SetlistPhase.editWaiting), (.editWaiting, .editWaiting), (.publishingEdit, .publishingEdit),
        (.publishing, .publishing), (.draft, .none), (.none, .none),
    ])
    func takingOutTheLastSongIsAnEditLikeAnyOther(before: SetlistPhase, expected: SetlistPhase) {
        let emptied = before.after(.edited(songCount: 0, keptForTeam: true))
        #expect(emptied == expected)
        // The server's answer to that edit, which every leader's phone reads, does not change it.
        let firstPublished = before == .none || before == .draft || before == .publishing ? nil : Date(timeIntervalSince1970: 1_800_000_000)
        #expect(emptied.after(.pulled(publishedAt: nil, firstPublishedAt: firstPublished, songCount: 0)) == expected)
    }

    /// The leader brings the team up to date with the same Publish changes as after any edit; a phone that first reads the date then offers it too.
    @Test func anEmptiedSetlistIsPublishedLikeAnyOtherEdit() {
        let published = Date(timeIntervalSince1970: 1_800_000_000)
        let read = SetlistPhase.none.after(.pulled(publishedAt: nil, firstPublishedAt: published, songCount: 0))
        #expect(read == .editWaiting)
        let tapped = read.after(.publishTapped)
        #expect(tapped == .publishingEdit)
        #expect(tapped.after(.serverPublished) == .published)
        #expect(SetlistPhase.editWaiting.after(.pulled(publishedAt: published, firstPublishedAt: published, songCount: 0)) == .published)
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
