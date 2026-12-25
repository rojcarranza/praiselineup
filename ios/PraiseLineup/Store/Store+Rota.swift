import Domain
import Foundation

extension Store {
    /// Who can make this date, as this person may know it: a leader knows the notices and the away dates of the people on it; anyone
    /// else knows their own away dates only.
    func rota(for service: GroupDate) -> Rota {
        let people = Set(service.assignments.values)
        return Rota(
            assignments: service.assignments,
            cantMake: isLeader ? unavailable(service) : [],
            away: Array(people.filter { isAway($0, on: service.date) }))
    }
}
