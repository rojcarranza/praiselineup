import Testing

@testable import Domain

/// Intent: "away days marked on two phones between refreshes are all kept; a day goes only when the person takes it off on one of them",
/// and the same for the group's parts list, which two leaders save whole too.
struct ListMergeTests {
    private static let names = ["Keys", "Bass", "Drums", "Choir"]
    private static let lists = (0..<16).map { bits in names.indices.filter { bits >> $0 & 1 == 1 }.map { names[$0] } }

    /// Every case of up to four entries: each is as the phone that changed it left it, whatever the other did with the rest.
    @Test(arguments: lists) func eachEntryIsAsTheOneWhoChangedItLeftIt(base: [String]) {
        for mine in Self.lists {
            for theirs in Self.lists {
                let joined = mine.joined(with: theirs, from: base)
                for name in Self.names {
                    let changedHere = mine.contains(name) != base.contains(name)
                    let expected = changedHere ? mine.contains(name) : theirs.contains(name)
                    #expect(joined.count { $0 == name } == (expected ? 1 : 0), "\(name): \(base) here \(mine), there \(theirs)")
                }
            }
        }
    }

    /// Every two changes one after the other, of up to three entries, on a list others changed meanwhile: each entry changed here is as it was
    /// left last, also one put in and taken off again.
    @Test(arguments: lists.prefix(8)) func whatWasDoneLastWithAnEntryHolds(heard: [String]) {
        for first in Self.lists.prefix(8) {
            for last in Self.lists.prefix(8) {
                let base = heard.counting(from: heard, to: first).counting(from: first, to: last)
                for theirs in Self.lists.prefix(8) {
                    let joined = last.joined(with: theirs, from: base)
                    for name in Self.names.prefix(3) {
                        let isChangedHere = first.contains(name) != heard.contains(name) || last.contains(name) != first.contains(name)
                        let expected = isChangedHere ? last.contains(name) : theirs.contains(name)
                        #expect(joined.count { $0 == name } == (expected ? 1 : 0), "\(name): \(heard), \(first), \(last), there \(theirs)")
                    }
                }
            }
        }
    }

    @Test(arguments: [
        // Another leader's new part stays where they put it, and the new one here goes last.
        (["Keys", "Bass"], ["Keys", "Bass", "Cello"], ["Vocals", "Keys", "Bass"], ["Vocals", "Keys", "Bass", "Cello"]),
        // An order made here stays, with their new part last.
        (["Keys", "Bass", "Drums"], ["Drums", "Keys", "Bass"], ["Keys", "Bass", "Drums", "Vocals"], ["Drums", "Keys", "Bass", "Vocals"]),
        // An order made here loses the part they took off.
        (["Keys", "Bass", "Drums"], ["Drums", "Bass", "Keys"], ["Keys", "Drums"], ["Drums", "Keys"]),
        // An order made there stays.
        (["Keys", "Bass", "Drums"], ["Keys", "Bass"], ["Drums", "Bass", "Keys"], ["Bass", "Keys"]),
        // A part taken off here and put in again goes last, as the person sees it: it is no longer in the base.
        (["Keys", "Drums"], ["Keys", "Drums", "Bass"], ["Keys", "Bass", "Drums", "Vocals"], ["Keys", "Drums", "Vocals", "Bass"]),
        // Both leaders put in the same part.
        (["Keys"], ["Keys", "Drums"], ["Keys", "Drums", "Bass"], ["Keys", "Drums", "Bass"]),
    ])
    func theOrderIsTheLastOneSomebodyMade(base: [String], mine: [String], theirs: [String], joined: [String]) {
        #expect(mine.joined(with: theirs, from: base) == joined)
    }
}
