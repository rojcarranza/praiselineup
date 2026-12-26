import Foundation
import Testing

@testable import Domain

/// Issue #1359: "Compare the answer with the event on the phone, as songs and dates do, and queue the event again when they differ." An
/// edit to any one field the phone sends must read as a difference, or that edit is the one that never reaches the church.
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
        event(title: "Carols by candlelight"), event(startsAt: start.addingTimeInterval(-60)), event(endsAt: end.addingTimeInterval(60)),
        event(endsAt: nil), event(place: "Chapel"), event(note: ""),
    ])
    func anEditToAnyOneFieldIsNotSaved(edited: GroupEvent) {
        #expect(!edited.isSaved(in: Self.answer))
    }

    @Test func theSameWordsAreSavedThoughARequestDropsPartOfASecond() {
        #expect(Self.event().isSaved(in: Self.answer))
        #expect(Self.event(startsAt: Self.start.addingTimeInterval(0.7), endsAt: Self.end.addingTimeInterval(0.7)).isSaved(in: Self.answer))
    }
}
