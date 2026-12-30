import Foundation
import Testing

@testable import Domain

/// Issue #1359: "Compare the answer with the event on the phone, as songs and dates do, and queue the event again when they differ." An
/// edit to any one field the phone sends must read as a difference, or that edit is the one that never reaches the church. It reads as that word
/// alone: one more would go over another leader's (`NewerEventWordsStayTests`).
struct EventSavedWordsTests {
    private static let start = Date(timeIntervalSince1970: 2_113_758_000)
    private static let end = start.addingTimeInterval(5_400)
    private static let answer = GroupEventDTO(
        id: UUID(), title: "Carols", startsAt: start, endsAt: end, place: "Main hall", note: "Doors open at 18:30", updatedAt: nil, deletedAt: nil)

    private static func event(
        title: String = "Carols", startsAt: Date = start, endsAt: Date? = end, place: String = "Main hall", note: String = "Doors open at 18:30"
    ) -> GroupEvent {
        GroupEvent(id: "local-1", title: title, startsAt: startsAt, endsAt: endsAt, place: place, note: note)
    }

    @Test(arguments: [
        (event(title: "Carols by candlelight"), EventWord.title), (event(startsAt: start.addingTimeInterval(-60)), .time),
        (event(endsAt: end.addingTimeInterval(60)), .time), (event(endsAt: nil), .time), (event(place: "Chapel"), .place), (event(note: ""), .note),
    ])
    func anEditToAnyOneFieldIsNotSaved(edited: GroupEvent, word: EventWord) {
        #expect(edited.words(otherThan: GroupEvent(Self.answer)) == [word])
    }

    @Test func theSameWordsAreSavedThoughARequestDropsPartOfASecond() {
        let later = Self.event(startsAt: Self.start.addingTimeInterval(0.7), endsAt: Self.end.addingTimeInterval(0.7))
        for event in [Self.event(), later] { #expect(event.words(otherThan: GroupEvent(Self.answer)).isEmpty) }
    }
}
