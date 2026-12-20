import EventKit
import Foundation
import Observation
import os

/// One service as it stands in the person's calendar.
struct CalendarEntry: Equatable, Codable {
    var title: String
    var start: Date
    var end: Date
    /// A church event's place; nil for a service, which has none.
    var place: String?
}

/// What the person's calendar should hold, from the schedule: one event per upcoming service they play a part in, and one per church event
/// of the churches they are in (PLS-309).
enum CalendarPlan {
    /// A service runs an hour and a half (the lineup has no end time).
    static let length: TimeInterval = 90 * 60

    static func entries(services: [Service], me: PersonKey, team: String, now: Date = PLClock.now) -> [String: CalendarEntry] {
        var result: [String: CalendarEntry] = [:]
        for service in services where service.date >= now {
            let roles = service.roles(of: me)
            if roles.isEmpty { continue }
            result[service.id] = CalendarEntry(
                title: "\(team) · \(roles.joined(separator: ", "))", start: service.date, end: service.date.addingTimeInterval(length))
        }
        return result
    }

    /// One entry per church event that has not ended, titled with its own words and the church's name, ending 90 minutes after it starts when it has no end.
    /// Keyed `event-<id>`, which no date's id can be.
    static func entries(events: [ChurchEvent], church: String, now: Date = PLClock.now) -> [String: CalendarEntry] {
        var result: [String: CalendarEntry] = [:]
        for event in events where event.end >= now {
            result["event-\(event.id)"] = CalendarEntry(
                title: "\(event.title) · \(church)", start: event.startsAt, end: event.end, place: event.place.isEmpty ? nil : event.place)
        }
        return result
    }
}

/// Where events go. EventKit in the app; a recording stand-in in tests.
@MainActor
protocol CalendarWriting {
    func requestAccess() async -> Bool
    /// Whether the person still lets the app change their calendar (they can take it away in Settings at any time).
    var hasAccess: Bool { get }
    /// Saves the entry, as a new event or over `id`; answers the event's identifier.
    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String
    func remove(_ id: String)
}

/// The person's own calendar through EventKit, with full access so an event the app wrote can be changed after a rota change.
@MainActor
struct EventKitCalendar: CalendarWriting {
    private let store = EKEventStore()

    func requestAccess() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }
    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
        let event = id.flatMap { store.event(withIdentifier: $0) } ?? EKEvent(eventStore: store)
        if event.calendar == nil { event.calendar = store.defaultCalendarForNewEvents }
        event.title = entry.title
        event.startDate = entry.start
        event.endDate = entry.end
        event.location = entry.place
        try store.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    func remove(_ id: String) {
        if let event = store.event(withIdentifier: id) { try? store.remove(event, span: .thisEvent) }
    }
}

/// One group's services and the name its events carry.
struct CalendarGroup: Equatable {
    var services: [Service]
    var team: String
    /// The church's events, and its name for their titles; none for a band.
    var events: [ChurchEvent] = []
    var church: String = ""
    /// The calendar keys the server has replaced, old to new: a new date or event is first written under its local id, and the server's
    /// id takes its place (`ChurchState.renamedServices`, `renamedEvents`). Events carry the `event-` prefix, as `CalendarPlan` keys them.
    var renamedKeys: [String: String] = [:]

    /// The rename maps of one group as calendar keys.
    static func keys(services: [String: String]?, events: [String: String]?) -> [String: String] {
        var keys = services ?? [:]
        for (old, new) in events ?? [:] { keys["event-\(old)"] = "event-\(new)" }
        return keys
    }
}

/// Where the Calendar switch stands. Only `on` reads as On and writes events.
enum CalendarLink: Equatable {
    case off
    /// Waiting for the person's answer to the calendar access question.
    case asking
    /// The person said no when asked; the switch stays off.
    case refused
    case on
    /// The switch was on, but the person has since taken the access away: nothing is written until they allow it again.
    case blocked
    /// The switch is off but events the app wrote remain, because access was missing when it was turned off.
    case removalOwed
}

/// Add my services to Calendar (PRD 6.1 D, tech spec 11). The switch is saved on the device along with what was written,
/// so a rota change updates the event and a removed part takes it away; turning it off removes every event the app wrote.
/// Every group's services are wanted, the open group's and the parked ones', so opening another group takes nothing away.
@Observable
@MainActor
final class CalendarSync {
    private struct Written: Codable {
        var eventID: String
        var entry: CalendarEntry
    }

    private let writer: CalendarWriting
    private let defaults: UserDefaults
    private var written: [String: Written]
    /// What the person chose with the switch, kept on the device.
    private var wished: Bool
    private(set) var link: CalendarLink
    /// Why the last attempt failed, in words.
    private(set) var problem: String?

    var isOn: Bool { link == .on }

    init(writer: CalendarWriting? = nil, defaults: UserDefaults = .standard) {
        let writer = writer ?? EventKitCalendar()
        self.writer = writer
        self.defaults = defaults
        let wish = defaults.bool(forKey: "calendarOn")
        let kept = (defaults.data(forKey: "calendarWritten").flatMap { try? JSONDecoder().decode([String: Written].self, from: $0) }) ?? [:]
        wished = wish
        written = kept
        link = wish ? (writer.hasAccess ? .on : .blocked) : (kept.isEmpty ? .off : .removalOwed)
        problem = link == .blocked ? Self.accessOff : nil
    }

    private static let accessOff = "Calendar access is off. Allow it for PraiseLineup in the Settings app, then try again."

    /// Turns it on after asking for calendar access; stays off, with the reason, when the person says no.
    func turnOn() async {
        problem = nil
        link = .asking
        guard await writer.requestAccess() else {
            problem = Self.accessOff
            // Back to what the switch and the written events say, so an owed removal or a blocked link is not forgotten.
            link = wished ? .blocked : (written.isEmpty ? .refused : .removalOwed)
            return
        }
        link = .on
        wished = true
        defaults.set(true, forKey: "calendarOn")
    }

    func turnOff() {
        wished = false
        problem = nil
        defaults.set(false, forKey: "calendarOn")
        guard writer.hasAccess else {
            // Without access the events cannot be reached: keep what was written and take it away once access is back.
            link = written.isEmpty ? .off : .removalOwed
            return
        }
        link = .off
        removeEverything()
    }

    /// This device is erased (`DeviceErase`): the switch goes back off and nothing of it is kept, as on a new install. The services still
    /// to come leave the calendar, as when a group's dates leave the phone; past ones stay, as the person's own record. Without access the
    /// ones to come are owed, and only that list is kept, until access is back.
    func forget(now: Date = PLClock.now) {
        wished = false
        problem = nil
        defaults.removeObject(forKey: "calendarOn")
        written = written.filter { $0.value.entry.start >= now }
        if writer.hasAccess {
            link = .off
            removeEverything()
        } else {
            link = written.isEmpty ? .off : .removalOwed
            persist()
        }
    }

    private func removeEverything() {
        for item in written.values { writer.remove(item.eventID) }
        written = [:]
        persist()
    }

    /// Brings the calendar in step with this person's church. Only a church on the server counts: without one the schedule the app
    /// shows is the sample church's or a copy kept for signing back in, so nothing is wanted and what was written goes.
    func refresh(from store: ChurchStore, now: Date = PLClock.now) {
        refresh(groups: store.isSynced ? store.calendarGroups : [], me: store.me.key, now: now)
    }

    /// One group's schedule; see `refresh(groups:me:now:)`.
    func refresh(services: [Service], me: PersonKey, team: String, now: Date = PLClock.now) {
        refresh(groups: [CalendarGroup(services: services, team: team)], me: me, now: now)
    }

    /// Brings the calendar in step with every group's schedule: new and changed services are written, ones this person no longer
    /// plays (or that were deleted) are removed, past ones are left alone.
    func refresh(groups: [CalendarGroup], me: PersonKey, now: Date = PLClock.now) {
        let access = writer.hasAccess
        switch link {
        case .removalOwed:
            if access {
                link = .off
                removeEverything()
            }
            return
        case .off, .asking, .refused:
            return
        case .blocked, .on:
            // Access taken away stops all writing and shows the switch Off; access given again picks up where it stopped.
            link = access ? .on : .blocked
            if !access {
                problem = Self.accessOff
                return
            }
            if problem == Self.accessOff { problem = nil }
        }
        // An event written under a local id stays the same Calendar event under the server's id, so the alerts and notes the person added to it stay.
        for group in groups {
            for (old, new) in group.renamedKeys where old != new {
                guard let item = written[old], written[new] == nil else { continue }
                written[new] = item
                written[old] = nil
            }
        }
        var wanted: [String: CalendarEntry] = [:]
        for group in groups {
            wanted.merge(CalendarPlan.entries(services: group.services, me: me, team: group.team, now: now)) { first, _ in first }
            wanted.merge(CalendarPlan.entries(events: group.events, church: group.church, now: now)) { first, _ in first }
        }
        for (id, item) in written where wanted[id] == nil {
            if item.entry.start >= now { writer.remove(item.eventID) }
            written[id] = nil
        }
        var failed = false
        for (id, entry) in wanted where written[id]?.entry != entry {
            do { written[id] = Written(eventID: try writer.save(entry, replacing: written[id]?.eventID), entry: entry) } catch { failed = true }
        }
        problem = failed ? "Could not write to your calendar." : nil
        persist()
    }

    private func persist() {
        if written.isEmpty {
            defaults.removeObject(forKey: "calendarWritten")
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(written), forKey: "calendarWritten")
        } catch {
            Logger(subsystem: "com.rojcarranza.praiselineup", category: "notifications")
                .error("The calendar events written could not be encoded, so they were not saved: \(StoreFile.describe(error), privacy: .public)")
        }
    }
}
