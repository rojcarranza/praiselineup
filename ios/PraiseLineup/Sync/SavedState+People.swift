import Domain
import Foundation

/// Who has a part on a date: the members and the people without the app, as the server's answers name them and as a save names them back.
/// A date that has started keeps somebody who is no longer in the group, as the server does (its `PUT roles` takes them there); one still to
/// come never names them.
extension SavedState {
    func name(of userID: UUID) -> String? { account?.members.first { $0.userID == userID }?.displayName }

    /// People who serve without the app and are not yet linked to a member: the ones a leader can put on a date, by name.
    var peopleWithoutApp: [PersonDTO] {
        (sync?.people ?? []).filter { $0.deletedAt == nil && $0.userID == nil }.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    /// Merges the server's people by id. A removed one stays, marked: a date that has started still has them.
    mutating func applyPeople(_ dtos: [PersonDTO]) {
        guard sync != nil, !dtos.isEmpty else { return }
        var all = sync?.people ?? []
        for dto in dtos {
            all.removeAll { $0.id == dto.id }
            all.append(dto)
        }
        sync?.people = all
    }

    /// The server's whole list of people, which leaves out the removed ones: anyone held here and not in it is one of those.
    mutating func takeAllPeople(_ dtos: [PersonDTO]) {
        let gone = (sync?.people ?? []).filter { held in !dtos.contains { $0.id == held.id } }
        sync?.people = dtos
        for person in gone { markRemoved(person) }
    }

    /// A person was removed. The dates still to start are free again (`clearAssignments`).
    mutating func markRemoved(_ person: PersonDTO) {
        var removed = person
        removed.deletedAt = person.deletedAt ?? .now
        applyPeople([removed])
    }

    /// A person without the app was renamed, or linked to a member, on this device: every date that named them now names them as the server will.
    mutating func renameAssignments(from old: PersonKey, to new: PersonKey, onlyComing: Bool = false, now: Date = PLClock.now) {
        let today = Calendar.current.startOfDay(for: now)
        for i in (services ?? []).indices where !onlyComing || services![i].date >= today {
            for (role, person) in services![i].assignments where person == old { services![i].assignments[role] = new }
        }
    }

    /// A person was removed: the dates still to start are free again. A date that has started keeps the name, as a past one does, since
    /// the server frees only dates whose start is still ahead; so after this morning's service a removal leaves it as every phone shows it.
    mutating func clearAssignments(of person: PersonKey, now: Date = PLClock.now) {
        for i in (services ?? []).indices where !services![i].hasStarted(at: now) {
            services![i].assignments = services![i].assignments.filter { $0.value != person }
        }
    }

    /// Who has which part, from the server's copy of a date. Of two holders of one part the first is kept.
    func parts(of d: DateDTO, now: Date = PLClock.now) -> (assignments: [String: PersonKey], people: [String: ServedPerson]) {
        var assignments: [String: PersonKey] = [:]
        var people: [String: ServedPerson] = [:]
        for role in d.roles where assignments[role.roleName] == nil {
            if let id = role.userID {
                if name(of: id) != nil || d.serviceAt < now { assignments[role.roleName] = .account(id) }
            } else if let id = role.personID, let name = role.personName ?? sync?.people.first(where: { $0.id == id })?.displayName {
                assignments[role.roleName] = .name(name)
                people[role.roleName] = ServedPerson(id: id, name: name)
            }
        }
        return (assignments, people)
    }

    /// The parts of a date as a save names them to the server. `onServer` is the server's copy of the date, when it was read because the server
    /// refused the list. Somebody gone then goes only as that copy names them: it takes a member who left only while the date has them, and
    /// has a person who was linked before they left by their account.
    func partsToSend(of service: GroupDate, onServer: DateDTO? = nil, now: Date = PLClock.now) -> [RoleAssignmentDTO] {
        service.assignments.compactMap { role, key -> RoleAssignmentDTO? in
            var part = RoleAssignmentDTO(roleName: role)
            switch key {
            case .account(let id): part.userID = id
            case .name(let name):
                guard let person = personWithoutApp(named: name, for: role, on: service) else { return nil }
                if let member = person.userID { part.userID = member } else { part.personID = person.id }
            }
            guard isGone(part) else { return part }
            guard service.hasStarted(at: now) else { return nil }
            guard let onServer else { return part }
            if onServer.roles.contains(where: { $0.userID == part.userID && $0.personID == part.personID }) { return part }
            return onServer.roles.first { $0.roleName == role && $0.userID != nil && isGone($0) }
        }
    }

    /// Whether a part names somebody who is not in the group now, as far as this phone has read.
    func isGone(_ part: RoleAssignmentDTO) -> Bool {
        if let id = part.userID { return name(of: id) == nil }
        return !peopleWithoutApp.contains { $0.id == part.personID }
    }

    /// Who a name on a date is: the person the server named there, whatever they are called now, else the one who goes by the name, a person
    /// still in the group before a linked one and a removed one.
    private func personWithoutApp(named name: String, for part: String, on service: GroupDate) -> PersonDTO? {
        let people = sync?.people ?? []
        if let id = service.personID(named: name, for: part) {
            return people.first { $0.id == id } ?? PersonDTO(id: id, displayName: name)
        }
        let named = people.filter { $0.displayName == name }
        return named.first { $0.deletedAt == nil && $0.userID == nil } ?? named.first { $0.deletedAt == nil } ?? named.first
    }
}
