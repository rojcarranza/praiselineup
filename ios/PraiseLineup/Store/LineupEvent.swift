import Foundation

/// An event on Lineup, with the church it belongs to.
struct LineupEvent: Identifiable, Hashable {
    var group: GroupInfo
    var event: ChurchEvent
    var id: String { "\(group.id)-\(event.id)" }
}
