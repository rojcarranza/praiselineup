import Domain
import Foundation

/// An event on Lineup, with the church it belongs to.
struct LineupEvent: Identifiable, Hashable {
    var group: GroupInfo
    var event: GroupEvent
    var id: String { "\(group.id)-\(event.id)" }
}
