// what the leader changes after a save lost its answer is a new save, and what they left alone goes again as it was (`UnansweredSaveTests`)

import Foundation
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.6 rule 21, "for setlists, dates and events the last save wins"): a save that reached the server and lost its answer goes again
/// under the key it had, so the server does not count it as made after what another leader saved since. The leader's own next save is a new one,
/// and must not go under a key the server knows, or it would be lost. `proofs/cases/R3.sh`, `R4.txt` and `R6.txt` play both on two leaders'
/// phones; the moves here are the ones those orders do not reach.
struct UnansweredSaveTests {
    private let date = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    private var path: String { "churches/E880D9ED-9385-4F35-9923-A58B20F4C554/sundays/\(date)" }

    private func state(sending op: OutboxOp, then waiting: OutboxOp...) -> SyncState {
        var state = SyncState(churchID: UUID())
        for op in [op] + waiting { state.move(.enqueue(op)) }
        state.move(.begin)
        return state
    }

    private func setlist(_ body: String) -> UnansweredSave { UnansweredSave(op: .lineup(date), method: .put, path: "\(path)/songs", body: Data(body.utf8)) }

    private func change(_ words: Set<DateWord>) throws -> UnansweredSave {
        let body = try APIClient.encode(DateBody(scriptNote: "Pray first", place: "Hall"))
        return UnansweredSave(op: .sunday(date), method: .patch, path: path, body: body, dateWords: words)
    }

    /// The leader changes the setlist while its save is on its way, and that save's answer is then lost.
    @Test func aSetlistChangedWhileItsSaveIsOnItsWayGoesAsANewSave() {
        var state = state(sending: .lineup(date))
        state.unanswered(.sending(setlist("Holy")))
        state.move(.enqueue(.lineup(date)))
        state.move(.offline)
        #expect(state.outbox == [.lineup(date)])
        #expect(state.unanswered == nil)
    }

    private static let editedAndLeft: [(Set<DateWord>, Set<DateWord>)] = [
        ([.place], [.scriptNote]), ([.time], [.scriptNote, .place]), ([.place, .scriptNote], []),
    ]

    /// The queue names the date alone, so the words say what was edited since.
    @Test(arguments: editedAndLeft)
    func aDatesChangeGoesAgainForTheWordsNobodyEditedSince(edited: Set<DateWord>, left: Set<DateWord>) throws {
        var state = state(sending: .sunday(date))
        let first = try change([.scriptNote, .place])
        state.unanswered(.sending(first))
        state.move(.offline)
        state.dateEdited(edited, for: date)
        state.move(.enqueue(.sunday(date)))
        #expect(state.unanswered?.key == (left.isEmpty ? nil : first.key))
        #expect(state.unanswered?.dateChange(of: date)?.words == (left.isEmpty ? nil : left))
    }

    /// Another date's edit is no edit of this one.
    @Test func aDatesChangeStaysWhenAnotherDateIsEdited() throws {
        var state = state(sending: .sunday(date))
        let first = try change([.place])
        state.unanswered(.sending(first))
        state.move(.offline)
        state.dateEdited([.place], for: "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11")
        #expect(state.unanswered == first)
    }

    /// The date was deleted here meanwhile, so nothing is left to send again.
    @Test func aSaveTakenOffTheQueueIsNotKept() {
        var state = state(sending: .lineup(date), then: .parts)
        state.unanswered(.sending(setlist("Holy")))
        state.move(.offline)
        state.move(.discard { $0 == .lineup(date) })
        #expect(state.outbox == [.parts])
        #expect(state.unanswered == nil)
    }
}
