import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.6 rule 22, "a change to the sets on a published setlist reaches the team at once", and rule 21, the last save wins): a date's
/// change carries only the words edited on this phone. The rest would put back what another leader changed meanwhile, and an older note sent
/// with new sets makes the server hold the sets back from the team until the next publish.
struct DateChangeTests {
    private let date = DateBody(
        teamID: UUID(), serviceAt: Date(timeIntervalSince1970: 2_000_000_000), title: "", notes: "https://x.org", scriptNote: "Pray first", kind: "gig",
        place: "Chapel", sets: [SetBody(name: "", minutes: 45)])

    /// The names are the live server's.
    @Test(arguments: [
        (DateWord.link, "notes"), (.scriptNote, "scriptNote"), (.kind, "kind"), (.time, "serviceAt"), (.place, "place"), (.sets, "sets"),
    ])
    func aChangeCarriesTheEditedWordAndNoOther(word: DateWord, name: String) throws {
        let whole = try sent(Set(DateWord.allCases))
        let one = try sent([word])
        let others = Set(["notes", "scriptNote", "kind", "serviceAt", "place", "sets"]).subtracting([name])
        #expect(others.isSubset(of: whole), "each of them goes when it was edited")
        #expect(whole.subtracting(one) == others)
    }

    private func sent(_ words: Set<DateWord>) throws -> Set<String> {
        let body = try JSONEncoder().encode(DateChange(words: words, date: date).body)
        return Set(try #require(JSONSerialization.jsonObject(with: body) as? [String: Any]).keys)
    }

    /// A phone updated while a date's change waits does not know which words it was for.
    @Test func aChangeLeftWaitingByAnOlderVersionGoesWhole() throws {
        let held = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
        let new = "sun-1"
        var state = SyncState(churchID: UUID())
        for op in [OutboxOp.sunday(held), .lineup(held), .sunday(new)] { state.move(.enqueue(op)) }
        var older = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        older["unsentDateWords"] = nil
        let read = try JSONDecoder().decode(SyncState.self, from: JSONSerialization.data(withJSONObject: older))
        #expect(read.unsentDateWords == [held: [.link, .scriptNote, .kind, .time, .place, .sets]], "a new date has no words of its own yet")
    }
}
