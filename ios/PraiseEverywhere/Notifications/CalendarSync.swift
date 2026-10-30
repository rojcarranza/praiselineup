import EventKit
import Foundation
import Observation

/// One service as it stands in the person's calendar.
struct CalendarEntry: Equatable, Codable {
    var title: String
    var start: Date
    var end: Date
}

/// What the person's calendar should hold, from the schedule: one event per upcoming service they play a part in.
enum CalendarPlan {
    /// A service runs an hour and a half (the lineup has no end time).
    static let length: TimeInterval = 90 * 60

    static func entries(services: [Service], me: String, team: String, now: Date = .now) -> [String: CalendarEntry] {
        var result: [String: CalendarEntry] = [:]
        for service in services where service.date >= now {
            let roles = service.roles(of: me)
            if roles.isEmpty { continue }
            result[service.id] = CalendarEntry(title: "\(team) · \(roles.map(\.rawValue).joined(separator: ", "))", start: service.date, end: service.date.addingTimeInterval(length))
        }
        return result
    }
}

/// Where events go. EventKit in the app; a recording stand-in in tests.
@MainActor
protocol CalendarWriting {
    func requestAccess() async -> Bool
    /// Saves the entry, as a new event or over `id`; answers the event's identifier.
    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String
    func remove(_ id: String)
}

/// The person's own calendar through EventKit, with full access so an event the app wrote can be changed after a rota change.
@MainActor
struct EventKitCalendar: CalendarWriting {
    private let store = EKEventStore()

    func requestAccess() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }

    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
        let event = id.flatMap { store.event(withIdentifier: $0) } ?? EKEvent(eventStore: store)
        if event.calendar == nil { event.calendar = store.defaultCalendarForNewEvents }
        event.title = entry.title
        event.startDate = entry.start
        event.endDate = entry.end
        try store.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    func remove(_ id: String) {
        if let event = store.event(withIdentifier: id) { try? store.remove(event, span: .thisEvent) }
    }
}

/// Add my services to Calendar (PRD 6.1 D, tech spec 11). The switch is saved on the device along with what was written,
/// so a rota change updates the event and a removed part takes it away; turning it off removes every event the app wrote.
@Observable
@MainActor
final class CalendarSync {
    private struct Written: Codable { var eventID: String; var entry: CalendarEntry }

    private let writer: CalendarWriting
    private let defaults: UserDefaults
    private var written: [String: Written]
    private(set) var isOn: Bool
    /// Why the last attempt failed, in words.
    private(set) var problem: String?

    init(writer: CalendarWriting? = nil, defaults: UserDefaults = .standard) {
        self.writer = writer ?? EventKitCalendar()
        self.defaults = defaults
        isOn = defaults.bool(forKey: "calendarOn")
        written = (defaults.data(forKey: "calendarWritten").flatMap { try? JSONDecoder().decode([String: Written].self, from: $0) }) ?? [:]
    }

    /// Turns it on after asking for calendar access; stays off, with the reason, when the person says no.
    func turnOn() async {
        problem = nil
        guard await writer.requestAccess() else {
            problem = "Calendar access is off. Allow it for Praise Everywhere in the Settings app, then try again."
            return
        }
        isOn = true
        defaults.set(true, forKey: "calendarOn")
    }

    func turnOff() {
        isOn = false
        problem = nil
        defaults.set(false, forKey: "calendarOn")
        for item in written.values { writer.remove(item.eventID) }
        written = [:]
        persist()
    }

    /// Brings the calendar in step with this person's church. Only a church on the server counts: without one the schedule the app
    /// shows is the sample church's or a copy kept for signing back in, so nothing is wanted and what was written goes.
    func refresh(from store: ChurchStore, now: Date = .now) {
        refresh(services: store.isSynced ? store.services : [], me: store.me.name, team: store.teamName, now: now)
    }

    /// Brings the calendar in step with the schedule: new and changed services are written, ones this person no longer plays
    /// (or that were deleted) are removed, past ones are left alone.
    func refresh(services: [Service], me: String, team: String, now: Date = .now) {
        guard isOn else { return }
        let wanted = CalendarPlan.entries(services: services, me: me, team: team, now: now)
        for (id, item) in written where wanted[id] == nil {
            if item.entry.start >= now { writer.remove(item.eventID) }
            written[id] = nil
        }
        for (id, entry) in wanted where written[id]?.entry != entry {
            do { written[id] = Written(eventID: try writer.save(entry, replacing: written[id]?.eventID), entry: entry) }
            catch { problem = "Could not write to your calendar." }
        }
        persist()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(written), forKey: "calendarWritten")
    }
}
