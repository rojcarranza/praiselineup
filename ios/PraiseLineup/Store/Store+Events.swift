import Domain
import Foundation

/// Church events (PLS-309): what a leader or church admin adds for the whole church, kept on this device for offline use and sent through
/// the outbox like dates. Only church groups have them; a band never does.
extension Store {
    /// Whether the open group is a church that lives on the server, the only kind that has events.
    var hasEvents: Bool { isSynced && kind == .church }

    /// Whether this person may add, change and delete the open church's events: leaders and church admins.
    var canEditEvents: Bool { hasEvents && isLeader }

    /// Whether this person may delete the event, by the id it goes by now: a leader or church admin any of them, anyone one with a local id.
    /// The server never took that one and only this phone holds it, so nobody else could delete it once its person no longer leads.
    func canDeleteEvent(_ id: String) -> Bool { hasEvents && (isLeader || !GroupEvent.isServerID(id)) }

    /// The open church's events, soonest first; none for a band or a group that is not on the server.
    var churchEvents: [GroupEvent] {
        guard hasEvents else { return [] }
        return (contentState.sync?.events ?? []).sorted { ($0.startsAt, $0.id) < ($1.startsAt, $1.id) }
    }

    /// The open church's events that have not ended, for the Schedule and the calendar.
    func comingGroupEvents(now: Date = PLClock.now) -> [GroupEvent] { churchEvents.filter { $0.end >= now } }

    /// One event by the id a page was opened with, which follows the event to the server's id.
    func churchEvent(_ id: String) -> GroupEvent? {
        if case .here(let event) = eventLookup(id) { return event }
        return nil
    }

    /// Where an event stands for a page that holds its id. A group that has no events (a band, a phone with no church) holds none.
    func eventLookup(_ id: String) -> EventLookup { hasEvents ? contentState.lookup(event: id) : .gone }

    /// The words an event takes: trimmed, a title of 1 to 80 characters, a place up to 120 and a note up to 1,000, an end not before the start.
    static func eventIsValid(title: String, startsAt: Date, endsAt: Date?, place: String, note: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...GroupEvent.titleLimit).contains(title.count)
            && place.trimmingCharacters(in: .whitespacesAndNewlines).count <= GroupEvent.placeLimit
            && note.trimmingCharacters(in: .whitespacesAndNewlines).count <= GroupEvent.noteLimit
            && (endsAt.map { $0 >= startsAt } ?? true)
    }

    /// Adds an event and queues it for the server. Nil, with nothing changed, when this person may not or the words do not fit.
    @discardableResult
    func addGroupEvent(title: String, startsAt: Date, endsAt: Date?, place: String, note: String) -> GroupEvent? {
        guard canEditEvents, Self.eventIsValid(title: title, startsAt: startsAt, endsAt: endsAt, place: place, note: note) else { return nil }
        let event = GroupEvent(
            id: GroupEvent.newLocalID(), title: title.trimmingCharacters(in: .whitespacesAndNewlines), startsAt: startsAt, endsAt: endsAt,
            place: place.trimmingCharacters(in: .whitespacesAndNewlines), note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        mutate { state in
            var all = state.sync?.events ?? []
            all.append(event)
            state.sync?.events = all
        }
        enqueue(.event(event.id))
        return event
    }

    /// Saves an event's words and queues those that changed. False, with nothing changed, when this person may not, the event is gone or the words
    /// do not fit.
    @discardableResult
    func updateGroupEvent(_ id: String, title: String, startsAt: Date, endsAt: Date?, place: String, note: String) -> Bool {
        guard canEditEvents, Self.eventIsValid(title: title, startsAt: startsAt, endsAt: endsAt, place: place, note: note) else { return false }
        let id = state.sync?.renamedEvents[id] ?? id
        guard let i = state.sync?.events.firstIndex(where: { $0.id == id }), let before = state.sync?.events[i] else { return false }
        var event = before
        event.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        event.startsAt = startsAt
        event.endsAt = endsAt
        event.place = place.trimmingCharacters(in: .whitespacesAndNewlines)
        event.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // An edit of a refused event sends it again.
        event.move(.retried)
        let words = event.words(otherThan: before)
        mutate { state in
            state.sync?.events[i] = event
            if event.isOnServer { state.sync?.eventEdited(words, for: id) } else { state.sync?.firstSave(.eventEditedHere(words), for: id) }
        }
        if !words.isEmpty || !event.isOnServer { enqueue(.event(id)) }
        return true
    }

    /// Deletes an event for good: it leaves now, and the delete is queued so a sync cannot bring it back. A new event that was never
    /// sent, or whose last send was refused, is only dropped here. One whose first save is not answered may have reached the server without
    /// the answer reaching the phone: that save goes on (a copy is kept for it) and the delete follows it to the server's id. An event the
    /// open church does not hold, as when its page outlived its church, is left alone: the delete would be queued for the open one.
    func deleteGroupEvent(_ id: String) {
        let id = state.sync?.renamedEvents[id] ?? id
        guard canDeleteEvent(id), state.sync?.events.contains(where: { $0.id == id }) == true else { return }
        let started = !GroupEvent.isServerID(id) && (state.sync?.firstSaveStarted(id) == true || outbox.sending == .event(id))
        mutate { state in
            if started, let event = state.sync?.events.first(where: { $0.id == id }) {
                state.sync?.firstSave(.start(.event, key: id), for: id)
                state.sync?.firstSave(.deletedHere(.event(event)), for: id)
            }
            state.sync?.events.removeAll { $0.id == id }
            state.noteRemoved(event: id)
            if !started {
                state.sync?.firstSave(.dropped, for: id)
                state.sync?.move(.discard { $0 == .event(id) })
            }
        }
        if GroupEvent.isServerID(id) || started {
            // The first save is still to go when the answer was lost: it stays queued, behind it the delete.
            if started, !outbox.contains(.event(id)) { enqueue(.event(id)) }
            enqueue(.removeEvent(id))
        }
    }

    /// The server no longer has the event: it leaves here too. A refused one stays, marked (`EventDelivery`).
    func dropGroupEvent(_ id: String) {
        mutate {
            $0.sync?.events.removeAll { $0.id == id }
            $0.noteRemoved(event: id)
        }
    }

    /// The server's answer to a new event's first save. A save sent again is answered with the event the server holds, so words edited here
    /// since the first send go as a change. Where nobody edited it here, other words are another leader's: they stay, and the pull brings them.
    func applyEventSaved(_ dto: GroupEventDTO, replacing localID: String) {
        let id = dto.id.uuidString
        let save = state.sync?.firstSaves[localID]
        mutate { $0.renameEvent(localID, to: id) }
        guard save?.phase == .editedHere, let mine = state.sync?.events.first(where: { $0.id == id }) else { return }
        let words = mine.words(otherThan: GroupEvent(dto)).intersection(save?.eventWords ?? Set(EventWord.allCases))
        guard !words.isEmpty else { return }
        mutate { $0.sync?.eventEdited(words, for: id) }
        enqueue(.event(id))
    }

    /// The server took these words of an event, or refused them for good.
    func eventHeard(_ words: Set<EventWord>, of sent: GroupEvent) { mutate { $0.eventHeard(words, of: sent) } }

    /// The server's list of a church that is not open, kept in that church's own sync rows so Home, Calendar and its event page read one copy;
    /// the open church's come with `/changes`. An event added, changed or deleted there and not sent yet stays as it was left, and so does a
    /// refused one, beside the server's copy when an earlier send did reach it.
    func applyParkedEvents(_ dtos: [GroupEventDTO], to group: UUID) {
        mutate { state in
            guard let parked = state.parked[group.uuidString] else { return }
            var sync = parked.sync ?? SyncState(churchID: group)
            let unsent = Set(
                sync.outbox.compactMap { op -> String? in
                    switch op {
                    case .event(let id), .removeEvent(let id): id
                    default: nil
                    }
                })
            let live = sync.takeable(dtos.filter { $0.deletedAt == nil }, id: \.id, known: Set(sync.events.map(\.id)), unsent: unsent)
            let held = (sync.events).filter { unsent.contains($0.id) || !$0.isOnServer }
            sync.events = live.filter { !unsent.contains($0.id.uuidString) }.map(GroupEvent.init) + held
            state.parked[group.uuidString]?.sync = sync
        }
    }

    /// Every church's events that have not ended, soonest first, each with its church, for Home. A band has none.
    func lineupEvents(now: Date = PLClock.now) -> [LineupEvent] {
        var all: [LineupEvent] = []
        for group in groups where group.church.kind == .church {
            let events = group.isOpen ? (hasEvents ? contentState.sync?.events : nil) : contentState.parked[group.id.uuidString]?.sync?.events
            all += (events ?? []).filter { $0.end >= now }.map { LineupEvent(group: group, event: $0) }
        }
        return all.sorted { ($0.event.startsAt, $0.group.church.name) < ($1.event.startsAt, $1.group.church.name) }
    }
}

/// Church events for pictures and tests (`-plState events=member|leader|admin|solo-member|solo-leader|solo-admin|solo-refused-member|solo-refused-leader`).
extension Store {
    #if DEBUG
        /// Gives New Life Church two coming events and this person the role the state names. `solo-*` makes a church of its own to open, with no other
        /// group; the others go after `groups=2`, which already holds New Life Church. `solo-refused-*` adds an event of theirs the server turned
        /// down. Sync stays off, as there is no server behind it.
        func seedGroupEvents(_ seed: String, now: Date = PLClock.now) {
            let role: ServerRole = seed.hasSuffix("admin") ? .churchAdmin : seed.hasSuffix("leader") ? .leader : .member
            let calendar = Calendar.current
            func at(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Date {
                let day = calendar.date(byAdding: .day, value: days, to: now) ?? now
                return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
            }
            var events = [
                GroupEvent(
                    id: "AAAAAAAA-0000-4000-8000-000000000001", title: "Christmas Eve service", startsAt: at(5, 19), endsAt: at(5, 20, 30),
                    place: "Main hall", note: "Doors open at 18:15. Bring a friend."),
                GroupEvent(
                    id: "AAAAAAAA-0000-4000-8000-000000000002", title: "Volunteer thank-you lunch", startsAt: at(12, 12, 30), place: "Church garden", note: ""),
            ]
            if seed.contains("refused") {
                var refused = GroupEvent(id: "local-prayer-night", title: "Prayer night", startsAt: at(3, 19, 30), place: "Side chapel", note: "")
                refused.move(.sendStarted)
                refused.move(.refused("Your role cannot do this"))
                events.append(refused)
            }
            mutate { state in
                if seed.hasPrefix("solo") {
                    let user = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
                    let church = GroupDTO(id: UUID(), name: "Riverside Church", country: "NL", ccliLicenceNumber: nil, role: role, kind: .church)
                    state.account = AccountSnapshot(user: user, church: church, teamID: UUID(), teamName: "Sunday band", members: [])
                    state.sync = SyncState(churchID: church.id)
                }
                state.account?.church?.role = role
                state.sync?.events = events
                state.memberName = role == .member ? "Daniel Bakker" : "Anna Visser"
            }
        }
    #endif
}
